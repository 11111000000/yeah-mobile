;;; check-header-mouse-face-runs.el -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The complaint of 2026-12-30: the stylus hover on the doctor's header
;; lit Refresh, Tests and Font together as one strip -- "it is not one
;; button".  Emacs extends a mouse-face highlight over the whole
;; contiguous run of eq values: the three buttons were propertized with
;; the same symbol `highlight' and concatenated without a gap, so one
;; run covered all of them.  Each button now carries a fresh
;; `(:inherit highlight)' specification (eq-distinct, same face), so
;; the run ends at the button's edge and the hover lights one button.
;; This check builds adjacent buttons and asserts the run does not span
;; them; it also checks the close button of `yeah-touch--button'.
;;
;; Exit codes: 0 -- one button is one mouse-face run; 1 -- the runs merge.

;;; Code:

(require 'cl-lib)
(require 'yeah-touch)

(defvar check-mouse-face--failures nil
  "Failures this check found.")

(defun check-mouse-face--note (ok what)
  "Record WHAT unless OK holds."
  (unless ok (push what check-mouse-face--failures)))

(let* ((first (yeah-touch--header-button "Refresh" #'ignore))
       (second (yeah-touch--header-button "Tests" #'ignore))
       (header (concat first second))
       (boundary (length first))
       (first-face (get-text-property 1 'mouse-face header))
       (second-face (get-text-property (1+ boundary) 'mouse-face header)))
  (check-mouse-face--note first-face
                          "the first button carries no mouse-face")
  (check-mouse-face--note second-face
                          "the second button carries no mouse-face")
  (check-mouse-face--note (not (eq first-face second-face))
                          "two adjacent buttons share one eq mouse-face value")
  (check-mouse-face--note (equal first-face '(:inherit highlight))
                          "the mouse-face is not the inherited highlight face")
  (check-mouse-face--note
   (eql (next-single-property-change 1 'mouse-face header) boundary)
   (format "the mouse-face run crosses the button boundary at %d: %S"
           boundary (next-single-property-change 1 'mouse-face header)))
  (check-mouse-face--note
   (eql (previous-single-property-change (1+ boundary) 'mouse-face header) boundary)
   "the previous mouse-face run crosses the button boundary"))

(let* ((close (yeah-touch--button "X" #'ignore))
       (button (yeah-touch--header-button "Refresh" #'ignore))
       (header (concat close button))
       (boundary (length close))
       (close-face (get-text-property 1 'mouse-face header))
       (button-face (get-text-property boundary 'mouse-face header)))
  (check-mouse-face--note (not (eq close-face button-face))
                          "the close button shares the mouse-face run of the next button"))

(dolist (failure check-mouse-face--failures)
  (message "mouse-face: %s" failure))
(kill-emacs (if check-mouse-face--failures 1 0))

;;; check-header-mouse-face-runs.el ends here
