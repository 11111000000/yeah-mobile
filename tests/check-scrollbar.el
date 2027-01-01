;;; check-scrollbar.el --- the journal's scroll thumb holds its road -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The journal carries a scroll thumb: a runner on the right inside
;; edge of the journal window, because the Android port has no
;; native scroll bars at all (androidfns.c: "scroll bars not being
;; supported at all", the terminal hook answers scroll_bar_nowhere).
;; The thumb rides a child frame on the same road as the scroll
;; hint arrows, with the arrows' rhythm: while the finger moves the
;; hot path of a scroll event allocates nothing and touches no
;; frame -- the thumb rises and moves at rest, on one reused
;; settle timer.  A drag on the runner scrolls the journal
;; proportionally while the drag moves, a tap jumps to the tapped
;; proportion, and the press yields the journal's follow -- the
;; watermark is evaluated at output time, so the thumb clears the
;; flag on the window itself and never re-arms it.  The placement
;; reads the window's text area (`window-inside-pixel-edges', the
;; arrows' lesson), the geometry is a pure function of numbers so
;; the check reads the math without a display, and the reveal waits
;; for the finger to lift.  A batch session -- no display at all --
;; stays silent: the thumb exists only on the screen.
;;
;;   emacs -Q --batch -L payload/yeah-mobile/yeah \
;;     -l tests/check-scrollbar.el
;;
;; Exit 0 -- every assertion holds; 1 -- a FAIL names what broke.

;;; Code:

(require 'cl-lib)
(require 'yeah-scrollbar)

(defvar yeah-check--failures nil)

(defun yeah-check--fail (reason)
  (setq yeah-check--failures (cons reason yeah-check--failures))
  ;; princ, not message: a FAIL raised under `inhibit-message'
  ;; would otherwise vanish with its reason
  (princ (format "FAIL %s\n" reason)))

(defun yeah-check--assert (ok reason)
  (unless ok (yeah-check--fail reason)))

(defun yeah-check--source (library)
  "Return the source of LIBRARY as text."
  (with-temp-buffer
    (insert-file-contents
     (expand-file-name
      (concat library ".el")
      (file-name-directory (locate-library library))))
    (buffer-string)))

;; 1. the wiring of the phone: `yeah-touch' requires `yeah-scrollbar'
;; before the definition of `yeah-touch-activate', the activation
;; carries a scrollbar step, and no require-time enablement is left
;; behind -- the thumb restarts with the layer instead of being
;; switched on once by a require.
(let* ((source (yeah-check--source "yeah-touch"))
       (require-at (or (string-search "(require 'yeah-scrollbar)" source) -1))
       (activate-at (or (string-search "(defun yeah-touch-activate" source) -1))
       (step-at (or (string-search "\"scrollbar\"" source) -1))
       (require-time-on
        (string-search
         "(when (and (featurep 'android) (display-graphic-p))\n  (yeah-scrollbar-mode 1))"
         source)))
  (yeah-check--assert (>= require-at 0)
                      "yeah-touch does not require yeah-scrollbar")
  (yeah-check--assert (and (>= require-at 0) (< require-at activate-at))
                      "yeah-scrollbar loads after the activation is defined -- its mode would be a free function")
  (yeah-check--assert (> step-at 0)
                      "the scroll thumb is not a step of yeah-touch-activate")
  (yeah-check--assert (null require-time-on)
                      "yeah-touch turns the thumb on at require time too -- the enablement must ride the activation alone"))

;; 2. the projection carries the file: the sync list of mobile-only
;; modules names it, or the next --check removes it from the payload.
(let ((script (with-temp-buffer
                (insert-file-contents "scripts/sync-kernel.sh")
                (buffer-string))))
  (yeah-check--assert (string-search "yeah-scrollbar.el" script)
                      "sync-kernel.sh does not carry yeah-scrollbar.el in its mobile-only list"))

;; 3. the follow law: the journal evaluates its watermark at output
;; time -- there is no scroll hook to disarm -- so the thumb's press
;; clears the follow flag on the window itself, and the thumb never
;; re-arms it: rearming belongs to the journal's own
;; return-to-the-end law, and a thumb that re-armed follow would
;; yank the view back with the next output.
(let ((source (yeah-check--source "yeah-scrollbar")))
  (yeah-check--assert
   (string-search "'yeah-journal-following nil" source)
   "the thumb's press does not clear the journal's follow flag")
  (yeah-check--assert
   (null (string-search "'yeah-journal-following t" source))
   "the thumb re-arms the journal's follow -- the journal alone rearms it")
  ;; the settle rhythm is the hints' rhythm: a plain timer, never an
  ;; input-idle one -- a fling animates while the finger is gone
  (yeah-check--assert
   (string-search "(run-with-timer yeah-scrollbar-settle" source)
   "the thumb does not wait on the settle timer")
  (yeah-check--assert
   (null (string-search "run-with-idle-timer" source))
   "the thumb drives an idle timer -- a fling animates without input events")
  ;; the placement reads the window's inside edges, the text area
  (yeah-check--assert
   (string-search "(window-inside-pixel-edges" source)
   "the thumb placement does not read the window's inside edges")
  ;; the frame keeps the focus to itself: the port calls
  ;; view.requestFocus on a mapped child frame and steals the
  ;; selection -- the arrows' flicker lesson
  (yeah-check--assert
   (and (string-search "(no-focus-on-map . t)" source)
        (string-search "(no-accept-focus . t)" source))
   "the thumb frame does not keep the focus off itself")
  ;; only `make-frame''s refusal may take the mode off
  (yeah-check--assert
   (string-search "child frames are not available" source)
   "the make-frame refusal is not named as the only mode-killer"))

;; 4. the geometry, pure: the thumb's height is the visible share of
;; the buffer with a floor, its place rides the window start over
;; (span - visible) so the runner lands exactly at the foot of the
;; track when the end of the buffer stands in view.
(yeah-check--assert (= (yeah-scrollbar--height 600 10000 1000 16) 60)
                    "the thumb height is not the visible share")
(yeah-check--assert (= (yeah-scrollbar--height 600 1000 50 44) 44)
                    "the thumb height ignores its floor")
(yeah-check--assert (= (yeah-scrollbar--height 600 100 90 16) 540)
                    "a buffer that nearly fits does not fill the track")
(yeah-check--assert (= (yeah-scrollbar--proportion 10000 4500 1000) 0.5)
                    "the middle of the buffer is not the middle of the track")
(yeah-check--assert (= (yeah-scrollbar--proportion 10000 9000 1000) 1.0)
                    "the end of the buffer does not land the runner")
(yeah-check--assert (= (yeah-scrollbar--proportion 10000 12000 1000) 1.0)
                    "a start past the last page leaves the track")
(yeah-check--assert (= (yeah-scrollbar--proportion 500 100 500) 0)
                    "a view that fits its window still names a share")
(yeah-check--assert (= (yeah-scrollbar--thumb-top 20 600 60 0.5) 290)
                    "the runner does not ride the middle of its travel")
(yeah-check--assert (= (yeah-scrollbar--thumb-top 20 600 60 1.0) 560)
                    "a landed runner is not at the foot of the track")
(yeah-check--assert (= (yeah-scrollbar--offset 0.5 10000 1000) 4500)
                    "half the track is not half the scrollable range")
(yeah-check--assert (= (yeah-scrollbar--offset 1.0 10000 1000) 9000)
                    "the foot of the track is not the last page of the buffer")
(yeah-check--assert (= (yeah-scrollbar--thumb-target 10 10 20 600 60) 20)
                    "a tap above the track is not clamped to its head")
(yeah-check--assert (= (yeah-scrollbar--thumb-target 1000 10 20 600 60) 560)
                    "a tap below the track is not clamped to its foot")
(yeah-check--assert (= (yeah-scrollbar--thumb-target 300 50 20 600 60) 250)
                    "a grab does not ride the finger's absolute place")

;; 5. the boxes: the thumb keeps to the right edge and steps left of
;; a standing arrow when the window is too narrow for both -- the
;; runner never stands over the arrow it must not cover.
(yeah-check--assert
 (yeah-scrollbar--boxes-overlap-p '(0 0 20 20) '(10 10 30 30))
 "two boxes that share an area read as apart")
(yeah-check--assert
 (null (yeah-scrollbar--boxes-overlap-p '(0 0 20 20) '(21 0 40 20)))
 "two boxes side by side read as overlapping")
(yeah-check--assert
 (null (yeah-scrollbar--boxes-overlap-p '(0 0 20 20) '(0 21 20 40)))
 "two boxes stacked read as overlapping")
(let ((x (yeah-scrollbar--x 10 400 24 nil 100 60)))
  (yeah-check--assert (= x 374)
                      "the thumb does not keep to the right edge")
  (let ((x2 (yeah-scrollbar--x 10 400 24 '((340 90 400 160)) 100 60)))
    (yeah-check--assert (<= x2 (- 340 2 24))
                        "a standing arrow is not cleared by the runner"))
  (let ((x3 (yeah-scrollbar--x 10 400 24 '((100 90 160 160)) 100 60)))
    (yeah-check--assert (= x3 374)
                        "a far arrow moved the runner off the edge")))

;; 6. the event's Y in the parent's pixels: a window posn lifts by
;; the window's inside edges, a child frame posn lifts by the
;; child's own position, and the parent's own pixels pass as they
;; are -- a drag that leaves the runner must keep measuring in one
;; coordinate system.
(progn
  (yeah-check--assert
   (= (yeah-scrollbar--event-y (list 'fake-parent nil '(0 . 10))) 10)
   "the parent's own pixels were lifted twice")
  (cl-letf (((symbol-function 'framep)
             (lambda (o) (eq o 'fake-child)))
            ((symbol-function 'frame-position)
             (lambda (_) '(5 . 25))))
    (yeah-check--assert
     (= (yeah-scrollbar--event-y (list 'fake-child nil '(0 . 10))) 35)
     "the child frame's position was not lifted into the parent"))
  (cl-letf (((symbol-function 'window-inside-pixel-edges)
             (lambda (&optional _) '(0 40 0 0))))
    (yeah-check--assert
     (= (yeah-scrollbar--event-y
         (list (selected-window) nil '(5 . 30))) 70)
     "a window posn was not lifted by the window's edges")))

;; 7. the live road in a faked display: a scroll arms the settle
;; timer and keeps the window it was asked in; a non-scroll command
;; that stays in the journal leaves it armed; leaving the journal
;; window hides; a buffer outside the named modes arms nothing; a
;; batch session with its real, displayless road arms nothing at
;; all.
(yeah-scrollbar-mode 1)
(yeah-check--assert
 (and (memq #'yeah-scrollbar--post-command (default-value 'post-command-hook))
      (memq #'yeah-scrollbar--frame-deleted (default-value 'delete-frame-functions))
      (memq #'yeah-scrollbar--config-change
            (default-value 'window-configuration-change-hook)))
 "the mode did not install its hooks")
(let ((inhibit-message t)
      (buffer (window-buffer (selected-window))))
  (with-current-buffer buffer
    (setq major-mode 'yeah-journal-mode)
    (erase-buffer)
    (insert (make-string 20000 ?x)))
  (cl-letf (((symbol-function 'display-graphic-p) (lambda () t)))
    (let ((this-command 'touch-screen-scroll))
      (yeah-scrollbar--post-command))
    (yeah-check--assert (timerp yeah-scrollbar--timer)
                        "a scroll armed no settle timer")
    (yeah-check--assert (eq (window-buffer yeah-scrollbar--window) buffer)
                        "a scroll did not keep the window it was asked in")
    ;; the hot path: repeated scroll events slide the SAME timer
    (let ((armed yeah-scrollbar--timer))
      (dotimes (_ 50)
        (let ((this-command 'pixel-scroll-precision-scroll-down-page))
          (yeah-scrollbar--post-command)))
      (yeah-check--assert (eq armed yeah-scrollbar--timer)
                          "scroll events rebuilt the timer instead of sliding it -- one allocation per event is back")
      (yeah-check--assert (memq armed timer-list)
                          "the armed timer left the timer list -- a slide that cancelled it would never move the thumb"))
    ;; a non-scroll command that stays keeps the timer armed
    (let ((this-command 'self-insert-command))
      (yeah-scrollbar--post-command))
    (yeah-check--assert (timerp yeah-scrollbar--timer)
                        "a non-scroll command in the journal window cancelled the settle timer")
    ;; leaving the journal window hides
    (let ((this-command 'self-insert-command)
          (yeah-scrollbar--window nil))
      (yeah-scrollbar--post-command))
    (yeah-check--assert (null yeah-scrollbar--timer)
                        "leaving the journal window left the settle timer armed")
    ;; a buffer outside the named modes arms nothing
    (with-current-buffer buffer
      (setq major-mode 'fundamental-mode))
    (let ((this-command 'touch-screen-scroll))
      (yeah-scrollbar--post-command))
    (yeah-check--assert (null yeah-scrollbar--timer)
                        "a scroll outside the journal modes armed the settle timer")
    (with-current-buffer buffer
      (setq major-mode 'yeah-journal-mode)))
  ;; the real batch road: no display, so nothing arms and nothing
  ;; rises -- the thumb exists only on the screen
  (let ((this-command 'touch-screen-scroll))
    (yeah-scrollbar--post-command))
  (yeah-check--assert (null yeah-scrollbar--timer)
                      "a batch scroll armed the settle timer")
  (yeah-scrollbar--reveal)
  (yeah-check--assert (null yeah-scrollbar--timer)
                      "a batch reveal left its timer waiting")
  (yeah-check--assert (null (and (frame-live-p yeah-scrollbar--frame)
                                 (frame-visible-p yeah-scrollbar--frame)))
                      "a batch session left the thumb visible")
  (yeah-check--assert (null yeah-scrollbar--shown)
                      "a batch session marked the thumb shown"))

;; 8. the reveal: it waits for the finger to lift, it hides on a
;; view that fits its window, and it asks for the frame once at
;; rest -- named, not measured: batch has no display to place a
;; frame on.
(let ((inhibit-message t)
      (buffer (window-buffer (selected-window)))
      (ensured nil))
  (unwind-protect
      (progn
        (with-current-buffer buffer
          (setq major-mode 'yeah-journal-mode)
          (erase-buffer)
          (insert (make-string 20000 ?x)))
        (setq yeah-scrollbar--parent (selected-frame)
              yeah-scrollbar--window (selected-window))
        (cl-letf (((symbol-function 'display-graphic-p) (lambda () t))
                  ((symbol-function 'yeah-scrollbar--finger-down-p)
                   (lambda () t)))
          (let ((this-command 'touch-screen-scroll))
            (yeah-scrollbar--post-command))
          (yeah-scrollbar--reveal)
          (yeah-check--assert (timerp yeah-scrollbar--timer)
                              "the reveal moved the thumb mid-gesture instead of waiting for the finger to lift"))
        ;; the finger lifts: a view that fits hides instead of rising
        (with-current-buffer buffer
          (erase-buffer)
          (insert (make-string 20 ?x)))
        (cl-letf (((symbol-function 'display-graphic-p) (lambda () t))
                  ((symbol-function 'yeah-scrollbar--finger-down-p)
                   (lambda () nil)))
          (yeah-scrollbar--reveal)
          (yeah-check--assert (null yeah-scrollbar--timer)
                              "the reveal of a fitting view left its timer waiting")
          (yeah-check--assert (null yeah-scrollbar--shown)
                              "the reveal rose a thumb over a view that fits"))
        ;; the finger lifts over a real view: the frame is asked for
        (with-current-buffer buffer
          (erase-buffer)
          (insert (make-string 20000 ?x)))
        ;; the view's numbers are NAMED here, not measured: a batch
        ;; session's `window-end' never scrolled, so every view would
        ;; read as fitting its window
        (cl-letf (((symbol-function 'display-graphic-p) (lambda () t))
                  ((symbol-function 'yeah-scrollbar--finger-down-p)
                   (lambda () nil))
                  ((symbol-function 'yeah-scrollbar--view)
                   (lambda (_) (list 20000 1000 1)))
                  ((symbol-function 'yeah-scrollbar--ensure)
                   (lambda () (push 'frame ensured) 'fake-frame)))
          (yeah-scrollbar--reveal)
          (yeah-check--assert (equal ensured '(frame))
                              (format "a resting gesture rose %S" ensured))
          (yeah-check--assert (null yeah-scrollbar--timer)
                              "the reveal left its timer waiting after the lift"))
        (setq yeah-scrollbar--parent nil
              yeah-scrollbar--window nil)
        (with-current-buffer buffer
          (setq major-mode 'fundamental-mode)
          (erase-buffer)))
    (yeah-scrollbar-mode -1)))

;; 9. the tap and the drag move the view: the drag turns the
;; runner's place back into a window start and parks the point on
;; the start row; a tap -- a lift where the finger never moved --
;; centers the runner and jumps; a drag leaves the view it moved.
;; The runner's frame is named nil here: batch has no frame to
;; place, and the guards must take it quietly.
(let ((inhibit-message t)
      (buffer (window-buffer (selected-window))))
  (unwind-protect
      (progn
        (with-current-buffer buffer
          (setq major-mode 'yeah-journal-mode)
          (erase-buffer)
          (insert (make-string 20000 ?x)))
        (cl-letf (((symbol-function 'window-inside-pixel-edges)
                   (lambda (&optional _) '(10 20 400 300)))
                  ;; the view's numbers are named, not measured: a
                  ;; batch `window-end' never scrolled, so the whole
                  ;; buffer would read as visible
                  ((symbol-function 'yeah-scrollbar--view)
                   (lambda (_) (list 20000 1000 1))))
          ;; the tap: the finger at parent Y 100 centers the runner
          (setq yeah-scrollbar--drag
                (list :window (selected-window)
                      :frame nil
                      :grab 10
                      :edges '(10 20 400 300)
                      :track-h 280
                      :thumb-h 60
                      :parent-y 100
                      :top 20
                      :moved nil))
          (yeah-scrollbar--release)
          (yeah-check--assert (null yeah-scrollbar--drag)
                              "a tap left the drag state behind")
          (yeah-check--assert (> (window-start (selected-window)) 1)
                              "a tap moved no view")
          (yeah-check--assert (= (window-point (selected-window))
                                 (window-start (selected-window)))
                              "a tap did not park the point on the start row")
          ;; the drag: the finger walks to Y 130
          (set-window-start (selected-window) 1)
          (setq yeah-scrollbar--drag
                (list :window (selected-window)
                      :frame nil
                      :grab 10
                      :edges '(10 20 400 300)
                      :track-h 280
                      :thumb-h 60
                      :parent-y 100
                      :top 20
                      :moved nil))
          (yeah-scrollbar--drag-move
           (list 'mouse-movement (list 'fake-window nil '(5 . 130))))
          (yeah-check--assert (= (plist-get yeah-scrollbar--drag :top) 120)
                              "the drag did not carry the runner to the finger")
          (yeah-check--assert (plist-get yeah-scrollbar--drag :moved)
                              "the drag did not read as moved")
          (yeah-check--assert (> (window-start (selected-window)) 1)
                              "the drag moved no view")
          ;; the release of a real drag keeps the view it moved
          (let ((start (window-start (selected-window))))
            (yeah-scrollbar--release)
            (yeah-check--assert (= (window-start (selected-window)) start)
                                "the release of a drag jumped the view again"))
          ;; and the drag state is cleared
          (yeah-check--assert (null yeah-scrollbar--drag)
                              "a release left the drag state behind")
          ;; the follow law, live: the press clears the flag.  The
          ;; runner's frame is named, not measured: batch has no
          ;; child frame, and every frame read of the press is
          ;; answered by a fake
          (set-window-parameter (selected-window)
                                'yeah-journal-following t)
          (let ((yeah-scrollbar--shown t)
                (yeah-scrollbar--frame 'fake-thumb-frame)
                (yeah-scrollbar--parent (selected-frame))
                (yeah-scrollbar--window (selected-window)))
            (cl-letf (((symbol-function 'frame-live-p)
                       (lambda (f) (eq f 'fake-thumb-frame)))
                      ((symbol-function 'frame-position)
                       (lambda (_) '(350 . 20)))
                      ((symbol-function 'frame-text-width) (lambda (_) 24))
                      ((symbol-function 'frame-text-height) (lambda (_) 60))
                      ((symbol-function 'set-frame-size) #'ignore)
                      ((symbol-function 'set-frame-position) #'ignore)
                      ((symbol-function 'set-transient-map) #'ignore))
              (yeah-scrollbar--press
               (list 'down-mouse-1 (list 'fake-window nil '(5 . 100)))))
            (yeah-check--assert
             (null (window-parameter (selected-window)
                                     'yeah-journal-following))
             "the press did not yield the journal's follow")
            (yeah-check--assert
             (= (plist-get yeah-scrollbar--drag :grab) 80)
             "the press did not record the finger's place in the runner")
            (setq yeah-scrollbar--drag nil
                  yeah-scrollbar--frame nil
                  yeah-scrollbar--parent nil
                  yeah-scrollbar--window nil
                  yeah-scrollbar--shown nil)))
        (with-current-buffer buffer
          (setq major-mode 'fundamental-mode)
          (erase-buffer)))
    (setq yeah-scrollbar--drag nil)))

;; 10. a frame going away takes the thumb with it: a dead runner
;; clears its state without touching the journal, and a dead parent
;; clears everything and cancels the timer.
(let ((inhibit-message t)
      (buffer (window-buffer (selected-window))))
  (with-current-buffer buffer
    (setq major-mode 'yeah-journal-mode))
  (setq yeah-scrollbar--frame 'fake-thumb
        yeah-scrollbar--shown t
        yeah-scrollbar--parent 'fake-parent
        yeah-scrollbar--window (selected-window))
  (let ((this-command 'touch-screen-scroll))
    (cl-letf (((symbol-function 'display-graphic-p) (lambda () t)))
      (yeah-scrollbar--post-command)))
  (yeah-scrollbar--frame-deleted 'fake-thumb)
  (yeah-check--assert (null yeah-scrollbar--frame)
                      "a deleted runner frame left its slot filled")
  (yeah-check--assert (null yeah-scrollbar--shown)
                      "a deleted runner frame left the thumb marked shown")
  (let ((this-command 'touch-screen-scroll))
    (cl-letf (((symbol-function 'display-graphic-p) (lambda () t)))
      (yeah-scrollbar--post-command)))
  (yeah-check--assert (timerp yeah-scrollbar--timer)
                      "the survive test armed no timer to cancel")
  ;; the second post-command stored its own frame; restore the fake
  ;; parent the delete below is asked about
  (setq yeah-scrollbar--parent 'fake-parent)
  (yeah-scrollbar--frame-deleted 'fake-parent)
  (yeah-check--assert (and (null yeah-scrollbar--parent)
                           (null yeah-scrollbar--window)
                           (null yeah-scrollbar--timer))
                      "a deleted parent left the thumb's state behind")
  (with-current-buffer buffer
    (setq major-mode 'fundamental-mode)))

;; 11. the mode leaves nothing behind.
(yeah-scrollbar-mode 1)
(yeah-scrollbar-mode -1)
(yeah-check--assert
 (and (not (memq #'yeah-scrollbar--post-command (default-value 'post-command-hook)))
      (not (memq #'yeah-scrollbar--frame-deleted (default-value 'delete-frame-functions)))
      (not (memq #'yeah-scrollbar--config-change
                 (default-value 'window-configuration-change-hook))))
 "the mode left its hooks behind")
(yeah-check--assert (null yeah-scrollbar--frame)
                    "the mode left a frame behind")

(if yeah-check--failures
    (progn
      (message "check-scrollbar: FAIL (%d)"
               (length yeah-check--failures))
      (kill-emacs 1))
  (message "check-scrollbar: the thumb rides at rest and answers the finger")
  (kill-emacs 0))

;;; check-scrollbar.el ends here
