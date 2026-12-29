;;; check-header-answers-the-raw-touch.el -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The header button answers a finger and a stylus whose tap the port
;; delivers as the raw touchscreen events of Emacs 30/31: `touchscreen-
;; begin', `touchscreen-update' and `touchscreen-end'.  The old keymap
;; bound `touchscreen-down'/`touchscreen-up', events this Emacs never
;; generates -- so every header button (the doctor's Refresh/Tests/Font,
;; Back, the cross) was dead under the finger while the stylus hover lit
;; it (the complaint of 2026-12-30).  The close keymap now binds
;; `header-line touchscreen-begin' to the press and `header-line
;; touchscreen-end' to the release, directly in the button's own keymap:
;; a real binding wins over the function-key-map translation.  The press
;; runs nothing; the release runs the button command only when the touch
;; id matches, the gesture was not cancelled, the release sits on the
;; same button and it moved no more than the click fuzz.
;;
;; Exit codes: 0 -- the raw touch road holds; 1 -- it is broken.

;;; Code:

(require 'cl-lib)
(require 'yeah-touch)

(defvar check-raw-touch--failures nil
  "Failures this check found.")

(defun check-raw-touch--note (ok what)
  "Record WHAT unless OK holds."
  (unless ok (push what check-raw-touch--failures)))

(defun check-raw-touch--posn (string charpos x y)
  "Return a header-line posn at CHARPOS in STRING, with pixels X and Y."
  (list (selected-window) 'header-line (cons x y) 0 (cons string charpos)
        nil (cons 0 0) nil (cons 1 1) (cons 8 17)))

(let* ((ran 0)
       (command (lambda () (interactive) (setq ran (1+ ran))))
       (button (yeah-touch--header-button "Refresh" command))
       (map (get-text-property 0 'keymap button))
       (posn (check-raw-touch--posn button 2 100 8))
       (moved (check-raw-touch--posn button 2 130 8))
       (other (check-raw-touch--posn button 2 100 8))
       (press (lambda (id p) (list 'touchscreen-begin (cons id p))))
       (release (lambda (id p &optional canceled)
                  (list 'touchscreen-end (cons id p) canceled))))
  ;; The keymap carries BOTH roads: the raw touch road and the mouse road.
  (check-raw-touch--note
   (eq (lookup-key map [header-line touchscreen-begin]) #'yeah-touch--header-press)
   "the close keymap misses the raw touchscreen-begin press")
  (check-raw-touch--note
   (eq (lookup-key map [header-line touchscreen-end]) #'yeah-touch--header-release)
   "the close keymap misses the raw touchscreen-end release")
  (check-raw-touch--note
   (eq (lookup-key map [header-line mouse-1]) command)
   "the close keymap lost its mouse-1 command")
  (check-raw-touch--note
   (commandp (lookup-key map [header-line down-mouse-1]))
   "the close keymap lost its counted mouse press")
  ;; A plain tap runs the command exactly once, on the release.
  (yeah-touch--header-press (funcall press 7 posn))
  (check-raw-touch--note
   (zerop ran)
   "the press ran the button command before the release")
  (yeah-touch--header-release (funcall release 7 posn))
  (check-raw-touch--note
   (= ran 1)
   (format "a tap ran the command %d times, not once" ran))
  ;; A release after a slide of 30px is a drag, not a tap.
  (yeah-touch--header-press (funcall press 8 posn))
  (yeah-touch--header-release (funcall release 8 moved))
  (check-raw-touch--note
   (= ran 1)
   "a drag across the header fired the button")
  ;; A cancelled gesture and a foreign touch id never fire the button.
  (yeah-touch--header-press (funcall press 9 posn))
  (yeah-touch--header-release (funcall release 9 posn t))
  (check-raw-touch--note
   (= ran 1)
   "a cancelled touch fired the button")
  (yeah-touch--header-press (funcall press 10 posn))
  (yeah-touch--header-release (funcall release 11 posn))
  (check-raw-touch--note
   (= ran 1)
   "a release of another touch id fired the button")
  ;; The release lands on another button (a different command): not this one.
  (let ((other-button (yeah-touch--header-button "Tests"
                                                         (lambda () (interactive)))))
    (setq other (check-raw-touch--posn other-button 2 220 8))
    (yeah-touch--header-press (funcall press 12 posn))
    (yeah-touch--header-release (funcall release 12 other))
    (check-raw-touch--note
     (= ran 1)
     "a release on another button fired the pressed button")))

(dolist (failure check-raw-touch--failures)
  (message "raw-touch: %s" failure))
(kill-emacs (if check-raw-touch--failures 1 0))

;;; check-header-answers-the-raw-touch.el ends here
