;;; check-approval-quiet-insert.el --- letters answer the question view -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The journal of v0.69 named «byte-code: Buffer is read-only:
;; #<buffer *Yeah Approval*>» nine times: a tap on the field of the
;; question raised the keyboard, the letter reached the read-only
;; view and the insert barfed, and each echo killed the press.  This
;; check holds the quiet answer `yeah-settings' installs: the mode
;; maps of the read-only surfaces carry the remap of
;; `self-insert-command' and of `delete-backward-char', the command
;; the remap names signals nothing, writes no buffer, and answers in
;; words; the answer keys of the views survive the install; and the
;; control bites: the same bare insert in the same read-only buffer
;; without the guard must signal buffer-read-only -- a check that
;; cannot fail is a comment.
;;
;;   emacs -Q --batch -L payload/yeah-mobile/yeah \
;;     -l tests/check-approval-quiet-insert.el
;;
;; Exit 0 -- every invariant holds; 1 -- a FAIL names what broke.

;;; Code:

(require 'cl-lib)
(require 'yeah-settings)
(require 'yeah-approval-ui)
(require 'yeah-grants-ui)

(defvar yeah-check-quiet--failures nil)

(defun yeah-check-quiet--fail (reason)
  (setq yeah-check-quiet--failures
        (cons reason yeah-check-quiet--failures))
  (message "FAIL %s" reason))

;; 1. the guard rides the remap road of every read-only surface: the
;; command loop resolves an ordinary key to self-insert-command and
;; asks `command-remapping' (keyboard.c:11863-11868), and the same
;; road runs the quail self-insert of the phone.
(dolist (map-name '(yeah-approval-mode-map
                    yeah-approvals-list-mode-map
                    yeah-grants-mode-map))
  (unless (and (boundp map-name)
               (eq (lookup-key (symbol-value map-name)
                               [remap self-insert-command])
                   #'yeah-settings-quiet-keystroke))
    (yeah-check-quiet--fail (format "%S misses the self-insert guard" map-name)))
  (unless (and (boundp map-name)
               (eq (lookup-key (symbol-value map-name)
                               [remap delete-backward-char])
                   #'yeah-settings-quiet-keystroke))
    (yeah-check-quiet--fail (format "%S misses the delete guard" map-name))))

;; 2. the keys of the views survive: the guard answers letters that
;; name nothing, never the answers the person pressed the view for.
(dolist (pair '((?o . yeah-approval-allow-once)
                (?s . yeah-approval-allow-session)
                (?p . yeah-approval-allow-project)
                (?a . yeah-approval-allow-always)
                (?r . yeah-approval-reject)
                (?d . yeah-approval-toggle-details)
                (?l . yeah-approval-ui-pick)))
  (unless (eq (lookup-key yeah-approval-mode-map
                          (vector (car pair)))
              (cdr pair))
    (yeah-check-quiet--fail
     (format "the answer key %c no longer runs %S" (car pair) (cdr pair)))))
(dolist (pair '((?q . yeah-approval-ui-close-list)))
  (let ((binding (lookup-key yeah-approvals-list-mode-map
                             (vector (car pair)))))
    (unless (eq binding (cdr pair))
      (yeah-check-quiet--fail
       (format "the list lost %c to %S" (car pair) binding)))))
(dolist (pair '((?r . yeah-grants-ui-revoke-at-point)
                (?R . yeah-grants-ui-revoke-action-at-point)
                (?g . yeah-grants-ui-refresh)
                (?q . yeah-grants-ui-close)))
  (unless (eq (lookup-key yeah-grants-mode-map (vector (car pair)))
              (cdr pair))
    (yeah-check-quiet--fail
     (format "the grants ledger lost %c" (car pair)))))

;; 3. inside a live approval buffer the remap answers an ordinary key.
(let ((message-log-max nil))
  (with-temp-buffer
    (yeah-approval-mode)
    (let ((inhibit-read-only t)) (insert "question text"))
    (when (eq (command-remapping 'self-insert-command)
              'self-insert-command)
      (yeah-check-quiet--fail
       "in the approval buffer an ordinary key still means
self-insert: command-remapping does not see the guard"))
    ;; batch answers `current-message' from a redisplay that never
    ;; happens, so the words of the answer are captured at their
    ;; source: the call to `message'.
    (let (err answered)
      (cl-letf (((symbol-function 'message)
                 (lambda (format-string &rest args)
                   (setq answered
                         (apply #'format format-string args)))))
        (condition-case e
            (funcall (command-remapping 'self-insert-command))
          (error (setq err e))))
      (when err
        (yeah-check-quiet--fail
         (format "the guarded key signalled: %s"
                 (error-message-string err))))
      (unless (equal (buffer-string) "question text")
        (yeah-check-quiet--fail
         (format "the guarded key changed the question to %S"
                 (buffer-string))))
      (unless (equal answered yeah-settings-quiet-keystroke-message)
        (yeah-check-quiet--fail
         (format "the guarded key answered %S, expected %S"
                 answered
                 yeah-settings-quiet-keystroke-message))))))

;; 4. the control bites: the bare insert in the same read-only view
;; signals the very error of the journal -- or the guard of 3 is
;; holding back nothing.
(let ((barfed nil))
  (with-temp-buffer
    (yeah-approval-mode)
    (let ((inhibit-read-only t)) (insert "question text"))
    ;; un-guard: the shape of v0.69 before the quiet answer
    (local-set-key [remap self-insert-command] nil)
    (condition-case e
        (let ((inhibit-quit t)
              (this-command 'self-insert-command)
              (last-command-event ?z))
          (call-interactively 'self-insert-command))
      (buffer-read-only (setq barfed e)))
    (unless barfed
      (yeah-check-quiet--fail
       "the control did not bite: a bare self-insert in the read-only
approval buffer signalled nothing, so no guard was needed and this
check proves nothing"))))

(if yeah-check-quiet--failures
    (progn
      (message "check-approval-quiet-insert: %d FAIL(s)"
               (length yeah-check-quiet--failures))
      (kill-emacs 1))
  (message "check-approval-quiet-insert: OK -- letters answer with words")
  (kill-emacs 0))
;;; check-approval-quiet-insert.el ends here
