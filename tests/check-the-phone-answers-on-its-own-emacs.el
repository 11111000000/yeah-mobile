;;; check-the-phone-answers-on-its-own-emacs.el --- the phone clothes on the phone's Emacs -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:
;;
;; The mobile checks run under the host Emacs (30.2); the phone carries
;; Emacs 31.1. This check proves the phone clothes load and the touch
;; road answers under the Android feature, on whatever Emacs runs it --
;; the wrapper `scripts/check-phone-emacs.sh' runs it on the 31.1 stand,
;; the Emacs of the phone, and a missing stand answers unknown (3).
;;
;; It provides `android' before loading the payload, so the kernel's
;; existing `featurep android' conditions take the phone road (the
;; direction of PLAN.md: dissolve the forks behind that feature). It
;; asserts the header button binds every guarded pointer road -- finger
;; (mouse-1), stylus (mouse-3), the press that runs nothing, and the
;; guarded drag -- and that a press alone runs no action.
;;
;; Honest limit: a provided `android' feature is not Android. The window
;; system, the fonts and the suspension of the real phone are not here;
;; the device smoke proves those. This check proves the Elisp roads.
;;
;; Exit codes: 0 — the phone clothes answer; 1 — they do not.

;;; Code:

(require 'cl-lib)

;; The phone road, before the payload loads.
(provide 'android)

(require 'yeah-touch)
(require 'yeah-compose)

(defvar check-phone-emacs--failures nil)

(defun check-phone-emacs--note (what ok)
  "Note WHAT as a failure unless OK."
  (unless ok (push what check-phone-emacs--failures)))

(let* ((ran nil)
       (segment (yeah-touch--header-button
                 "Тест" (lambda () (interactive) (setq ran t))))
       (map (get-text-property 0 'keymap segment)))
  (check-phone-emacs--note "the Android feature is provided" (featurep 'android))
  (check-phone-emacs--note "the header button carries a keymap" (keymapp map))
  (dolist (key '([header-line mouse-1] [header-line mouse-3]
                 [header-line down-mouse-1] [header-line down-mouse-3]
                 [header-line drag-mouse-1] [header-line drag-mouse-3]))
    (check-phone-emacs--note
     (format "the header button binds %S" key)
     (commandp (lookup-key map key))))
  ;; A press alone runs nothing: the guarded release answers only when
  ;; the pointer stayed (the walk of 2026-12-23).
  (funcall (lookup-key map [header-line down-mouse-1]))
  (check-phone-emacs--note "a press alone ran the action" (not ran)))

;; The composer Send lives in the field and answers the same roads.
(let ((in-field (get-text-property 0 'keymap (yeah-compose--send-button))))
  (check-phone-emacs--note "the in-field Send carries a keymap" (keymapp in-field))
  (dolist (key '([mouse-1] [mouse-3] [drag-mouse-1] [drag-mouse-3]))
    (check-phone-emacs--note
     (format "the in-field Send binds %S" key)
     (commandp (lookup-key in-field key)))))

(message "phone-emacs: ran on %s" (emacs-version))

(if check-phone-emacs--failures
    (progn
      (dolist (f (reverse check-phone-emacs--failures))
        (message "phone-emacs: %s" f))
      (kill-emacs 1))
  (message "phone-emacs: the phone clothes load and the touch road answers")
  (kill-emacs 0))

;;; check-the-phone-answers-on-its-own-emacs.el ends here
