;;; check-auto-grant-beside-call.el --- an auto grant stays beside its call -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:
;;
;; The phone walk of 2026-12-30 saw auto-allowed permission notes
;; collected after the Activity even though the journal records each
;; grant beside its tool request.  The mobile projection keeps the
;; grant in place and continues the activity without a second heading.

;;; Code:

(require 'cl-lib)
(require 'yeah-approval)
(require 'yeah-journal)
(require 'yeah-perm)
(require 'yeah-session)
(require 'yeah-tools)
(require 'yeah-turn)
(require 'yeah-ui)

(let ((failures nil)
      ;; The grant line is a conversation/audit affordance; the minimal
      ;; phone chat hides it and coalesces the calls above this check.
      (yeah-journal-preset 'conversation))
  (yeah-tools-reset-for-test)
  (yeah-perm-rules-reset-for-test)
  (yeah-tools-register
   (list :name "probe" :description "probe" :risk "execute" :input nil
         :handler (lambda () "ok")))
  (let* ((root (make-temp-file "yeah-auto-grant-" t))
         (session (yeah-session-open "auto-grants" root root))
         (turn (yeah-turn--make :session session :id "t1"))
         (answerer
          (yeah-approval-profile-answerer
           "auto"
           (lambda (_request)
             (list :effect :allow :reply :once :auto t)))))
    (yeah-turn--prepare turn answerer 0 (list (list :name "probe")))
    (yeah-turn--prepare turn answerer 1 (list (list :name "probe")))
    (let* ((records (plist-get session :records))
           (types (mapcar (lambda (record) (plist-get record :type))
                          records))
           (view (yeah-ui-view records))
           (journal (yeah-journal-open nil view "*Yeah auto grants*")))
      (unless (equal types '("header" "tool-request" "permission-auto"
                             "tool-request" "permission-auto"))
        (push (format "the auto calls were not recorded in order: %S" types)
              failures))
      (unwind-protect
          (with-current-buffer (yeah-journal-buffer journal)
            (let* ((text (buffer-string))
                   (first-call (string-match "\\*\\* probe" text))
                   (first-grant
                    (string-match "probe nil · allowed without a question" text))
                   (second-call
                    (and first-grant
                         (string-match "\\*\\* probe" text (1+ first-grant))))
                   (second-grant
                    (string-match "probe nil · allowed without a question"
                                  text (1+ (or second-call 0))))
                   (headings
                    (how-many "^\\* Activity$" (point-min) (point-max)))
                   (grants
                    (how-many "allowed without a question"
                              (point-min) (point-max))))
              (unless (= headings 1)
                (push (format "the activity kept %d headings, not one"
                              headings)
                      failures))
              (unless (= grants 2)
                (push "the two auto grants did not reach the journal" failures))
              (unless (and first-call first-grant second-call second-grant
                           (< first-call first-grant
                              second-call second-grant))
                (push (format "the auto grants did not stay beside their calls: %S"
                              (list first-call first-grant
                                    second-call second-grant))
                      failures))
              (goto-char (point-min))
              (search-forward "probe nil · allowed without a question")
              (when (get-char-property (1- (point)) 'invisible)
                (push "the first auto grant was hidden inside a folded call"
                      failures))))
        (yeah-journal-close journal)))
    (delete-directory root t))
  (dolist (failure failures)
    (message "auto-grant-beside-call: %s" failure))
  (if failures
      (kill-emacs 1)
    (kill-emacs 0)))

;;; check-auto-grant-beside-call.el ends here
