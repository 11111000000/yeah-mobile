;;; check-scroll-hint-frame.el --- the scroll hint frame is the arrow picture -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The verifier of the claim `the-scroll-hint-frame-is-the-arrow':
;; the scroll hint child frame is exactly the pixel box of its arrow
;; and nothing else.  Emacs' window-safe minimum (10 columns by 4
;; lines) is waived through the frame's own `min-width' and
;; `min-height'; the buffer has no mode line, header line or
;; truncation; the frame has no border and is resized pixelwise to
;; the measured text box before it is mapped; and the frame never
;; takes the focus (`no-focus-on-map', `no-accept-focus'), so an
;; Android map does not move the selection to the hint and the next
;; command does not mistake the journal for left.  The walk of
;; 2026-12-29: the 6x1 request became an 82x70 child frame that
;; covered four lines and stole the focus, and the arrows flickered.
;;
;; Exit codes: 0 -- the frame is the arrow; 1 -- a FAIL names what broke.

;;; Code:

(require 'cl-lib)
(require 'yeah-scroll)

(defvar yeah-frame-check--failures nil)

(defun yeah-frame-check--fail (reason)
  (setq yeah-frame-check--failures (cons reason yeah-frame-check--failures))
  (princ (format "FAIL %s\n" reason)))

(defun yeah-frame-check--assert (ok reason)
  (unless ok (yeah-frame-check--fail reason)))

(defun yeah-frame-check--source (library)
  "Return the source of LIBRARY as text."
  (with-temp-buffer
    (insert-file-contents
     (expand-file-name
      (concat library ".el")
      (file-name-directory (locate-library library))))
    (buffer-string)))

;; 1. the frame parameters: the window-safe minimum is waived, the
;; borders are zero and the child never takes focus -- the Android
;; port calls view.requestFocus on a mapped child frame otherwise,
;; the selected frame moves to the hint, and the next command hides
;; the arrows (the flicker of 2026-12-29).
(let ((params (yeah-scroll-hints--frame-parameters)))
  (yeah-frame-check--assert
   (equal (alist-get 'min-width params) 1)
   "the frame does not waive window-safe-min-width: Emacs inflates it to 10 columns")
  (yeah-frame-check--assert
   (equal (alist-get 'min-height params) 1)
   "the frame does not waive window-safe-min-height: Emacs inflates it to 4 lines")
  (yeah-frame-check--assert
   (equal (alist-get 'width params) 1)
   "the frame is requested wider than one cell before the fit")
  (yeah-frame-check--assert
   (equal (alist-get 'height params) 1)
   "the frame is requested taller than one cell before the fit")
  (yeah-frame-check--assert
   (eq (alist-get 'no-focus-on-map params) t)
   "no-focus-on-map is not set: Android's mapWindow requests focus for the hint frame")
  (yeah-frame-check--assert
   (eq (alist-get 'no-accept-focus params) t)
   "no-accept-focus is not set: the hint frame can still take the focus")
  (yeah-frame-check--assert
   (equal (alist-get 'child-frame-border-width params) 0)
   "the child frame keeps a border between the picture and the frame edge")
  (yeah-frame-check--assert
   (equal (alist-get 'internal-border-width params) 0)
   "the frame keeps an internal border around the picture")
  (yeah-frame-check--assert
   (equal (alist-get 'menu-bar-lines params) 0)
   "the hint frame still carries a menu bar")
  (yeah-frame-check--assert
   (eq (alist-get 'vertical-scroll-bars params) nil)
   "the hint frame still carries a scroll bar")
  (yeah-frame-check--assert
   (eq (alist-get 'no-special-glyphs params) t)
   "the frame draws special glyphs: with no fringes the truncation dollar is drawn into the arrow picture -- the owner's crop of 2026-12-30"))

;; 2. the buffer is the picture: no mode line, no header line, no
;; truncation, no cursor -- asserted even when the buffer already
;; existed with a mode line (a buffer that outlived an older build).
(let ((buffer (get-buffer-create " *yeah-scroll-hint-up*")))
  (with-current-buffer buffer
    (setq mode-line-format '("%d") header-line-format '("%d")
          cursor-type 'box truncate-lines nil))
  (yeah-scroll-hints--buffer 'up)
  (with-current-buffer buffer
    (yeah-frame-check--assert
     (null mode-line-format)
     "the hint buffer keeps a mode line")
    (yeah-frame-check--assert
     (null header-line-format)
     "the hint buffer keeps a header line")
    (yeah-frame-check--assert
     (eq truncate-lines t)
     "the hint buffer can truncate the arrow line")
    (yeah-frame-check--assert
     (null cursor-type)
     "the hint buffer draws a cursor")
    (yeah-frame-check--assert
     (string-match-p "↑" (buffer-string))
     "the hint buffer carries no arrow text")
    (yeah-frame-check--assert
     (keymapp (get-text-property (point-min) 'local-map))
     "the arrow text carries no local keymap")))

;; 3. both tap roads answer: a plain char is mouse-1, a link is
;; mouse-2 -- the one picture answers both so a tap always scrolls.
(dolist (cell (list (cons yeah-scroll-hints--up-map
                          #'yeah-scroll-hints--click-up)
                    (cons yeah-scroll-hints--down-map
                          #'yeah-scroll-hints--click-down)))
  (let ((map (car cell))
        (command (cdr cell)))
    (dolist (event '([mouse-1] [mouse-2]))
      (yeah-frame-check--assert
       (eq (lookup-key map event) command)
       (format "%S is not bound to %S" event command)))))

;; 4. the fit: the frame is resized pixelwise to the measured text
;; box before it is mapped, and an exact frame is not resized again.
(let ((called nil)
      (resized nil))
  (cl-letf (((symbol-function 'frame-root-window) (lambda (&rest _) 'root))
            ((symbol-function 'window-buffer) (lambda (&rest _) (current-buffer)))
            ((symbol-function 'window-text-pixel-size)
             (lambda (&rest _) '(55 . 23)))
            ((symbol-function 'frame-text-width) (lambda (&rest _) 48))
            ((symbol-function 'frame-text-height) (lambda (&rest _) 17))
            ((symbol-function 'set-frame-size)
             (lambda (_frame width height pixelwise)
               (setq called (list width height pixelwise)
                     resized t))))
    (let ((before frame-resize-pixelwise))
      (yeah-scroll-hints--fit 'fake-frame)
      (yeah-frame-check--assert
       (equal called '(55 23 t))
       (format "the fit did not resize to the text box: %S" called))
      (yeah-frame-check--assert
       (eq frame-resize-pixelwise before)
       "the fit leaked `frame-resize-pixelwise' into the global state")))
  (setq resized nil)
  (cl-letf (((symbol-function 'frame-root-window) (lambda (&rest _) 'root))
            ((symbol-function 'window-buffer) (lambda (&rest _) (current-buffer)))
            ((symbol-function 'window-text-pixel-size)
             (lambda (&rest _) '(55 . 23)))
            ((symbol-function 'frame-text-width) (lambda (&rest _) 55))
            ((symbol-function 'frame-text-height) (lambda (&rest _) 23))
            ((symbol-function 'set-frame-size)
             (lambda (&rest _) (setq resized t))))
    (yeah-scroll-hints--fit 'fake-frame)
    (yeah-frame-check--assert
     (null resized)
     "the fit resized a frame that already stood at the exact text box")))

;; 5. the order of the reveal: fit, then place, then make visible.  A
;; visible frame waits for a configure event on Android; the fit runs
;; before the map so the child is sized while it is still invisible.
(let ((events nil))
  (cl-letf (((symbol-function 'frame-live-p) (lambda (&rest _) t))
            ((symbol-function 'yeah-scroll-hints--set-buffer) (lambda (&rest _) nil))
            ((symbol-function 'yeah-scroll-hints--fit)
             (lambda (&rest _) (push 'fit events)))
            ((symbol-function 'yeah-scroll-hints--place)
             (lambda (&rest _) (push 'place events)))
            ((symbol-function 'make-frame-visible)
             (lambda (&rest _) (push 'visible events))))
    (let ((yeah-scroll-hints--up 'fake-up))
      (yeah-scroll-hints--ensure 'up))
    (let ((order (nreverse events)))
      (yeah-frame-check--assert
       (equal order '(fit place visible))
       (format "the reveal order is %S, not (fit place visible)" order)))))

;; 6. still-here: a hint child frame selected is still the journal the
;; person scrolled, not a road away; a foreign window is a road away.
(let ((foreign (generate-new-buffer " *frame-check-foreign*")))
  (unwind-protect
      (cl-letf (((symbol-function 'window-live-p) (lambda (&rest _) t))
                ((symbol-function 'window-frame)
                 (lambda (window) (if (eq window 'hint-window) 'hint-frame 'foreign-frame)))
                ((symbol-function 'yeah-scroll-hints--journal-p)
                 (lambda (&rest _) t)))
        (let ((yeah-scroll-hints--window 'journal-window)
              (yeah-scroll-hints--up 'hint-frame)
              (yeah-scroll-hints--down 'other-hint-frame))
          (cl-letf (((symbol-function 'selected-window)
                     (lambda () 'journal-window)))
            (yeah-frame-check--assert
             (yeah-scroll-hints--still-here-p)
             "the journal window itself is not still here"))
          (cl-letf (((symbol-function 'selected-window)
                     (lambda () 'hint-window)))
            (yeah-frame-check--assert
             (yeah-scroll-hints--still-here-p)
             "a focused hint child frame reads as leaving the journal"))
          (cl-letf (((symbol-function 'selected-window)
                     (lambda () 'foreign-window)))
            (yeah-frame-check--assert
             (not (yeah-scroll-hints--still-here-p))
             "a foreign window still reads as the journal"))))
    (kill-buffer foreign)))

;; 6b. a scroll that started on the arrow itself is still a scroll:
;; the arrows hide, the reveal is armed, and the hint child frame
;; does not overwrite the journal window the reveal measures from.
(let ((yeah-scroll-hints--window 'journal-window)
      (yeah-scroll-hints--up 'hint-frame)
      (yeah-scroll-hints--shown t)
      (dismissed nil)
      (armed nil)
      (this-command 'touch-screen-scroll))
  (cl-letf (((symbol-function 'display-graphic-p) (lambda () t))
            ((symbol-function 'frame-live-p) (lambda (&rest _) t))
            ((symbol-function 'window-live-p) (lambda (&rest _) t))
            ((symbol-function 'selected-window) (lambda () 'hint-window))
            ((symbol-function 'window-frame)
             (lambda (window)
               (if (eq window 'hint-window) 'hint-frame 'journal-frame)))
            ((symbol-function 'yeah-scroll-hints--journal-p)
             (lambda (window) (eq window 'journal-window)))
            ((symbol-function 'yeah-scroll-hints--dismiss)
             (lambda (which) (push which dismissed)))
            ((symbol-function 'yeah-scroll-hints--arm-timer)
             (lambda () (setq armed t))))
    (yeah-scroll-hints--post-command))
  (yeah-frame-check--assert
   (null yeah-scroll-hints--shown)
   "a scroll on the hint frame left the arrows shown")
  (yeah-frame-check--assert
   (and (memq 'up dismissed) (memq 'down dismissed))
   "a scroll on the hint frame did not dismiss both arrows")
  (yeah-frame-check--assert
   (eq yeah-scroll-hints--window 'journal-window)
   "the hint child frame overwrote the journal window the reveal measures")
  (yeah-frame-check--assert
   armed
   "a scroll on the hint frame did not arm the reveal"))

;; 7. the source guards the road: no 6-column frame is requested again,
;; and the old inflating size cannot come back unnoticed.
(let ((source (yeah-frame-check--source "yeah-scroll")))
  (yeah-frame-check--assert
   (null (string-search "(width . 6)" source))
   "yeah-scroll still requests a 6-column frame")
  (yeah-frame-check--assert
   (string-search "(min-width . 1)" source)
   "yeah-scroll does not name min-width 1")
  (yeah-frame-check--assert
   (string-search "(no-focus-on-map . t)" source)
   "yeah-scroll does not name no-focus-on-map")
  (yeah-frame-check--assert
   (string-search "(no-special-glyphs . t)" source)
   "yeah-scroll does not suppress the special glyphs -- the truncation dollar returns beside the arrow")
  (yeah-frame-check--assert
   (string-search "(yeah-scroll-hints--fit frame)" source)
   "yeah-scroll does not fit the frame before showing it"))

(if yeah-frame-check--failures
    (progn
      (message "check-scroll-hint-frame: FAIL (%d)"
               (length yeah-frame-check--failures))
      (kill-emacs 1))
  (message "check-scroll-hint-frame: the scroll hint frame is the arrow picture")
  (kill-emacs 0))

;;; check-scroll-hint-frame.el ends here
