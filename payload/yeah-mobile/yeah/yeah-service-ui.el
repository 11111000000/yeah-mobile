;;; yeah-service-ui.el --- drive a service Emacs from the editor -*- lexical-binding: t; -*-

;; Copyright (C) 2026  Petr Kosov
;;
;; Part of Yeah.
;;
;; Yeah is free software: you can redistribute it and/or modify it under
;; the terms of the Apache License, Version 2.0.

;;; Commentary:
;;
;; `M-x yeah-service' is the primary-path entry: a dedicated Emacs runs the
;; harness, and the editor drives it over the socket.  The editor renders
;; the same journal as the attached placement: ACP updates are projected
;; into the same pure view model, and the journal owns the presentation.

;;; Code:

(require 'cl-lib)
(require 'yeah-i18n)
(require 'project)
(require 'yeah-acp-vocabulary)
(require 'yeah-approval)
(require 'yeah-approval-ui)
(require 'yeah-perm)
(require 'yeah-service)
(require 'yeah-client)
(require 'yeah-compose)
(require 'yeah-journal)
(require 'yeah-layout)
(require 'yeah-org)
(require 'yeah-ui)

(defgroup yeah-service-ui nil
  "Driving a service Emacs from the editor."
  :group 'yeah)

(defcustom yeah-service-init-file nil
  "File a clean service Emacs loads to configure the model backend.
The service is a separate Emacs, and it always starts clean: a batch
Emacs never reads the person's init, whatever the flags say.  With this
set, `M-x yeah-service' starts the service clean and loads only this
file, which typically configures gptel (or sets
`yeah-acp-default-transport').  When nil, the service has no model:
the buffer says so at the open."
  :type '(choice (const nil) file)
  :group 'yeah-service-ui)

(defvar yeah-service-ui--journals (make-hash-table :test 'equal)
  "Map a service name to the journal of its transcript.")

(defun yeah-service-ui--journal-for (name)
  "Return the journal of the transcript of service NAME.
A service that is opened again continues its own transcript: the
second `yeah-service' of one name reuses the buffer of the first
instead of multiplying journals and windows.  A buffer that is dead
is replaced, and the name travels with the new buffer."
  (let ((existing (gethash name yeah-service-ui--journals)))
    (if (yeah-service-ui--journal-live-p name)
        existing
      (let ((created (yeah-journal-open
                      nil nil (format "*Yeah service: %s*" name))))
        (puthash name created yeah-service-ui--journals)
        created))))

(defun yeah-service-ui--journal-live-p (name)
  "Answer t when the journal of service NAME sits on a live buffer."
  (let ((existing (gethash name yeah-service-ui--journals)))
    (and existing (buffer-live-p (yeah-journal-buffer existing)))))

