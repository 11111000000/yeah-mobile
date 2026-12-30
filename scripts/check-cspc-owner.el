;;; check-cspc-owner.el --- C-SPC belongs to the system layout -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The request of 2026-12-27 (Samsung keyboard): C-SPC rides to the
;; system layout switch and the mark chord is C-;.  This check holds
;; the stronger phone law: C-SPC is never Emacs: set-mark, even when
;; an old settings.el carries an explicit t.  The template ships nil,
;; C-; binds `set-mark-command', and settings.el is loaded again by
;; yeah-splash--load-settings before the UI can use the key.
;;
;;   emacs -Q --batch -L payload/yeah-mobile/yeah \
;;     -l scripts/check-cspc-owner.el
;;
;; Exit 0 -- the key rides to the system; 1 -- a FAIL names what broke.

;;; Code:

(require 'cl-lib)
(require 'yeah-touch)

;; The phone's init defines `yeah-mobile-home'
;; (patches/EmacsApplication-bootstrap.patch); batch has no init, so
;; the check names the variable.  The port variable needs its defvar
;; with the C default: a one-argument defvar leaves a void variable
;; lexical, and a let over it would stay invisible to the helper.
(defvar yeah-mobile-home nil)
(defvar android-intercept-control-space t)

(defvar yeah-check--failures nil)

(defun yeah-check--fail (reason)
  (setq yeah-check--failures (cons reason yeah-check--failures))
  (message "FAIL %s" reason))

(defun yeah-check--force-system (initial what)
  "Run the phone policy from INITIAL and require the system owner.
WHAT names the case in a failure."
  (let ((android-intercept-control-space initial)
        (window-system 'android))
    (yeah-touch--cspc-default)
    (unless (eq android-intercept-control-space nil)
      (yeah-check--fail
       (format "%s: the key stayed %S, expected nil"
               what android-intercept-control-space)))))

;; 1. The phone policy ignores any older settings choice.
(yeah-check--force-system t "an explicit t from settings.el")
(yeah-check--force-system nil "an explicit nil from settings.el")

;; 2. the mark chord: C-; binds set-mark-command.
(let ((saved (lookup-key global-map (kbd "C-;"))))
  (unwind-protect
      (progn
        (yeah-touch--install-mark-chord)
        (unless (eq (lookup-key global-map (kbd "C-;"))
                    #'set-mark-command)
          (yeah-check--fail "C-; does not bind set-mark-command")))
    (if (and saved (not (numberp saved)))
        (global-set-key (kbd "C-;") saved)
      (global-unset-key (kbd "C-;")))))

;; 3. the template ships the active nil choice line.
(let* ((yeah-dir (file-name-directory (locate-library "yeah-touch")))
       (template (expand-file-name
                  "settings-template.el"
                  (file-name-directory (directory-file-name yeah-dir)))))
  (with-temp-buffer
    (condition-case err
        (insert-file-contents template)
      (error (yeah-check--fail
              (format "the template is unreadable: %s"
                      (error-message-string err)))))
    (goto-char (point-min))
    (unless (re-search-forward
             "^[ \t]*(setq[ \t]+android-intercept-control-space[ \t]+nil)[ \t]*$"
             nil t)
      (yeah-check--fail
       "the template carries no active nil choice line"))))

(if yeah-check--failures
    (progn
      (message "FAILED: %d failure(s)" (length yeah-check--failures))
      (kill-emacs 1))
  (message "OK: C-SPC rides to the system layout, the mark chord is C-;, the control bites")
  (kill-emacs 0))

;;; check-cspc-owner.el ends here
