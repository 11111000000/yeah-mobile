;;; check-journal-continues-the-projection.el -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The fork rebase of 2026-12-30 (wave A): the phone's journal must
;; continue the projection from the incremental cache, not fold every
;; record on every tick.  The stale fork had dropped the cache argument
;; of `yeah-product--view' and the `ui-cache' slot of the journal, so the
;; phone paid a full O(N) rebuild every half second (0.43 -> 3.8 s as the
;; session grew).  This check opens a real session, refreshes it, and
;; asserts the cache advanced; a second refresh after one new record
;; continues from the tail instead of rebuilding.
;;
;; Exit codes: 0 -- the projection is continued from the cache; 1 -- not.

;;; Code:

(require 'cl-lib)
(require 'yeah-approval)
(require 'yeah-product)
(require 'yeah-journal)

(let* ((failures nil)
       (project (make-temp-file "yeah-continue-" t))
       (yeah-data-home (make-temp-file "yeah-continue-data-" t))
       (yeah-product-refresh-interval 30)
       (buffer nil))
  (unwind-protect
      (progn
        (setq buffer
              (yeah-product-open
               project
               (lambda (_prompt callback) (funcall callback "ok"))
               #'yeah-approval-policy-decision))
        (with-current-buffer buffer
          (let* ((journal yeah-journal--current)
                 (cache (yeah-journal-ui-cache journal))
                 (session (yeah-control-session yeah-product--control)))
            (unless (hash-table-p cache)
              (push "the journal carries no incremental projection cache"
                    failures))
            (yeah-events-write session "user-message" :payload "first")
            (yeah-product--refresh)
            (let ((done (gethash 'processed cache)))
              (unless (and (numberp done) (> done 0))
                (push (format "the cache did not advance: %s" done)
                      failures))
              ;; One more record: the projection continues from the tail.
              (yeah-events-write session "user-message" :payload "second")
              (yeah-product--refresh)
              (let ((done2 (gethash 'processed cache)))
                (unless (and (numberp done2) (= done2 (1+ done)))
                  (push (format "the projection rebuilt instead of continuing: %s -> %s"
                                done done2)
                        failures)))))))
    (when (buffer-live-p buffer)
      (kill-buffer buffer))
    (ignore-errors (delete-directory project t))
    (ignore-errors (delete-directory yeah-data-home t)))
  (dolist (failure failures)
    (message "continue-projection: %s" failure))
  (kill-emacs (if failures 1 0)))

;;; check-journal-continues-the-projection.el ends here
