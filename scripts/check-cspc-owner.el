;;; check-cspc-owner.el --- C-SPC belongs to the system layout -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The request of 2026-12-27 (Samsung keyboard): C-SPC rides to the
;; system layout switch and the mark chord is C-;.  This check holds
;; the subjects of the flip: an installation whose settings.el
;; carries no explicit choice line migrates to nil -- no file and a
;; commented line alike; an explicit line wins, t stays t; the
;; template ships the active nil choice line; C-; binds
;; `set-mark-command'.  The control bites: with the choice line
;; blinded, an explicit t must flip -- a check that cannot fail is a
;; comment.
;;
;;   emacs -Q --batch -L payload/yeah-mobile/yeah \
;;     -l tests/check-cspc-owner.el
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

(defun yeah-check--home-with (content)
  "A fresh settings home; CONTENT written into settings.el, nil skips it."
  (let ((home (make-temp-file "yeah-cspc" t)))
    (when content
      (write-region content nil
                    (expand-file-name "settings.el" home)
                    nil 'silent))
    home))

(defun yeah-check--migration-lands (content expected what)
  "After the migration of a home with CONTENT the owner is EXPECTED."
  (let ((yeah-mobile-home (yeah-check--home-with content))
        (android-intercept-control-space t))
    (yeah-touch--cspc-default)
    (unless (eq android-intercept-control-space expected)
      (yeah-check--fail
       (format "%s: the key landed with %S, expected %S"
               what android-intercept-control-space expected)))))

;; 1. the migration: no file, a commented line, an explicit choice.
(yeah-check--migration-lands nil nil "no settings.el")
(yeah-check--migration-lands
 ";; (setq android-intercept-control-space nil)\n" nil
 "a commented line is not a choice")
(yeah-check--migration-lands
 "(setq android-intercept-control-space t)\n" t
 "an explicit t stays t")
(yeah-check--migration-lands
 "(setq android-intercept-control-space nil)\n" t
 "an explicit nil is left for settings.el to load")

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

;; 4. the control bites: with the choice line blinded, an explicit t
;; must flip -- the same run must fail.
(let ((yeah-mobile-home (yeah-check--home-with
                         "(setq android-intercept-control-space t)\n"))
      (android-intercept-control-space t)
      (saved yeah-touch--cspc-settings-line))
  (unwind-protect
      (progn
        (setq yeah-touch--cspc-settings-line "^[ \t]*never-matches[ \t]*$")
        (yeah-touch--cspc-default)
        (unless (eq android-intercept-control-space nil)
          (yeah-check--fail
           "control: an explicit t survived the blinded choice line -- the check cannot fail, it is a comment")))
    (setq yeah-touch--cspc-settings-line saved)))

(if yeah-check--failures
    (progn
      (message "FAILED: %d failure(s)" (length yeah-check--failures))
      (kill-emacs 1))
  (message "OK: C-SPC rides to the system layout, the mark chord is C-;, the control bites")
  (kill-emacs 0))

;;; check-cspc-owner.el ends here
