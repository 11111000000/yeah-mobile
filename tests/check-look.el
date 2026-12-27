;;; check-look.el --- the dressed mode line of the phone -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The kernel keeps the plain pulse (the owner's decision of
;; 2026-12-24); this check holds the dress of the phone to its own
;; laws: the curved caps carry the NerdFont family and the colors of
;; the stages they join, the line fills the width it is given without
;; overflowing, the narrow phone drops the model before the state,
;; the plain fallback carries no private-use glyph, and nil returns
;; the kernel's pulse whole.

;; Exit codes: 0 -- every law holds; 1 -- one does not.

;;; Code:

(require 'cl-lib)
(require 'nerd-icons)
(require 'yeah-look)

(defvar yeah-check-look--failures nil)

(defun yeah-check-look--note (what ok)
  "Note a failure unless OK is non-nil."
  (unless ok
    (push what yeah-check-look--failures)))

(defun yeah-check-look--strings (format)
  "Return the string parts of the composed mode-line FORMAT."
  (delq nil (mapcar (lambda (part) (when (stringp part) part)) format)))

(defun yeah-check-look--view ()
  "Return a small journal VIEW with a live run."
  (list :status (list :state 'running :pending-approval-count 0)
        :session (list :model "z.ai/glm-5.3-flash")
        :usage (list :reported-p t :input 1200 :output 3)))

(defun yeah-check-look--flat (format)
  "Return the concatenated text of the composed FORMAT."
  (apply #'concat (yeah-check-look--strings format)))

(defun yeah-check-look--width (format)
  "Return the display width of the composed FORMAT."
  (apply #'+ (mapcar #'string-width (yeah-check-look--strings format))))

;; The wide phone: the pulse, the caps, the fill.
(cl-letf (((symbol-function 'display-graphic-p) (lambda () t))
          ((symbol-function 'window-width) (lambda () 60)))
  (let* ((format (yeah-look--compose (yeah-check-look--view) "⠋" "12s"))
         (parts (yeah-check-look--strings format))
         (flat (apply #'concat parts))
         (closing (nth 2 parts))
         (face (get-text-property 0 'face closing)))
    (yeah-check-look--note
     "the left stage lost the pulse"
     (and (string-search "12s" flat) (string-search "running" flat)))
    (yeah-check-look--note
     "the right stage lost the model and the usage"
     (and (string-search "glm-5.3-flash" flat)
          (string-search "1.2K in / 3 out" flat)))
    (yeah-check-look--note
     "a cap lost the NerdFont family"
     (equal "Symbols Nerd Font Mono" (plist-get face :family)))
    (yeah-check-look--note
     "the closing cap does not carry its stage's background"
     (equal (yeah-look--background 'yeah-look-stage-live)
            (plist-get face :background)))
    (yeah-check-look--note
     "the closing cap does not paint itself with the bar"
     (equal (yeah-look--background 'mode-line)
            (plist-get face :foreground)))
    (yeah-check-look--note
     "the line does not fill the width it was given"
     (= 59 (yeah-check-look--width format)))))

;; The narrow phone: the model yields first, the state never.
(cl-letf (((symbol-function 'display-graphic-p) (lambda () t))
          ((symbol-function 'window-width) (lambda () 26)))
  (let* ((format (yeah-look--compose (yeah-check-look--view) "⠋" "12s"))
         (flat (yeah-check-look--flat format)))
    (yeah-check-look--note
     "the narrow phone kept the model"
     (not (string-search "glm" flat)))
    (yeah-check-look--note
     "the narrow phone lost the state"
     (string-search "running" flat))
    (yeah-check-look--note
     "the narrow phone lost the usage"
     (string-search "1.2K" flat))
    (yeah-check-look--note
     "the narrow phone overflows its width"
     (<= (yeah-check-look--width format) 26))))

;; The plain fallback: no private-use glyph rides the line.
(cl-letf (((symbol-function 'display-graphic-p) (lambda () t))
          ((symbol-function 'window-width) (lambda () 60)))
  (let* ((yeah-look-curved nil)
         (flat (yeah-check-look--flat
                (yeah-look--compose (yeah-check-look--view) "⠋" "12s"))))
    (yeah-check-look--note
     "the plain fallback carried a private-use glyph"
     (not (string-match-p "[\xe0a0-\xf8ff]" flat)))))

;; The terminal: no curve is asked of a display that cannot draw one.
(cl-letf (((symbol-function 'display-graphic-p) (lambda () nil))
          ((symbol-function 'window-width) (lambda () 60)))
  (let ((flat (yeah-check-look--flat
               (yeah-look--compose (yeah-check-look--view) "⠋" "12s"))))
    (yeah-check-look--note
     "the terminal line carried a private-use glyph"
     (not (string-match-p "[\xe0a0-\xf8ff]" flat)))))

;; nil returns the kernel's pulse whole.
(let ((yeah-look-dressed nil))
  (yeah-check-look--note
   "nil did not return the kernel's pulse"
   (eq 'orig (yeah-look--journal (lambda (&rest _) 'orig)
                                  (yeah-check-look--view)))))

;; A waiting approval keeps the road the kernel wired: the tap
;; raises the view, the dress only paints it.
(cl-letf (((symbol-function 'display-graphic-p) (lambda () t))
          ((symbol-function 'window-width) (lambda () 60)))
  (let* ((view (list :status (list :state 'awaiting-approval
                                   :pending-approval-count 2)
                     :session (list :model "m")))
         (stage (nth 1 (yeah-check-look--strings
                        (yeah-look--compose view)))))
    (yeah-check-look--note
     "the waiting approval lost its question count"
     (string-search "awaiting-approval·2" stage))
    (yeah-check-look--note
     "the waiting approval lost the road to the view"
     (get-text-property 0 'keymap stage))))

;; The defaults and the Customize types.
(yeah-check-look--note "the dress is not on by default"
                       (eq t (default-value 'yeah-look-dressed)))
(yeah-check-look--note "the curves are not on by default"
                       (eq t (default-value 'yeah-look-curved)))
(yeah-check-look--note "the dress has no Customize type"
                       (get 'yeah-look-dressed 'custom-type))
(yeah-check-look--note "the curves have no Customize type"
                       (get 'yeah-look-curved 'custom-type))

;; The real road: the advice must take the kernel's whole pulse -- the
;; eight arguments `yeah-journal--mode-line' passes since the BELOW
;; wave.  A dress that refuses one of them stands the mode line empty
;; on every redisplay (the phone of 2026-12-27).
(require 'yeah-mode-line)
(advice-add 'yeah-mode-line-journal :around #'yeah-look--journal)
(cl-letf (((symbol-function 'display-graphic-p) (lambda () t))
          ((symbol-function 'window-width) (lambda () 60)))
  (yeah-check-look--note
   "the advice refused the kernel's eight arguments"
   (condition-case err
       (progn (yeah-mode-line-journal
               (yeah-check-look--view) nil nil nil nil nil nil)
              t)
     (error (message "look: %S" err) nil))))
(advice-remove 'yeah-mode-line-journal #'yeah-look--journal)

(dolist (failure yeah-check-look--failures)
  (message "look: %s" failure))
(if yeah-check-look--failures
    (kill-emacs 1)
  (message "look: the dress holds its laws")
  (kill-emacs 0))

;;; check-look.el ends here
