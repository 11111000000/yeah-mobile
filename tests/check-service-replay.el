;;; check-service-replay.el --- replay is a snapshot, not a second copy -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:
;;
;; The service UI saw duplicated prompts and phantom permissions in the
;; live phone session: a `session/load' replayed records that the buffer
;; already held, and `permission_auto' reached the editor without the
;; tool-call id stored in the journal.  This check holds the wire-to-view
;; contract and the restart snapshot.

;;; Code:

(require 'cl-lib)
(require 'yeah-service-ui)

(defvar check-service-replay--failures nil)

(defun check-service-replay--note (ok what)
  (unless ok
    (setq check-service-replay--failures
          (cons what check-service-replay--failures))
    (message "FAIL %s" what)))

(defun check-service-replay--update (buffer update)
  (yeah-service-ui--render-update
   buffer
   (list :method "session/update"
         :params (list :sessionId "s1" :update update))))

(let* ((buffer (generate-new-buffer " *service-replay-check*")))
  (with-current-buffer buffer
    (yeah-service-ui-mode)
    (setq yeah-service-ui--records nil
          yeah-service-ui--journal-ids (make-hash-table :test 'equal)
          yeah-service-ui--event-id 0)
    (let ((user (list :sessionUpdate "user_message_chunk"
                      :content (list :type "text" :text "one prompt")
                      :recordId 7)))
      (check-service-replay--update buffer user)
      (check-service-replay--update buffer user))
    (check-service-replay--note
     (= 1 (cl-count-if (lambda (record)
                         (equal (plist-get record :type) "user-message"))
                       yeah-service-ui--records))
     "a replayed user prompt was appended twice")
    (check-service-replay--update
     buffer
     (list :sessionUpdate "permission_auto"
           :action "bash" :resource "shell" :effect "allow"
           :toolCallId "call-42" :recordId 8))
    (let ((permission
           (cl-find-if (lambda (record)
                         (equal (plist-get record :type) "permission-auto"))
                       yeah-service-ui--records)))
      (check-service-replay--note
       (and permission
            (equal (plist-get permission :tool_call_id) "call-42"))
       "permission-auto lost its tool-call id")
      ;; The same update replayed again must reconcile by journal id.
      (check-service-replay--update
       buffer
       (list :sessionUpdate "permission_auto"
             :action "bash" :resource "shell" :effect "allow"
             :toolCallId "call-42" :recordId 8)))
    (check-service-replay--note
     (= 1 (cl-count-if (lambda (record)
                         (equal (plist-get record :type) "permission-auto"))
                       yeah-service-ui--records))
     "a replayed permission-auto was appended twice")
    ;; An answer that was streamed before record ids were present is
    ;; reconciled with its complete replay instead of becoming two
    ;; assistant messages.
    (check-service-replay--update
     buffer
     (list :sessionUpdate "agent_message_chunk"
           :content (list :type "text" :text "answer")))
    (check-service-replay--update
     buffer
     (list :sessionUpdate "agent_message_chunk"
           :content (list :type "text" :text "answer complete")
           :recordId 9))
    (check-service-replay--note
     (= 1 (cl-count-if (lambda (record)
                         (equal (plist-get record :type) "assistant-message"))
                       yeah-service-ui--records))
     "a streamed answer was duplicated by its replay")
    ;; Restart keeps the transcript and removes only the transient
    ;; disconnect note from the old connection.
    (setq yeah-service-ui--name "restart-check"
          yeah-service-ui--session-id "s1"
          yeah-service-ui--root "/tmp"
          yeah-service-ui--records
          (append yeah-service-ui--records
                  (list (yeah-service-ui--disconnected-record))))
    (let ((before (length yeah-service-ui--records))
          (seen nil))
      (cl-letf (((symbol-function 'yeah-service-stop)
                 (lambda (_name) (setq seen (cons 'stopped seen)) t))
                ((symbol-function 'yeah-service-open)
                 (lambda (&rest args)
                   (setq seen (cons args seen))
                   buffer)))
        (yeah-service-ui-restart))
      (check-service-replay--note
       (and (cl-find 'stopped seen)
            (let ((args (car (seq-filter #'listp seen))))
              (and args
                   (equal (plist-get args :session-id) "s1"))))
       "restart did not stop and reopen the same session")
      (check-service-replay--note
       (< (length yeah-service-ui--records) before)
       "restart kept the transient disconnect note")))
  (when (buffer-live-p buffer)
    (kill-buffer buffer)))

;; One live service buffer keeps one connection: opening the same
;; session focuses the buffer, and switching sessions reuses the client
;; instead of leaking another socket connection.
(let* ((journal (yeah-service-ui--journal-for "replay-reuse-check"))
       (buffer (yeah-journal-buffer journal)))
  (unwind-protect
      (progn
        (with-current-buffer buffer
          (yeah-service-ui-mode)
          (setq yeah-service-ui--client 'fake-client
                yeah-service-ui--session-id "s1"))
        (let ((connects 0)
              (requests nil))
          (cl-letf (((symbol-function 'yeah-client-connect)
                     (lambda (&rest _) (setq connects (1+ connects)) 'new))
                    ((symbol-function 'yeah-client-request)
                     (lambda (_client method _params _callback)
                       (push method requests)))
                    ((symbol-function 'yeah-service-start)
                     (lambda (&rest _) nil)))
            (yeah-service-open :name "replay-reuse-check" :root "/tmp"
                               :session-id "s1")
            (check-service-replay--note
             (= connects 0)
             "reopening the same session leaked a second client")
            (yeah-service-open :name "replay-reuse-check" :root "/tmp"
                               :session-id "s2")
            (check-service-replay--note
             (and (= connects 0)
                  (cl-find "session/load" requests :test #'equal))
             "switching sessions did not reuse the live client")))
    (when (buffer-live-p buffer) (kill-buffer buffer)))))

(if check-service-replay--failures
    (kill-emacs 1)
  (message "service-replay: replay is one snapshot and permission ids survive")
  (kill-emacs 0))

;;; check-service-replay.el ends here
