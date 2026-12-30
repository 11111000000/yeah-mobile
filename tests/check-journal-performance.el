;;; check-journal-performance.el --- compact journal invariants -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:
;;
;; The journal keeps a compact skeleton in the common case.  This
;; check holds the pieces that make that safe: one tool icon, a compact
;; projection without heavy result bodies, an incremental projection
;; across append-only growth, a stable service record head, the
;; minimal/conversation coalescing, the canonical Android project root,
;; and the lazy JSONL detail reader.

;;; Code:

(require 'cl-lib)
(require 'json)
(require 'yeah-journal)
(require 'yeah-journal-details)
(require 'yeah-product)
(require 'yeah-service-ui)
(require 'yeah-ui)

(defvar check-journal-performance--failures nil)

(defun check-journal-performance--note (ok reason)
  "Record REASON unless OK."
  (unless ok
    (push reason check-journal-performance--failures)))

(defun check-journal-performance--pua-p (string)
  "Return non-nil when STRING starts with a private-use glyph."
  (and (stringp string)
       (> (length string) 0)
       (let ((char (aref string 0)))
         (and (>= char #xe000) (<= char #xf8ff)))))

;; One tool row must not draw two semantic icons: the outline marker
;; carries the tool icon and the label must suppress its own.
(let* ((block (list :kind :tool :id "tool-1" :tool "bash"
                    :summary "bash: echo hi" :state "done"))
       (seen nil)
       (yeah-journal-preset 'audit)
       (yeah-journal--view-level 'journal)
       (text
        (cl-letf (((symbol-function 'yeah-journal--outline-icon)
                   (lambda (kind _face)
                     (and (eq kind 'tool) "T")))
                  ((symbol-function 'yeah-faces-label)
                   (lambda (kind label &optional icon)
                     (push (list kind label icon) seen)
                     (format "%s" label))))
          (yeah-journal--render-tool block))))
  (check-journal-performance--note
   (cl-some (lambda (entry)
              (and (eq (nth 0 entry) 'tool)
                   (eq (nth 2 entry) 'never)))
            seen)
   "the tool heading did not suppress its second icon")
  (check-journal-performance--note
   (stringp text)
   "the tool heading did not render"))

;; The compact projection keeps the summary but not the result body;
;; the full projection preserves it for audit/details.
(let* ((big (make-string 12000 ?x))
       (records
        (list
         (list :type "tool-request" :id "r1" :tool "bash"
               :args "(:command \"echo\")" :tool_call_id "call-1")
         (list :type "tool-end" :id "e1" :tool "bash" :ok t
               :payload big :tool_call_id "call-1")))
       (yeah-ui--compact-details t)
       (compact (yeah-ui-view records))
       (tool (car (plist-get (car (plist-get compact :blocks)) :children)))
       (full (let ((yeah-ui--compact-details nil))
               (yeah-ui-view records)))
       (full-tool (car (plist-get (car (plist-get full :blocks)) :children))))
  (check-journal-performance--note
   (null (plist-get tool :result))
   "the compact projection kept the full tool result")
  (check-journal-performance--note
   (eql (plist-get tool :result-chars) (length big))
   "the compact projection lost the result size")
  (check-journal-performance--note
   (stringp (plist-get tool :summary))
   "the compact projection lost the tool summary")
  (check-journal-performance--note
   (equal (plist-get full-tool :result) big)
   "the audit projection lost the full tool result"))

;; Append-only growth preserves the head and reuses unchanged blocks in
;; the incremental projection.
(let* ((records (list (list :type "user-message" :id "u1" :payload "hello")))
       (head records)
       (cache (make-hash-table :test 'eq))
       (first-view (yeah-ui-view-cached records cache)))
  (setcdr (last records)
          (list (list :type "assistant-message" :id "a1" :payload "hi")))
  (let ((second-view (yeah-ui-view-cached records cache)))
    (check-journal-performance--note
     (eq head records)
     "the record list changed its head")
    (check-journal-performance--note
     (eq (car (plist-get first-view :blocks))
         (car (plist-get second-view :blocks)))
     "the cached projection rebuilt an unchanged block")))

;; The service mirror appends through a stable tail.
(with-temp-buffer
  (setq-local yeah-service-ui--records nil)
  (setq-local yeah-service-ui--records-tail nil)
  (setq-local yeah-service-ui--journal-ids (make-hash-table :test 'equal))
  (yeah-service-ui--append-record
   (list :type "user-message" :id "u1" :payload "hello"))
  (let ((head yeah-service-ui--records))
    (yeah-service-ui--append-record
     (list :type "assistant-message" :id "a1" :payload "hi"))
    (check-journal-performance--note
     (eq head yeah-service-ui--records)
     "the service record append changed the head")
    (check-journal-performance--note
     (= (length yeah-service-ui--records) 2)
     "the service record append lost a record")))

;; Minimal chat hides grants and coalesces continued activity blocks;
;; conversation keeps the dim grant and therefore the block boundary.
(let* ((tool1 (list :kind :tool :id "t1" :tool "bash"))
       (tool2 (list :kind :tool :id "t2" :tool "bash"))
       (blocks
        (list
         (list :kind :activity :id "a1" :children (list tool1))
         (list :kind :bookkeeping :event-type "permission-auto"
               :text "bash · allowed without a question")
         (list :kind :activity :id "a2" :continued t
               :children (list tool2))))
       (view (list :blocks blocks)))
  (let ((yeah-journal--view-level 'chat)
        (yeah-journal-preset 'minimal))
    (let ((visible (yeah-journal--visible-blocks view)))
      (check-journal-performance--note
       (= (length visible) 1)
       "minimal chat did not coalesce continued activities")
      (check-journal-performance--note
       (= (length (plist-get (car visible) :children)) 2)
       "minimal chat lost a coalesced tool child")))
  (let ((yeah-journal--view-level 'chat)
        (yeah-journal-preset 'conversation)
        (yeah-journal-bookkeeping 'dim))
    (check-journal-performance--note
     (= (length (yeah-journal--visible-blocks view)) 3)
     "conversation chat lost its dim grant boundary")))

;; The service callback projects outside the journal buffer; the
;; explicit journal handle must still honor the journal's audit view.
(let* ((buffer (generate-new-buffer " *yeah-journal-level*"))
       (journal (yeah-journal--make :buffer buffer))
       (yeah-journal-preset 'minimal)
       (yeah-journal-default-view 'chat))
  (unwind-protect
      (progn
        (with-current-buffer buffer
          (setq-local yeah-journal--view-level 'journal))
        (check-journal-performance--note
         (yeah-journal--details-inline-p journal)
         "an explicit journal did not keep its audit view")
        (with-current-buffer buffer
          (setq-local yeah-journal--view-level 'chat))
        (check-journal-performance--note
         (not (yeah-journal--details-inline-p journal))
         "an explicit journal did not keep its compact chat view"))
    (kill-buffer buffer)))

;; The app-data parent normalizes to the durable HOME child.
(let* ((root (make-temp-file "yeah-root-" t))
       (home (expand-file-name "files" root))
       (process-environment
        (cons (concat "HOME=" home) process-environment)))
  (make-directory home t)
  (check-journal-performance--note
   (equal (yeah-product--canonical-root root)
          (file-name-as-directory (file-truename home)))
   "the Android project root did not normalize to HOME/files")
  (delete-directory root t))

;; The details reader finds the raw records by id without touching the
;; rest of the JSONL file.
(let ((file (make-temp-file "yeah-details-")))
  (unwind-protect
      (progn
        (with-temp-file file
          (insert (json-encode
                   (list :type "tool-request" :id "r1"
                         :tool_call_id "call-1" :args "(:command \"echo\")"))
                  "\n")
          (insert (json-encode
                   (list :type "tool-end" :id "e1"
                         :tool_call_id "call-1" :payload "ok"))
                  "\n")
          (insert (json-encode
                   (list :type "tool-end" :id "other"
                         :tool_call_id "call-2" :payload "other"))
                  "\n"))
        (let ((records (yeah-journal-details--read-file
                        file '("call-1"))))
          (check-journal-performance--note
           (= (length records) 2)
           "the details reader did not return both matching records")))
    (delete-file file)))

(if check-journal-performance--failures
    (progn
      (dolist (failure check-journal-performance--failures)
        (message "journal-performance: %s" failure))
      (kill-emacs 1))
  (message "journal-performance: compact projection, cache and details hold")
  (kill-emacs 0))

;;; check-journal-performance.el ends here