(defun yeah-service-ui--note-no-model ()
  "Return the record that names a service with no model.
A clean service without `yeah-service-init-file' has no gptel and no
model.  The buffer carries the record at the open, and it names the
road to a model instead of leaving a red service nobody can read."
  (list :type "error"
        :id (yeah-service-ui--next-id "error")
        :payload (yeah-tr "The service is clean and has no model: set yeah-service-init-file to the file that configures gptel (M-x yeah-configure-model creates one).")))

(defcustom yeah-service-ui-export-directory
  (expand-file-name
   "yeah/exports/"
   (or (getenv "XDG_DATA_HOME")
       (expand-file-name ".local/share/" (getenv "HOME"))))
  "Directory where service journal exports are written."
  :type 'directory
  :group 'yeah-service-ui)

;;;; Rules and approvals

(defun yeah-service-ui--rules (profile)
  "Return the standing permissions of PROFILE as permission rule plists.
`plan' denies the tools that change the world, `build' grants nothing —
every effect is asked of the person over the wire, and this buffer is
what answers — `allow' grants the tools that edit, so that the agent
may work without asking, and `auto' is the profile of the kernel that
grants everything: there is nobody to ask."
  (pcase profile
    ('plan (yeah-perm-profile "plan"))
    ('allow (mapcar (lambda (tool) (yeah-perm-rule-make tool "*" 'allow))
                    '("edit" "write" "bash")))
    ('auto (yeah-perm-profile "auto"))
    (_ nil)))

(defvar-local yeah-service-ui--client nil
  "The client of this buffer's service session.")

(defvar-local yeah-service-ui--name nil
  "The name of the service this buffer drives.")

(defvar-local yeah-service-ui--root nil
  "The project root of the current service session.")

(defvar-local yeah-service-ui--init-file nil
  "The clean service init file used by this buffer, or nil.")

(defvar-local yeah-service-ui--rules nil
  "The standing permission rules of this service buffer.")

(defvar-local yeah-service-ui--data-home nil
  "The durable data home configured for this service buffer.")

(defvar-local yeah-service-ui--session-id nil
  "The ACP session id of this buffer.")

(defvar-local yeah-service-ui--busy nil
  "Non-nil while a prompt is being answered.")

(defvar-local yeah-service-ui--records nil
  "Canonical local projection of the ACP updates in this buffer.")

(defvar-local yeah-service-ui--records-tail nil
  "The tail cons of `yeah-service-ui--records', for append-only growth.")

(defvar-local yeah-service-ui--stream-text nil
  "The assistant text currently streaming outside the committed records.")

(defvar-local yeah-service-ui--stream-id nil
  "The stable id of the assistant block being streamed.")

(defvar-local yeah-service-ui--stream-journal-id nil
  "The journal record id of the assistant block being streamed, or nil.")

(defvar-local yeah-service-ui--last-view-ms nil
  "Milliseconds of the last service view projection, or nil.")

(defvar-local yeah-service-ui--last-view-gc 0
  "Garbage collections during the last service view projection.")

(defvar-local yeah-service-ui--last-view-gc-seconds 0.0
  "Seconds spent in GC during the last service view projection.")

(defvar-local yeah-service-ui--event-id 0
  "Counter used for local records that do not carry an ACP id.")

(defvar-local yeah-service-ui--journal-ids nil
  "Hash table mapping a journal record id to its local record index.
It is rebuilt when records are replaced outside `append-record' and
keeps a replay of the same journal from duplicating the transcript.")

(defvar yeah-service-ui--rendering-update nil
  "The ACP update currently being folded into a service buffer.")

(defun yeah-service-ui--rebuild-record-index ()
  "Rebuild the local journal-id index from `yeah-service-ui--records'."
  (setq yeah-service-ui--journal-ids (make-hash-table :test 'equal))
  (let ((index 0))
    (dolist (record yeah-service-ui--records)
      (when-let ((id (plist-get record :journal_id)))
        (puthash id index yeah-service-ui--journal-ids))
      (setq index (1+ index)))))

(defun yeah-service-ui--replace-records (records)
  "Replace `yeah-service-ui--records' with RECORDS and reset its tail.
The journal projection cache sees the new head and rebuilds; this is
the correct road for replay reconciliation and rare replacements."
  (setq yeah-service-ui--records records
        yeah-service-ui--records-tail (last records))
  (when-let* ((journal (bound-and-true-p yeah-journal--current)))
    (clrhash (yeah-journal-ui-cache journal)))
  records)

(defun yeah-service-ui--append-cons (record)
  "Append RECORD to the live record list without changing its head.
The head stays `eq' for `yeah-ui-view-cached', so ordinary ACP growth
is incremental instead of a full projection of every record."
  (let ((cell (list record)))
    (unless (and (consp yeah-service-ui--records-tail)
                 (null (cdr yeah-service-ui--records-tail)))
      (setq yeah-service-ui--records-tail (last yeah-service-ui--records)))
    (if yeah-service-ui--records-tail
        (progn
          (setcdr yeah-service-ui--records-tail cell)
          (setq yeah-service-ui--records-tail cell))
      (setq yeah-service-ui--records cell
            yeah-service-ui--records-tail cell)))
  record)

(defun yeah-service-ui--update-journal-id (update)
  "Return the journal record id carried by ACP UPDATE, or nil."
  (and update
       (or (plist-get update :recordId)
           (plist-get update :record_id))))

(defun yeah-service-ui--flush-stream ()
  "Commit the assistant text that is currently streaming.
The canonical record receives the same id as the temporary block, so
the journal replaces the live block without a second row.  The
streaming state stays outside `records' until this point, which keeps
ordinary chunk updates out of the full-projection road."
  (when (and (stringp yeah-service-ui--stream-text)
             (not (string-empty-p yeah-service-ui--stream-text)))
    (let* ((id (or yeah-service-ui--stream-id
                   (yeah-service-ui--next-id "assistant")))
           (text yeah-service-ui--stream-text)
           (journal-id yeah-service-ui--stream-journal-id)
           (yeah-service-ui--rendering-update
            (when journal-id
              (list :recordId journal-id))))
      (setq yeah-service-ui--stream-text nil
            yeah-service-ui--stream-id nil
            yeah-service-ui--stream-journal-id nil)
      (yeah-service-ui--append-record
       (list :type "assistant-message"
             :id id
             :payload text)))))

(defvar yeah-service-ui-permission-prompter
  #'yeah-service-ui--approval-prompter
  "Function answering a permission request of the service.
Called with (TITLE RAW-INPUT CONTINUE) and returns at once; CONTINUE is
called with the option id of the answer, spelled the way the wire wants
it.  The asking must never block the editor's event loop: the default
opens the shared approval view and answers from the person's decision;
a check binds its own.")

(defun yeah-service-ui--approval-prompter (title raw-input continue)
  "Ask the person about TITLE with RAW-INPUT; CONTINUE gets the wire answer.
The asking never blocks: the view opens at once and CONTINUE runs when
the person answers or when the deadline passes.  CONTINUE receives the
option id of the answer, spelled by the converter of the kernel; the
answer is spelled the way the person gave it, so that the legacy name
`always' travels as `allow-always' and is read as the answer `session'."
  (yeah-approval-answer-async
   (list :action (yeah-service-ui--permission-action title)
         :resource (yeah-service-ui--permission-resource title)
         :arguments raw-input)
   (lambda (decision)
     (let ((effect (plist-get decision :effect))
           (reply (plist-get decision :reply)))
       (funcall continue
                (if (and (eq effect :allow) (yeah-approval-reply-p reply))
                    (yeah-approval-reply-on-wire effect reply)
                  "reject-once"))))))

(defun yeah-service-ui--answer-effect (answer)
  "Return the effect the wire answer ANSWER has: \"allow\" or \"deny\".
The person may allow this call alone or allow it for the session; both
are an allowance, and a refusal is a denial.  The record of the answer
must name the effect that really happened."
  (if (and (stringp answer) (string-prefix-p "allow-" answer))
      "allow"
    "deny"))

(defun yeah-service-ui--answer-scope (answer)
  "Return the scope the wire answer ANSWER names, or nil.
An answer that allows this call alone is the scope of this call, an
answer that allows it for the session is the scope of the session, and a
refusal carries no scope.  The wire name is read through the dictionary
of the answers, so the legacy name `allow-always' names the scope of the
session."
  (let ((reply (yeah-approval-reply-from-wire answer)))
    (when (and reply
               (equal "allow" (yeah-service-ui--answer-effect answer)))
      (yeah-perm-scope-name (yeah-approval-scope-of reply 'session)))))

(defun yeah-service-ui--next-id (prefix)
  "Return a fresh local id beginning with PREFIX."
  (setq yeah-service-ui--event-id (1+ yeah-service-ui--event-id))
  (format "%s-%d" prefix yeah-service-ui--event-id))

;;;; The journal of the service buffer

(defun yeah-service-ui--append-record (record)
  "Append RECORD to the local canonical projection."
  (let* ((update (bound-and-true-p yeah-service-ui--rendering-update))
         (journal-id (and update
                          (or (plist-get update :recordId)
                              (plist-get update :record_id))))
         (record (if journal-id
                     (let ((copy (copy-sequence record)))
                       (plist-put copy :journal_id journal-id))
                   record))
         (index (and journal-id
                     yeah-service-ui--journal-ids
                     (gethash journal-id yeah-service-ui--journal-ids)))
         (untagged (and journal-id
                        (null index)
                        (cl-find-if
                         (lambda (item)
                           (and (null (plist-get item :journal_id))
                                (yeah-service-ui--same-untagged-p item record)))
                         yeah-service-ui--records))))
    (cond
     (untagged
      ;; Records streamed before record ids reached the wire are still
      ;; the same history.  Attach the id to the old row instead of
      ;; printing the replayed message a second time.
      (let ((i (cl-position untagged yeah-service-ui--records :test #'eq)))
        (yeah-service-ui--replace-records
         (let ((n 0))
           (mapcar (lambda (item)
                     (prog1 (if (= n i)
                                (yeah-service-ui--merge-replayed
                                 untagged record)
                              item)
                       (setq n (1+ n))))
                   yeah-service-ui--records)))
        (unless yeah-service-ui--journal-ids
          (yeah-service-ui--rebuild-record-index))
        (puthash journal-id i yeah-service-ui--journal-ids)))
     ((and journal-id index (< index (length yeah-service-ui--records)))
      ;; A second `session/load' is a snapshot of the same journal: replace
      ;; the already shown record instead of appending its second copy.
      (let ((old (nth index yeah-service-ui--records)))
        (yeah-service-ui--replace-records
         (let ((i 0))
           (mapcar (lambda (item)
                     (prog1 (if (= i index)
                                (yeah-service-ui--merge-replayed
                                 old record)
                              item)
                       (setq i (1+ i))))
                   yeah-service-ui--records)))))
     (journal-id
      (unless yeah-service-ui--journal-ids
        (setq yeah-service-ui--journal-ids
              (make-hash-table :test 'equal))
        (let ((i 0))
          (dolist (item yeah-service-ui--records)
            (when-let ((id (plist-get item :journal_id)))
              (puthash id i yeah-service-ui--journal-ids))
            (setq i (1+ i)))))
      (puthash journal-id (length yeah-service-ui--records)
               yeah-service-ui--journal-ids)
      (yeah-service-ui--append-cons record))
     (t
      (yeah-service-ui--append-cons record)))
    record))

(defun yeah-service-ui--same-untagged-p (old new)
  "Return non-nil when OLD is the untagged form of NEW.
Only fields that identify a replayed transcript row are compared; a
local id and timestamps are deliberately not part of the identity."
  (let ((type (plist-get new :type)))
    (and (equal type (plist-get old :type))
         (pcase type
           ((or "user-message" "assistant-message")
            (let ((old-text (plist-get old :payload))
                  (new-text (plist-get new :payload)))
              (and (stringp old-text) (stringp new-text)
                   (or (equal old-text new-text)
                       (string-prefix-p old-text new-text)
                       (string-prefix-p new-text old-text)))))
           ("permission-auto"
            (and (equal (plist-get old :action) (plist-get new :action))
                 (equal (plist-get old :resource) (plist-get new :resource))
                 (equal (plist-get old :effect) (plist-get new :effect))))
           (_
            (equal (yeah-service-ui--without-fields
                    old '(:id :journal_id :timestamp :disconnected))
                   (yeah-service-ui--without-fields
                    new '(:id :journal_id :timestamp :disconnected))))))))

(defun yeah-service-ui--without-fields (plist fields)
  "Return a copy of PLIST without the keyword keys in FIELDS."
  (let (result)
    (while plist
      (let ((key (car plist))
            (value (cadr plist)))
        (unless (memq key fields)
          (push key result)
          (push value result)))
      (setq plist (cddr plist)))
    (nreverse result)))

(defun yeah-service-ui--merge-replayed (old new)
  "Merge a replayed NEW record with the already shown OLD record.
The replay is authoritative for the words (a full message supersedes
the chunks that were visible live), while the local id stays stable so
the journal does not repaint the whole transcript."
  (let ((merged (copy-sequence new)))
    (when (and (equal (plist-get old :type) "assistant-message")
               (stringp (plist-get old :payload))
               (stringp (plist-get new :payload))
               (string-prefix-p (plist-get old :payload)
                                (plist-get new :payload)))
      (plist-put merged :payload (plist-get new :payload)))
    (when-let ((id (plist-get old :id)))
      (plist-put merged :id id))
    merged))

(defun yeah-service-ui--permission-action (title)
  "Return the action named by TITLE."
  (let ((title (or title "")))
    (if (string-match "\\`\\([^ ]+\\) on " title)
        (match-string 1 title)
      "tool")))

(defun yeah-service-ui--permission-resource (title)
  "Return the resource named by TITLE."
  (let ((title (or title "")))
    (if (string-match "\\`[^ ]+ on \\(.+\\)" title)
        (match-string 1 title)
      "")))

(defun yeah-service-ui--view ()
  "Return the journal view of the local ACP projection."
  (let* ((started (float-time))
         (g0 gcs-done)
         (gc0 gc-elapsed)
         (journal (bound-and-true-p yeah-journal--current))
         (cache (and journal (yeah-journal-ui-cache journal)))
         (compact (and journal
                       (not (yeah-journal--details-inline-p journal))))
         (yeah-ui--compact-details compact)
         (view (copy-sequence
                (if cache
                    (yeah-ui-view-cached yeah-service-ui--records cache)
                  (yeah-ui-view yeah-service-ui--records))))
         (session (plist-put (copy-sequence (plist-get view :session))
                             :placement "service"))
         (state (pcase yeah-service-ui--busy
                  (:cancelling "cancelling")
                  (_ (if yeah-service-ui--busy "running" "idle"))))
         (stream (and (stringp yeah-service-ui--stream-text)
                      (not (string-empty-p yeah-service-ui--stream-text))
                      yeah-service-ui--stream-text)))
    (plist-put session :title (yeah-tr "Yeah service"))
    (plist-put view :session session)
    (plist-put view :status (list :state state :active-tool-count 0 :error nil))
    (when stream
      (let* ((id (or yeah-service-ui--stream-id
                     (setq yeah-service-ui--stream-id
                           (yeah-service-ui--next-id "assistant"))))
             (block (list :kind :assistant
                          :id (format "event:%s" id)
                          :event-id id
                          :role "assistant"
                          :text stream
                          :streaming t)))
        (plist-put view :blocks
                   (append (plist-get view :blocks) (list block)))
        (plist-put view :transcript
                   (append (plist-get view :transcript) (list block)))
        (plist-put view :status
                   (list :state (if (eq yeah-service-ui--busy :cancelling)
                                    "cancelling"
                                  "running")
                         :active-tool-count 0 :error nil))))
    (setq yeah-service-ui--last-view-ms
          (* 1000 (- (float-time) started))
          yeah-service-ui--last-view-gc (- gcs-done g0)
          yeah-service-ui--last-view-gc-seconds (- gc-elapsed gc0))
    view))

(defun yeah-service-ui--update-journal ()
  "Update the shared journal from the local ACP projection."
  (let ((journal yeah-journal--current))
    (when journal
      (yeah-journal-update journal (yeah-service-ui--view)))
    journal))

(defun yeah-service-ui--content-text (content)
  "Return the text of CONTENT, a list of ACP content blocks."
  (let ((blocks (cond
                 ((vectorp content) (append content nil))
                 ((and (listp content) (plist-get content :text))
                  (list content))
                 ((listp content) content)
                 (t nil))))
    (string-join
     (mapcar (lambda (block)
               (if (hash-table-p block)
                   (or (gethash "text" block) "")
                 (or (plist-get block :text) "")))
             blocks)
     "")))

(defun yeah-service-ui--plist-value (plist &rest keys)
  "Return the first value of KEYS present in PLIST.
A present nil value is returned as nil; it is not confused with an
absent key."
  (let ((value nil)
        (found nil))
    (while (and keys (not found))
      (let ((key (pop keys)))
        (when (plist-member plist key)
          (setq value (plist-get plist key)
                found t))))
    value))

(defun yeah-service-ui--queue-record-type (kind)
  "Return the local record type for the ACP queue event KIND."
  (pcase kind
    ("input_queued" "input-queued")
    ("input_taken" "input-taken")
    ("input_recovered" "input-recovered")
    ("input_withdrawn" "input-withdrawn")
    (_ nil)))

(defun yeah-service-ui--option-value (options option-id)
  "Return the currentValue of the option whose id is OPTION-ID.
OPTIONS is the configOptions of a session: a vector or a list of option
objects, as the wire of ACP carries them."
  (let* ((entries (append (if (vectorp options)
                              (append options nil)
                            options)
                          nil))
         (option (cl-find-if
                  (lambda (entry)
                    (equal option-id
                           (yeah-service-ui--plist-value entry :id)))
                  entries)))
    (yeah-service-ui--plist-value option :currentValue)))

(defun yeah-service-ui--record-model (model)
  "Return the local record that names MODEL the model of a session."
  (list :type "session-model"
        :id (yeah-service-ui--next-id "model")
        :model model))

(defun yeah-service-ui--queue-kind-p (kind)
  "Return non-nil when KIND is an ACP queue event kind."
  (and (stringp kind)
       (member kind '("input_queued"
                      "input_taken"
                      "input_recovered"
                      "input_withdrawn"))))

(defun yeah-service-ui--queue-record (kind update params)
  "Return the local record for the ACP queue event KIND.
UPDATE carries the event payload and PARAMS the notification envelope."
  (let* ((input-id (or (yeah-service-ui--plist-value
                         update :inputId :input_id :input-id)
                       (yeah-service-ui--plist-value
                         params :inputId :input_id :input-id)))
         (input-kind (or (yeah-service-ui--plist-value
                            update :inputKind :input_kind :input-kind :kind)
                          (yeah-service-ui--plist-value
                            params :inputKind :input_kind :input-kind :kind)))
         (prompt (or (yeah-service-ui--plist-value
                       update :prompt :text)
                     (yeah-service-ui--content-text
                      (yeah-service-ui--plist-value update :content))
                     (yeah-service-ui--plist-value params :prompt)))
         (reason (or (yeah-service-ui--plist-value update :reason)
                     (yeah-service-ui--plist-value params :reason)))
         (type (yeah-service-ui--queue-record-type kind)))
    (when type
      (list :type type
            :id (yeah-service-ui--next-id "input")
            :input_id input-id
            :input_kind input-kind
            :kind input-kind
            :prompt prompt
            :reason reason))))

(defun yeah-service-ui--render-update (buffer message)
  "Project the ACP MESSAGE into BUFFER's canonical journal view."
  (when (buffer-live-p buffer)
    (with-current-buffer buffer
      (let* ((params (plist-get message :params))
             (update (plist-get params :update))
             (kind (plist-get update :sessionUpdate))
             (content (plist-get update :content)))
        (unless (equal kind "agent_message_chunk")
          ;; An assistant stream ends when any other update arrives.  The
          ;; stream itself stays outside the canonical records, so chunks
          ;; do not force a full projection on every delta.
          (yeah-service-ui--flush-stream))
        (let ((yeah-service-ui--rendering-update update)
              (journal-id (yeah-service-ui--update-journal-id update)))
          (pcase kind
          ("user_message_chunk"
           (yeah-service-ui--append-record
            (list :type "user-message"
                  :id (yeah-service-ui--next-id "user")
                  :payload (yeah-service-ui--content-text content))))
          ("agent_message_chunk"
           (let ((text (yeah-service-ui--content-text content)))
             (if (and (stringp yeah-service-ui--stream-text)
                      (not (string-empty-p yeah-service-ui--stream-text))
                      journal-id
                      (null yeah-service-ui--stream-journal-id))
                 ;; The replay of a message that streamed before record
                 ;; ids reached the wire: the untagged stream commits as
                 ;; the history it showed, and this chunk lands as its
                 ;; canonical row -- one assistant message, reconciled
                 ;; by the journal id, never a second copy.
                 (progn
                   (yeah-service-ui--flush-stream)
                   (yeah-service-ui--append-record
                    (list :type "assistant-message"
                          :id (yeah-service-ui--next-id "assistant")
                          :payload text)))
             (when (and (stringp yeah-service-ui--stream-text)
                        (not (string-empty-p yeah-service-ui--stream-text))
                        journal-id
                        yeah-service-ui--stream-journal-id
                        (not (equal journal-id
                                    yeah-service-ui--stream-journal-id)))
               (yeah-service-ui--flush-stream))
             (when journal-id
               (setq yeah-service-ui--stream-journal-id journal-id))
             (let ((current (or yeah-service-ui--stream-text "")))
               ;; A chunk that carries everything shown so far and more is
               ;; the writer replacing its own text; a plain delta appends.
               ;; The stream stays outside `records' until a non-assistant
               ;; event or prompt completion commits it.
               (setq yeah-service-ui--stream-text
                     (cond
                      ((string-prefix-p current text) text)
                      ((string-prefix-p text current) current)
                      (t (concat current text)))))
             (setq yeah-service-ui--stream-id
                   (or yeah-service-ui--stream-id
                       (yeah-service-ui--next-id "assistant"))))))
          ("permission_auto"
           (yeah-service-ui--append-record
            (list :type "permission-auto"
                  :id (yeah-service-ui--next-id "permission")
                  :action (plist-get update :action)
                  :resource (plist-get update :resource)
                  :effect (plist-get update :effect)
                  :tool_call_id
                  (or (plist-get update :toolCallId)
                      (plist-get update :tool_call_id)
                      (plist-get update :tool-call-id)))))
          ("usage"
           (yeah-service-ui--append-record
            (list :type "usage-summary"
                  :id (yeah-service-ui--next-id "usage")
                  :input (plist-get update :input)
                  :output (plist-get update :output)
                  :model (plist-get update :model))))
          ("tool_call"
           (let ((call-id (or (plist-get update :toolCallId)
                              (yeah-service-ui--next-id "tool"))))
             (yeah-service-ui--append-record
              (list :type "tool-request"
                    :id call-id
                    :tool (or (plist-get update :title) "tool")
                    :args (or (plist-get update :rawInput) "")
                    :tool_call_id call-id))))
          ("tool_call_update"
           (let ((call-id (or (plist-get update :toolCallId)
                              (yeah-service-ui--next-id "tool"))))
             (yeah-service-ui--append-record
              (list :type "tool-end"
                    :id call-id
                    :tool (or (plist-get update :title) "tool")
                    :ok (not (equal (plist-get update :status) "failed"))
                    :payload (yeah-service-ui--content-text content)
                    :tool_call_id call-id))))
          ((pred yeah-service-ui--queue-kind-p)
           (let ((record (yeah-service-ui--queue-record kind update params)))
             (when record
               (yeah-service-ui--append-record record))))
          ("config_option_update"
           ;; The model of the session is its state, and the header of the
           ;; journal is where the person reads it: an update that names the
           ;; model becomes a record of the local projection.
           (let ((model (yeah-service-ui--option-value
                         (plist-get update :configOptions)
                         yeah-acp-model-option-id)))
             (when model
               (yeah-service-ui--append-record
                (yeah-service-ui--record-model model)))))
          (_ nil)))
        (yeah-service-ui--update-journal)))))

;;;; The requests of the core

(defun yeah-service-ui--handle-request (buffer method params respond)
  "Answer the service's request METHOD with PARAMS through RESPOND.
A permission request is rendered into BUFFER and asked of the person;
the asking happens outside the process filter so the event loop keeps
running while the person decides."
  (pcase method
    ("session/request_permission"
     (run-at-time
      0 nil
      (lambda ()
        (let* ((tool-call (plist-get params :toolCall))
               (title (or (plist-get tool-call :title) "a tool call"))
               (raw-input (plist-get tool-call :rawInput))
               (tool-call-id (plist-get tool-call :toolCallId)))
          (when (buffer-live-p buffer)
            (with-current-buffer buffer
              (yeah-service-ui--append-record
               (list :type "permission-request"
                     :id (yeah-service-ui--next-id "permission")
                     :action (yeah-service-ui--permission-action title)
                     :resource (yeah-service-ui--permission-resource title)
                     :arguments raw-input
                     :tool_call_id tool-call-id))
              (let ((journal (yeah-service-ui--update-journal)))
                (when journal
                  (yeah-journal--flush-pending journal)))))
          (funcall yeah-service-ui-permission-prompter
                   title raw-input
                   (lambda (answer)
                     (when (buffer-live-p buffer)
                       (with-current-buffer buffer
                         (let ((record
                                (list :type "permission-decision"
                                      :id (yeah-service-ui--next-id "permission")
                                      :action (yeah-service-ui--permission-action title)
                                      :resource (yeah-service-ui--permission-resource title)
                                      :tool_call_id tool-call-id
                                      :effect (yeah-service-ui--answer-effect answer))))
                           (when-let* ((scope (yeah-service-ui--answer-scope answer)))
                             (plist-put record :scope scope))
                           (yeah-service-ui--append-record record)
                           (yeah-service-ui--update-journal))))
                     (funcall respond
                              (if (equal answer "cancelled")
                                  (list :outcome "cancelled")
                               (list :outcome (list :optionId answer))))))))))
    (_
     (funcall respond nil))))

(defun yeah-service-ui--client-live-p (client)
  "Return non-nil when CLIENT still has a live connection.
A non-client value is accepted for the light test doubles that answer
the wire with `cl-letf'; a real `yeah-client' without a live process
is the disconnected service the buffer must name."
  (if (and (fboundp 'yeah-client-p) (yeah-client-p client))
      (let ((connection (yeah-client-connection client)))
        (and connection (process-live-p connection)))
    (and client t)))

(defun yeah-service-ui--disconnected-record ()
  "Return the one transient record that names a dead service connection."
  (list :type "error"
        :id (yeah-service-ui--next-id "error")
        :payload (yeah-tr "The service disconnected.")
        :disconnected t))

(defun yeah-service-ui--send-prompt (prompt callback)
  "Send PROMPT through this buffer's service session with CALLBACK."
  (unless (and yeah-service-ui--client yeah-service-ui--session-id)
    (user-error (yeah-tr "No service session in this buffer")))
  (unless (yeah-service-ui--client-live-p yeah-service-ui--client)
    (setq yeah-service-ui--busy nil)
    (let ((record (yeah-service-ui--disconnected-record)))
      (unless (cl-some (lambda (item)
                         (and (plist-get item :disconnected)
                              (equal (plist-get item :payload)
                                     (plist-get record :payload))))
                       yeah-service-ui--records)
        (yeah-service-ui--append-record record)))
    (yeah-service-ui--update-journal)
    (user-error (yeah-tr "The service disconnected; restart the agent")))
  (when yeah-service-ui--busy
    (user-error (yeah-tr "The service is answering; cancel it first (C-c C-k)")))
  (yeah-service-ui--flush-stream)
  (let ((buffer (current-buffer)))
    (setq yeah-service-ui--busy t)
    (yeah-service-ui--update-journal)
    (condition-case err
        (yeah-client-request
         yeah-service-ui--client "session/prompt"
         (list :sessionId yeah-service-ui--session-id
               :prompt (vector (list :type "text" :text prompt)))
         (lambda (result error)
           (when (buffer-live-p buffer)
             (with-current-buffer buffer
               (setq yeah-service-ui--busy nil)
               (yeah-service-ui--flush-stream)
               (if error
                   (yeah-service-ui--append-record
                    (list :type "error" :id (yeah-service-ui--next-id "error")
                          :payload (format "%s" error)))
                 (yeah-service-ui--append-record
                  (yeah-service-ui--outcome-record
                   (plist-get result :stopReason))))
               (yeah-service-ui--update-journal)))
           (when (functionp callback) (funcall callback result error))))
      (error
       (setq yeah-service-ui--busy nil)
       (yeah-service-ui--flush-stream)
       (yeah-service-ui--update-journal)
       (user-error (yeah-tr "The service request failed: %s"
                            (error-message-string err)))))))

(defun yeah-service-ui--outcome-record (stop-reason)
  "Return the record of the outcome of a prompt that ended with STOP-REASON.
A run that ended without the effect is not a finish: the editor must see
the difference, or the person reads a refusal as a success."
  (pcase stop-reason
    ("end_turn"
     (list :type "finish" :id (yeah-service-ui--next-id "finish")
           :summary "end_turn"))
    ("cancelled"
     (list :type "cancel" :id (yeah-service-ui--next-id "cancel")
           :payload "the run was cancelled"))
    (_
     (list :type "unfinished" :id (yeah-service-ui--next-id "unfinished")
           :payload "the run ended without the effect"
           :reason (format "the service answered %s" (or stop-reason "nothing"))))))

;;;; Driving the session

(defun yeah-service-ui--ask (prompt)
  "Send PROMPT to this buffer's service session."
  (unless (stringp prompt)
    (user-error (yeah-tr "The service prompt must be text")))
  (yeah-service-ui--send-prompt prompt nil))

(defun yeah-service-ui--cancel ()
  "Ask the service to cancel the prompt this buffer is answering.
The status stays `cancelling' until the service confirms: the prompt
completion names the stop reason, and only then does the run leave the
status line.  A cancel the service never confirms is a cancel that did
not happen -- showing idle here would lie about a run that keeps
working (the walk of 2026-12-18).

The confirmation is the answer to the prompt of this buffer.  With no
prompt of this buffer in flight the notification still goes out -- a
turn may be running from another screen -- and the status stays what
it was: `cancelling' would wait for an answer that never comes (the
walk of the screens, 2026-12-26, found the status line stuck on it
with nothing to cancel)."
  (interactive)
  (unless (and yeah-service-ui--client yeah-service-ui--session-id)
    (user-error (yeah-tr "No service session in this buffer")))
  (unless (yeah-service-ui--client-live-p yeah-service-ui--client)
    (setq yeah-service-ui--busy nil)
    (yeah-service-ui--update-journal)
    (user-error (yeah-tr "The service disconnected; restart the agent")))
  (yeah-client-notify yeah-service-ui--client "session/cancel"
                      (list :sessionId yeah-service-ui--session-id))
  (let ((payload
         (pcase yeah-service-ui--busy
           ;; the answer to the prompt of this buffer confirms it
           ('t
            (setq yeah-service-ui--busy :cancelling)
            "cancel requested; waiting for the service to confirm")
           ;; a second cancel changes nothing: the first is on its way
           (':cancelling
            "cancel sent again; still waiting for the service to confirm")
           ;; nothing of this buffer waits for the service
           (_ "cancel sent; no prompt of this buffer was in flight"))))
    (yeah-service-ui--append-record
     (list :type "cancel-requested"
           :id (yeah-service-ui--next-id "cancel")
           :payload payload))
    (yeah-service-ui--update-journal)))

(defun yeah-service-ui--request-control (method params &optional callback)
  "Send the control request METHOD with PARAMS for this service session.
CALLBACK, when given, receives the ACP result and error."
  (unless (and yeah-service-ui--client yeah-service-ui--session-id)
    (user-error (yeah-tr "No service session in this buffer")))
  (unless (yeah-service-ui--client-live-p yeah-service-ui--client)
    (user-error (yeah-tr "The service disconnected; restart the agent")))
  (let ((buffer (current-buffer)))
    (yeah-client-request
     yeah-service-ui--client method params
     (lambda (result error)
       (when (and error (buffer-live-p buffer))
         (with-current-buffer buffer
           (yeah-service-ui--append-record
            (list :type "error"
                  :id (yeah-service-ui--next-id "error")
                  :payload (format "%s" error)))
           (yeah-service-ui--update-journal)))
       (when (functionp callback)
         (funcall callback result error))))))

(defun yeah-service-ui--prompt-with-context (text context)
  "Return TEXT with the explicit composer CONTEXT appended."
  (let ((file (plist-get context :file))
        (buffer (plist-get context :buffer)))
    (concat text
            (when file (format "\n\nExplicit file context: %s" file))
            (when buffer
              (format "\n\nExplicit buffer context: %s" buffer)))))

(defun yeah-service-ui--send-steering (text context &optional callback)
  "Queue steering TEXT with CONTEXT for the running service prompt.
CALLBACK, when given, receives the ACP result and error."
  (unless (stringp text)
    (user-error (yeah-tr "The service steering must be text")))
  (yeah-service-ui--request-control
   "session/steer"
   (list :sessionId yeah-service-ui--session-id
         :prompt (yeah-service-ui--prompt-with-context text context))
   callback))

(defun yeah-service-ui-steer (&optional prompt)
  "Queue steering clarification PROMPT for the running service prompt.
Interactively, open the full steering composer."
  (interactive)
  (if prompt
      (yeah-service-ui--send-steering prompt nil)
    (yeah-journal-steer-command)))

(defun yeah-service-ui-withdraw (id)
  "Withdraw pending input ID from this service session."
  (interactive
   (let* ((pending (plist-get (yeah-service-ui--view) :pending-inputs))
          (choices (mapcar
                    (lambda (input)
                      (cons (format "%s: %s"
                                    (plist-get input :id)
                                    (truncate-string-to-width
                                     (or (plist-get input :prompt) "") 60))
                            (plist-get input :id)))
                    pending)))
     (unless choices
       (user-error (yeah-tr "Yeah service: no pending input")))
     (cdr (assoc (completing-read (yeah-tr "Withdraw service input: ") choices nil t)
                 choices))))
  (unless (stringp id)
    (user-error (yeah-tr "Yeah service: the pending input id must be text")))
  (yeah-service-ui--request-control
   "session/withdraw"
   (list :sessionId yeah-service-ui--session-id
         :inputId id)))

(defun yeah-service-ui-recover ()
  "Explicitly start the oldest pending input in this service session."
  (interactive)
  (yeah-service-ui--request-control
   "session/recover"
   (list :sessionId yeah-service-ui--session-id)))

(defun yeah-service-ui--export ()
  "Export this service journal as an Org file and open it."
  (yeah-service-ui--flush-stream)
  (let* ((session (list :id (or yeah-service-ui--session-id "service")
                        :path "service"
                        :records yeah-service-ui--records))
         (file (yeah-org-export-file session
                                     yeah-service-ui-export-directory)))
    (find-file file)))

(defun yeah-service-ui-export ()
  "Export this service journal as an Org file and open it."
  (interactive)
  (yeah-service-ui--export))

(defun yeah-service-ui-stop ()
  "Stop the service this buffer drives and close the buffer.
The service Emacs ends with it: a Yeah that only closed its buffer
would keep running, and the person would have to restart Emacs to be
rid of it."
  (interactive)
  (let ((name (or yeah-service-ui--name "default")))
    (when (and yeah-service-ui--client
               (yeah-client-p yeah-service-ui--client)
               (yeah-client-connection yeah-service-ui--client))
      (yeah-client-close yeah-service-ui--client))
    (yeah-service-stop name)
    (kill-buffer)))

(defun yeah-service-ui--disconnect-message-p (record)
  "Return non-nil when RECORD is one of the transient disconnect notes."
  (and (equal (plist-get record :type) "error")
       (or (plist-get record :disconnected)
           (equal (plist-get record :payload)
                  (yeah-tr "The service disconnected."))
           (string-match-p
            "service disconnected\\|unknown ACP session"
            (or (plist-get record :payload) "")))))

(defun yeah-service-ui-restart ()
  "Restart the service child without discarding this session's history.
The local transcript stays in the buffer while the old child ends;
the same session id is loaded when the new child answers, and replay
records are reconciled by their journal ids instead of appended twice."
  (interactive)
  (unless (derived-mode-p 'yeah-service-ui-mode)
    (user-error "Not in a Yeah service buffer"))
  (let* ((buffer (current-buffer))
         (name (or yeah-service-ui--name "default"))
         (root (or yeah-service-ui--root
                   (and (fboundp 'yeah-journal-current-session)
                        (condition-case nil
                            (plist-get (yeah-journal-current-session) :project)
                          (error nil)))
                   default-directory))
         (session-id yeah-service-ui--session-id)
         (init-file yeah-service-ui--init-file)
         (rules yeah-service-ui--rules)
         (data-home yeah-service-ui--data-home))
    ;; The old connection is ours to close; its sentinel must not stamp a
    ;; disconnect error on a restart the person asked for.
    (yeah-service-ui--flush-stream)
    (when (and yeah-service-ui--client
               (yeah-client-p yeah-service-ui--client)
               (yeah-service-ui--client-live-p yeah-service-ui--client))
      (yeah-client-close yeah-service-ui--client))
    (setq yeah-service-ui--client nil
          yeah-service-ui--busy nil)
    (yeah-service-ui--replace-records
     (cl-remove-if #'yeah-service-ui--disconnect-message-p
                   yeah-service-ui--records))
    (yeah-service-ui--rebuild-record-index)
    (yeah-service-stop name)
    (setq yeah-service-ui--session-id session-id)
    (yeah-service-open
     :name name
     :root root
     :rules rules
     :init-file init-file
     :session-id session-id
     :data-home data-home)
    (when (buffer-live-p buffer)
      (with-current-buffer buffer
        (setq yeah-service-ui--name name
              yeah-service-ui--root root
              yeah-service-ui--init-file init-file
              yeah-service-ui--rules rules
              yeah-service-ui--data-home data-home)
        buffer))))

(defvar yeah-service-ui-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "a") #'yeah-journal-ask-command)
    (define-key map (kbd "s") #'yeah-service-ui-steer)
    (define-key map (kbd "c") #'yeah-service-ui--cancel)
    (define-key map (kbd "r") #'yeah-service-ui-recover)
    (define-key map (kbd "w") #'yeah-service-ui-withdraw)
    (define-key map (kbd "R") #'yeah-service-ui-restart)
    (define-key map (kbd "Q") #'yeah-service-ui-stop)
    map)
  "Keymap of the Yeah service buffer.")

(define-derived-mode yeah-service-ui-mode yeah-journal-mode "Yeah-Service"
  "A buffer driving a Yeah service Emacs."
  (set-keymap-parent yeah-service-ui-mode-map yeah-journal-mode-map)
  (define-key yeah-service-ui-mode-map (kbd "a") #'yeah-journal-ask-command)
  (define-key yeah-service-ui-mode-map (kbd "s") #'yeah-service-ui-steer)
  (define-key yeah-service-ui-mode-map (kbd "c") #'yeah-service-ui--cancel)
  (define-key yeah-service-ui-mode-map (kbd "r") #'yeah-service-ui-recover)
  (define-key yeah-service-ui-mode-map (kbd "w") #'yeah-service-ui-withdraw)
  (define-key yeah-service-ui-mode-map (kbd "R") #'yeah-service-ui-restart)
  (define-key yeah-service-ui-mode-map (kbd "Q") #'yeah-service-ui-stop))

;;;; The mode and the command

(defun yeah-service-ui--driver (journal)
  "Return the service driver for JOURNAL."
  (list :ask (lambda (text _context callback)
                (with-current-buffer (yeah-journal-buffer journal)
                  (yeah-service-ui--send-prompt text callback)))
        :steer (lambda (text context callback)
                 (with-current-buffer (yeah-journal-buffer journal)
                   (yeah-service-ui--send-steering text context callback)))
        :cancel (lambda (callback)
                  (with-current-buffer (yeah-journal-buffer journal)
                    (yeah-service-ui--cancel))
                  (when (functionp callback) (funcall callback t)))
        :export (lambda (callback)
                  (with-current-buffer (yeah-journal-buffer journal)
                    (yeah-service-ui--export))
                  (when (functionp callback) (funcall callback t)))
        :view #'yeah-service-ui--view
        :capabilities '(:ask :steer :cancel :export)))

(defun yeah-service-ui--connect (name buffer)
  "Connect the service NAME and route its messages into BUFFER.
The callbacks capture BUFFER, not a transient value from the caller:
the buffer can be reused while the connection is alive, and a close of
an old connection must never poison the current one."
  (yeah-client-connect
   (yeah-service-socket-path name)
   :on-notification
   (lambda (message)
     (when (equal (plist-get message :method) "session/update")
       (yeah-service-ui--render-update buffer message)))
   :on-request
   (lambda (method params respond)
     (yeah-service-ui--handle-request buffer method params respond))
   :on-close
   (lambda (client)
     (when (buffer-live-p buffer)
       (with-current-buffer buffer
         (when (eq client yeah-service-ui--client)
           (yeah-service-ui--flush-stream)
           (setq yeah-service-ui--busy nil)
           (unless (cl-some (lambda (record)
                              (plist-get record :disconnected))
                            yeah-service-ui--records)
             (yeah-service-ui--append-record
              (yeah-service-ui--disconnected-record)))
           (yeah-service-ui--update-journal)))))))

;;;###autoload
(cl-defun yeah-service-open (&key name root rules init-file session-id data-home)
  "Start or connect to a Yeah service Emacs NAME and drive it from a buffer.
NAME defaults to \"default\".  ROOT is the working directory of the
session; nil takes the project root of `default-directory' or
`default-directory' itself.  RULES is a list of permission rule plists,
or a function returning them, evaluated only when a real start happens;
nil means every effect is asked over the wire.  INIT-FILE, when non-nil,
is loaded in the clean service before the server starts -- the road to
a model for a batch Emacs that never reads the person's init.  DATA-HOME,
when non-nil, is the data directory of the service, so its sessions land
in the store the caller reads.  SESSION-ID, when non-nil, loads that
session again (`session/load') instead of starting a new one.
Return the journal buffer of the service."
  (let* ((name (or name "default"))
         (root (or root
                   (and (fboundp 'yeah-product-project-root)
                        (yeah-product-project-root))
                   (and (fboundp 'project-current)
                        (when-let* ((project (project-current)))
                          (project-root project)))
                   default-directory))
         (existing (gethash name yeah-service--processes))
         (reused (yeah-service-ui--journal-live-p name))
         (journal (yeah-service-ui--journal-for name))
         (buffer (yeah-journal-buffer journal))
         (current-session-id
          (and (buffer-live-p buffer)
               (with-current-buffer buffer
                 (and (derived-mode-p 'yeah-service-ui-mode)
                      yeah-service-ui--session-id))))
         (same-session-p (and session-id current-session-id
                              (equal session-id current-session-id)))
         (old-client (and (buffer-live-p buffer)
                          (with-current-buffer buffer
                            (and (derived-mode-p 'yeah-service-ui-mode)
                                 yeah-service-ui--client))))
         (reuse-client (and old-client
                            (yeah-service-ui--client-live-p old-client)))
         (client nil)
         (fresh-client nil))
    ;; One buffer owns one live connection: re-opening the same session
    ;; focuses it, and switching sessions reuses the connection instead
    ;; of leaking another socket client into the service.
    (when (and same-session-p reuse-client)
      (yeah-layout-show buffer t)
      (cl-return-from yeah-service-open buffer))
    (unless (and existing (process-live-p existing))
      ;; RULES may be a function: yeah-service-start calls it only when a
      ;; start is real -- a call that lands on a socket another process
      ;; serves returned above without asking, and a question whose
      ;; answer would be thrown away is a question the person pays for
      ;; nothing (the entry pack of 2026-12-18).
      (yeah-service-start
       name
       (when init-file
         (format "(load %S)" (expand-file-name init-file)))
       data-home nil
       ;; The service always starts clean: a batch Emacs never reads
       ;; the person's init, so the only road to a model is the init
       ;; file that EXTRA-EVAL loads, or the environment of the plugin
       ;; that raised the service.
       t
       (if (functionp rules) rules (lambda () rules))))
    (if reuse-client
        (setq client old-client)
      (when old-client
        ;; A dead connection is closed before its replacement; an old
        ;; sentinel must not append a second disconnect record.
        (yeah-client-close old-client))
      (setq client (yeah-service-ui--connect name buffer)
            fresh-client t))
    (setf (yeah-journal-driver journal) (yeah-service-ui--driver journal))
    (with-current-buffer buffer
      (yeah-service-ui-mode)
      (setq yeah-journal--current journal
            yeah-service-ui--name name
            yeah-service-ui--root root
            yeah-service-ui--init-file init-file
            yeah-service-ui--rules rules
            yeah-service-ui--data-home data-home
            yeah-service-ui--client client
            ;; A replay is a snapshot for the session it names.  The
            ;; same session keeps its rendered history and reconciles
            ;; replay records by journal id; another session starts a
            ;; clean local projection.
            yeah-service-ui--session-id (if same-session-p session-id nil)
            yeah-service-ui--busy nil
            yeah-service-ui--records (if same-session-p
                                         yeah-service-ui--records
                                       nil)
            yeah-service-ui--records-tail (if same-session-p
                                              yeah-service-ui--records-tail
                                            nil)
            yeah-service-ui--stream-text (if same-session-p
                                             yeah-service-ui--stream-text
                                           nil)
            yeah-service-ui--stream-id (if same-session-p
                                           yeah-service-ui--stream-id
                                         nil)
            yeah-service-ui--stream-journal-id
            (if same-session-p
                yeah-service-ui--stream-journal-id
              nil)
            yeah-service-ui--journal-ids (if same-session-p
                                             yeah-service-ui--journal-ids
                                           (make-hash-table :test 'equal))
            yeah-service-ui--event-id (if same-session-p
                                           yeah-service-ui--event-id
                                         0))
      (unless same-session-p
        (clrhash (yeah-journal-ui-cache journal))
        ;; A service buffer is reused across sessions.  The local
        ;; projection above is new, so its rendered predecessor must go
        ;; too; otherwise an empty new view leaves the old transcript on
        ;; the screen and the person reads a session that is not active.
        (setf (yeah-journal-view journal) nil)
        (yeah-journal-full-render journal nil))
      (when (and same-session-p (null yeah-service-ui--journal-ids))
        (yeah-service-ui--rebuild-record-index))
      (when (and (null init-file) (not reused))
        (yeah-service-ui--append-record
         (yeah-service-ui--note-no-model)))
      (yeah-service-ui--update-journal))
    ;; The editor is a client of Yeah: it announces the events that ACP
    ;; does not have, so that it sees the queue of the session.  A client
    ;; that announces nothing is served plain ACP.
    (when fresh-client
      (yeah-client-request client "initialize"
                           (list :protocolVersion yeah-acp-protocol-version
                                 :clientCapabilities
                                 (yeah-acp-queue-events-capabilities))
                           (lambda (_result _error) nil)))
    (let ((method (if session-id "session/load" "session/new"))
          (params (if session-id
                      (list :sessionId session-id :cwd root :mcpServers nil)
                    (list :cwd root :mcpServers nil))))
      (yeah-client-request
       client method params
       (lambda (result error)
         (when (buffer-live-p buffer)
           (with-current-buffer buffer
             (if error
                 (progn
                   (yeah-service-ui--append-record
                    (list :type "error" :id (yeah-service-ui--next-id "error")
                          :payload (format "%s" error)))
                   (yeah-service-ui--update-journal))
               (setq yeah-service-ui--session-id
                     (or (plist-get result :sessionId) session-id))
               ;; The answer names the model the session runs on now:
               ;; the header of the journal shows it from the start.
               (when-let* ((model (yeah-service-ui--option-value
                                   (plist-get result :configOptions)
                                   yeah-acp-model-option-id)))
                 (unless (cl-some
                          (lambda (record)
                            (and (equal (plist-get record :type)
                                        "session-model")
                                 (equal (format "%s" (plist-get record :model))
                                        (format "%s" model))))
                          yeah-service-ui--records)
                   (yeah-service-ui--append-record
                    (yeah-service-ui--record-model model))))
               (yeah-service-ui--flush-stream)
               (yeah-service-ui--update-journal)))))))
    (yeah-layout-show buffer t)
    buffer))

(defun yeah-service (&optional name)
  "Start or connect to a Yeah service Emacs and drive it from a buffer.
The service always starts clean: with `yeah-service-init-file' set it
loads only that file (the gptel configuration); without it there is no
model, and the buffer says so, naming the init file as the road to one.
A batch Emacs never reads the person's init, so inheritance was never
a road at all.  NAME names the service; the default is \"default\".
The person chooses the standing permissions of the service: `plan' lets
the agent look but not touch, `build' asks the person for every effect
\(this buffer answers over the wire) and `allow' lets the agent edit."
  (interactive)
  (yeah-service-open
   :name (or name "default")
   :init-file yeah-service-init-file
   ;; RULES travels as a function: yeah-service-start asks the person
   ;; only when a start is real.  The default rides in the DEF position,
   ;; so RET accepts "Build" outright -- an initial input that matches
   ;; no candidate once stranded the first launch in [No match] (the
   ;; walk of 2026-12-18).
   :rules (lambda ()
            (yeah-service-ui--rules
             (completing-read
              (yeah-tr "Yeah service permissions: ")
              (list (cons (yeah-tr "Build — ask before changing the world") "build")
                    (cons (yeah-tr "Plan — read only") "plan")
                    (cons (yeah-tr "Auto — unattended, nobody answers") "auto"))
              nil t nil nil "build")))))

(provide 'yeah-service-ui)
;;; yeah-service-ui.el ends here
