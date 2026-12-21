;;; check-pinch-text-scale-bounds.el --- the pinch of the phone stops at the wall -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The walk of 2026-12-22: pinch-to-zoom on the phone put the
;; transcript at a gigantic or a microscopic height, and nothing on
;; the screen named a way back.  The road is the built-in
;; `touch-screen-pinch' of the port: it multiplies the text scale
;; with no bound of its own, and the menu items Крупнее and Мельче
;; walk the same road.  The clamp of `yeah-touch' sits on
;; `text-scale-set' -- the one road every zoom of the phone takes --
;; and answers an out-of-bounds amount with the bound itself.

;; The control bites in this file, the way the chord check runs its
;; own: with the advice taken off the subject, the same walk must
;; reach the forbidden height -- a check that cannot fail is a
;; comment.
;;
;; The lower wall goes through the clamp function directly: the
;; batch display of the check has no real metrics, and the port's
;; own internal bounds degenerate in batch -- a negative level
;; lands at 0 there -- while the phone carries the real ones; the
;; unit under test is the clamp.
;;
;;   emacs -Q --batch -L payload/yeah-mobile/yeah \
;;     -l tests/check-pinch-text-scale-bounds.el
;;
;; Exit 0 -- the zoom stops at both walls; 1 -- a FAIL names what
;; broke.

;;; Code:

(require 'cl-lib)
(require 'face-remap)
(require 'yeah-touch)

(yeah-touch--install-zoom-clamp)

(defvar yeah-check--failures nil
  "The failures this check found.")

(defun yeah-check--scale-of (amount)
  "Return the text scale of a fresh buffer after `text-scale-set' AMOUNT."
  (let ((buffer (generate-new-buffer " *yeah-pinch-bounds*")))
    (unwind-protect
        (with-current-buffer buffer
          (text-scale-set amount)
          text-scale-mode-amount)
      (kill-buffer buffer))))

(defun yeah-check--clamp-of (amount)
  "Return the text scale of a fresh buffer whose amount is AMOUNT,
after one pass of `yeah-touch--clamp-text-scale'.
The platform's own bounds stand wide open here: they are derived
from the display metrics, and the batch display of the check
carries none -- its floor degenerates to 0 and would eat every
negative level before the clamp could name its wall.  The phone
carries the real metrics; the unit under test is the clamp."
  (let ((buffer (generate-new-buffer " *yeah-pinch-clamp*")))
    (unwind-protect
        (with-current-buffer buffer
          (setq text-scale-mode t
                text-scale-mode-amount amount)
          (cl-letf (((symbol-function 'text-scale-min-amount)
                     (lambda () -100))
                    ((symbol-function 'text-scale-max-amount)
                     (lambda () 1000)))
            (yeah-touch--clamp-text-scale)
            text-scale-mode-amount))
      (kill-buffer buffer))))

;; 1. Inside the walls the zoom answers what it was asked.
(let ((reached (yeah-check--scale-of 3)))
  (unless (= reached 3)
    (push (format "an honest zoom of 3 landed at %S" reached)
          yeah-check--failures)))
;; 2. The upper wall, through the road a pinch takes.
(let ((reached (yeah-check--scale-of
                (+ yeah-touch-text-scale-max 10))))
  (unless (= reached yeah-touch-text-scale-max)
    (push (format "a gigantic pinch of %S landed at %S, not %S"
                  (+ yeah-touch-text-scale-max 10) reached
                  yeah-touch-text-scale-max)
          yeah-check--failures)))
;; 3. The walls themselves: the clamp answers an out-of-bounds
;;    amount with the bound.
(let ((reached (yeah-check--clamp-of 40)))
  (unless (= reached yeah-touch-text-scale-max)
    (push (format "the clamp let 40 through to %S, not %S"
                  reached yeah-touch-text-scale-max)
          yeah-check--failures)))
(let ((reached (yeah-check--clamp-of -40)))
  (unless (= reached yeah-touch-text-scale-min)
    (push (format "the clamp let -40 through to %S, not %S"
                  reached yeah-touch-text-scale-min)
          yeah-check--failures)))
;; 4. The control bites: without the advice the same walk reaches
;;    the forbidden height, so the walls above are the clamp's work,
;;    not the road's.
(advice-remove 'text-scale-set #'yeah-touch--clamp-text-scale)
(let ((reached (yeah-check--scale-of
                (+ yeah-touch-text-scale-max 10))))
  (unless (= reached (+ yeah-touch-text-scale-max 10))
    (push (format "the control did not bite: the unclamped road stopped at %S"
                  reached)
          yeah-check--failures)))
(dolist (failure yeah-check--failures)
  (message "FAIL: %s" failure))
(if yeah-check--failures
    (kill-emacs 1)
  (kill-emacs 0)))

;;; check-pinch-text-scale-bounds.el ends here
