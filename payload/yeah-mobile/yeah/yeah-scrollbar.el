;;; yeah-scrollbar.el --- the journal's scroll thumb -*- lexical-binding: t; -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.
;;
;; Yeah is free software: you can redistribute it and/or modify
;; it under the terms of the Apache License, Version 2.0.

;;; Commentary:
;;
;; The journal carries a scroll thumb: a runner on the right inside
;; edge of the journal window, sized and placed from the view the
;; window keeps.  The spike that measured the road first (the walk
;; of the phone) found no native scroll bar to ride: the Android
;; port does not support them at all -- `vertical-scroll-bars'
;; defaults to nil "as a consequence of scroll bars not being
;; supported at all" (build/emacs/src/androidfns.c) and the
;; terminal hook answers scroll_bar_nowhere.  So the thumb rides a
;; child frame, the same road the scroll hint arrows ride
;; (`yeah-scroll.el' is the law of that road: `no-focus-on-map' and
;; `no-accept-focus' -- the port calls view.requestFocus on a
;; mapped child frame and steals the selection; zero borders,
;; zero fringes, no mode line; and only `make-frame''s refusal may
;; turn the mode off -- a setup error of this file is a bug of this
;; file and must be named as one).
;;
;; The rhythm is the hints' rhythm: while the finger moves and the
;; buffer runs, no frame work at all -- the hot path of a scroll
;; event reads a cached verdict, stores a window and slides one
;; reused timer; the thumb rises and moves at rest, when the settle
;; timer fires after `yeah-scrollbar-settle' of scrolling silence.
;; A thumb that moves beside every scroll event is a frame the port
;; composites per event -- scrolling must stay smooth before the
;; thumb exists, while it waits, and after it rises.
;;
;; The thumb answers the finger.  A drag on the runner scrolls the
;; journal proportionally while the drag moves: the drag is a
;; deliberate, slow control -- the person's finger is ON the runner
;; -- and unlike a fling across the glass it tracks the finger
;; directly.  A tap jumps the view to the tapped proportion and
;; centers the runner on the finger.  The drag road is the one
;; `mouse-drag-track' itself uses on this port: a command bound to
;; `down-mouse-1' at the thumb (touch-screen names such a command a
;; `mouse-drag' tool and dispatches the emulated `down-mouse-1'),
;; `track-mouse' non-nil while it runs so the touch screen yields
;; `mouse-movement', the movement events routed by a transient map,
;; and the lift arriving as `mouse-1' or `drag-mouse-1'.
;;
;; The journal follows its output through a watermark it evaluates
;; at output time -- there is no scroll hook to disarm -- so a thumb
;; that only moved the view would leave follow armed and the next
;; output would yank the view back.  The press clears the follow
;; flag on the window itself and never re-arms it: the journal's
;; own return-to-the-end law rearms follow when the view walks back
;; to the end.
;;
;; The thumb rides the WINDOW, not the frame: the placement reads
;; the text area of the journal window (`window-inside-pixel-edges'
;; -- the arrows' lesson: the frame's bottom stands past the mode
;; line and the tool bar).  The hint arrows may stand together with
;; the thumb: the thumb keeps to the right edge and the arrows keep
;; to the window's center, and when the boxes would meet on a very
;; narrow window the thumb steps left of the arrow, never over it.

;;; Code:

(require 'yeah-scroll)

(defgroup yeah-scrollbar nil
  "The journal's scroll thumb of the Yeah Mobile UI."
  :group 'yeah)

(defface yeah-scrollbar
  '((t :background "#3D3D6B"))
  "The face of the scroll thumb.
The filled brand stage of the touch layer, the arrows' own face
without the glyph: the runner is a strip of color, and the frame
is the picture.")

(defcustom yeah-scrollbar-settle 0.35
  "Seconds of scrolling silence that bring the thumb up to date.
While the scroll commands run the thumb holds still; when no
scroll command has run for this many seconds it rises and moves.
The timer is a plain one, not an input-idle: a fling animates
after the finger has left the glass.  Every scroll event slides
the same armed timer to this distance from now, so a long
gesture never arms a second one.  It matches
`yeah-scroll-hints-settle' so the thumb and the arrows rise
together."
  :type 'number
  :group 'yeah-scrollbar)

;; How many one-character rows the thumb buffer carries: the frame
;; is sized to the thumb, never to the text, and the text only has
;; to stand UNDER the frame, so the input properties (the local
;; map, the pointer) cover every row the frame can ever show.
(defconst yeah-scrollbar--rows 512)

;; Pixels of air between the thumb and the window's right edge.
(defconst yeah-scrollbar--inset 2)

(defvar yeah-scrollbar--parent nil
  "The frame the thumb rides on, or nil.")

(defvar yeah-scrollbar--window nil
  "The journal window the thumb rides, or nil.")

(defvar yeah-scrollbar--frame nil
  "The child frame of the thumb, or nil.")

(defvar yeah-scrollbar--timer nil
  "The settle timer that moves the thumb, or nil.
One timer for the life of a gesture: a scroll event slides it,
a fired timer leaves the slot nil.")

(defvar yeah-scrollbar--shown nil
  "Non-nil while the thumb actually stands on screen.
The dismiss of a non-scroll command runs only when this reads t:
the hot path of a gesture touches no frame while nothing stands.")

(defvar yeah-scrollbar--drag nil
  "The state of a drag on the thumb, or nil.
A plist of :window :frame :grab :edges :track-h :thumb-h
:parent-y :top :moved -- filled by `yeah-scrollbar--press',
mutated by the movement events, cleared by the release.")

;;; The geometry
;;
;; Pure functions of numbers, so the check reads the math without
;; a display.  The proportions are the task's law: the thumb's
;; height is the visible share of the buffer, its place rides the
;; window start -- measured over (span - visible), so the runner
;; reaches the foot of the track exactly when the end of the
;; buffer stands in view, instead of forever approaching it.

(defun yeah-scrollbar--height (track-h span visible floor)
  "The thumb's pixel height on a track TRACK-H pixels tall.
SPAN and VISIBLE are the buffer's and the view's share in
characters; FLOOR keeps a strip the finger can hit when the
buffer is enormous."
  (let ((span (max 1 span))
        (visible (max 1 (min visible span))))
    (max floor
         (min track-h
              (round (* track-h (/ (float visible) span)))))))

(defun yeah-scrollbar--proportion (span start visible)
  "The 0..1 share START walks of the scrollable range.
The scrollable range is SPAN minus VISIBLE: at the end of the
buffer the window start cannot pass the last page, and a
proportion measured over the whole span would never let the
thumb land."
  (let ((rest (- span visible)))
    (if (<= rest 0)
        0
      (min 1 (max 0 (/ (float start) rest))))))

(defun yeah-scrollbar--thumb-top (top track-h thumb-h proportion)
  "The thumb's top on the track, from a 0..1 PROPORTION."
  (+ top (round (* proportion (- track-h thumb-h)))))

(defun yeah-scrollbar--offset (proportion span visible)
  "The character offset a 0..1 PROPORTION names."
  (round (* proportion (max 0 (- span visible)))))

(defun yeah-scrollbar--thumb-target (parent-y grab top track-h thumb-h)
  "The thumb top the finger at PARENT-Y asks for, clamped.
GRAB is the finger's offset inside the thumb at the press; a tap
passes half the thumb's height, so the runner centers on the
finger."
  (min (max (- parent-y grab) top)
       (- (+ top track-h) thumb-h)))

(defun yeah-scrollbar--boxes-overlap-p (a b)
  "Non-nil when the pixel boxes A and B share an area.
A box is a list (LEFT TOP RIGHT BOTTOM)."
  (and (< (car a) (nth 2 b)) (> (nth 2 a) (car b))
       (< (cadr a) (nth 3 b)) (> (nth 3 a) (cadr b))))

(defun yeah-scrollbar--x (left right width boxes top height)
  "The thumb's X on the window's text area EDGES.
The thumb keeps to the right edge; when a hint arrow's BOX would
meet it -- a window too narrow for both -- the thumb steps left
of the arrow instead of standing over it."
  (let ((x (- right width yeah-scrollbar--inset)))
    (dolist (box boxes)
      (when (yeah-scrollbar--boxes-overlap-p
             (list x top (+ x width) (+ top height)) box)
        (setq x (max (+ left yeah-scrollbar--inset)
                     (- (car box) yeah-scrollbar--inset width)))))
    x))

(defun yeah-scrollbar--width (parent)
  "The thumb's pixel width on PARENT."
  (max 8 (* 2 (frame-char-width parent))))

(defun yeah-scrollbar--floor (parent)
  "The thumb's pixel height floor on PARENT: two lines."
  (max 16 (* 2 (frame-char-height parent))))

(defun yeah-scrollbar--event-y (posn)
  "Return the Y of POSN in the thumb's parent frame's pixels.
A mouse event's pixels are relative to the window they name, and
a drag that leaves the thumb names the journal's window instead:
the window's inside edges lift them into that frame's pixels, and
a child frame's own position lifts them into the parent's."
  (let ((object (posn-window posn)))
    (+ (cdr (posn-x-y posn))
       (if (windowp object)
           (cadr (window-inside-pixel-edges object))
         0)
       (if (and (framep object)
                (not (eq object yeah-scrollbar--parent)))
           (cdr (frame-position object))
         0))))

(defun yeah-scrollbar--arrow-boxes ()
  "The pixel boxes of the standing hint arrows, in parent pixels."
  (let (boxes)
    (dolist (frame (list yeah-scroll-hints--up yeah-scroll-hints--down))
      (when (and (frame-live-p frame) (frame-visible-p frame))
        (let ((pos (frame-position frame)))
          (setq boxes
                (cons (list (car pos) (cdr pos)
                            (+ (car pos) (frame-text-width frame))
                            (+ (cdr pos) (frame-text-height frame)))
                      boxes)))))
    boxes))

(defun yeah-scrollbar--view (window)
  "Return (SPAN VISIBLE START-OFFSET) of the view WINDOW keeps.
START-OFFSET is the window start counted from `point-min' of the
window's own buffer -- the geometry never reads the current
buffer for a window it does not hold.  One read per number, no
walk of the buffer: the reveal runs once per gesture and the
drag re-reads it per movement."
  (with-current-buffer (window-buffer window)
    (list (- (point-max) (point-min))
          (max 1 (- (window-end window) (window-start window)))
          (- (window-start window) (point-min)))))

;;; The child frame

(defvar yeah-scrollbar--map
  (let ((map (make-sparse-keymap)))
    ;; The press is a `down-mouse-1' command: touch-screen names it a
    ;; `mouse-drag' tool and dispatches the emulated down event, and
    ;; the press binds `track-mouse' so movement arrives.  The two
    ;; releases are for a lift the transient map no longer holds.
    (define-key map [down-mouse-1] #'yeah-scrollbar--press)
    (define-key map [mouse-1] #'yeah-scrollbar--release-event)
    (define-key map [drag-mouse-1] #'yeah-scrollbar--release-event)
    map)
  "The keymap of the thumb.")

(defun yeah-scrollbar--buffer ()
  "Return the one-cell buffer of the thumb.
The frame is the picture and the buffer only carries the input:
no mode line, no header line, no cursor, the default face
remapped to the thumb's face so the whole frame paints as the
runner, and the pointer and keymap on every row the frame can
ever show.  Asserted on every call, because a buffer that
outlived an older build must not keep what it was born with."
  (let ((name " *yeah-scrollbar*")
        buffer)
    (unless (buffer-live-p (setq buffer (get-buffer name)))
      (setq buffer (get-buffer-create name)))
    (with-current-buffer buffer
      (setq mode-line-format nil
            header-line-format nil
            cursor-type nil
            truncate-lines t
            face-remapping-alist '((default . yeah-scrollbar)))
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert (propertize (make-string yeah-scrollbar--rows ?\n)
                            'pointer 'hand
                            'local-map yeah-scrollbar--map))))
    buffer))

(defun yeah-scrollbar--frame-parameters ()
  "The frame alist of the thumb: a bare child on the arrows' road.
The focus parameters keep the child from stealing the selection
when Android maps it -- the port calls view.requestFocus on a
mapped child frame, and a stolen selection is a flicker (the
hints' walk of 2026-12-29).  The background matches the thumb's
face so the first paint is not a flash of the default color."
  `((parent-frame . ,yeah-scrollbar--parent)
    (minibuffer . nil)
    (undecorated . t)
    (skip-taskbar . t)
    (border-width . 0)
    (child-frame-border-width . 0)
    (internal-border-width . 0)
    (line-spacing . 0)
    (menu-bar-lines . 0)
    (tool-bar-lines . 0)
    (tab-bar-lines . 0)
    (vertical-scroll-bars . nil)
    (left-fringe . 0)
    (right-fringe . 0)
    (no-special-glyphs . t)
    (min-width . 1)
    (min-height . 1)
    (width . 1)
    (height . 1)
    (background-color . ,(face-attribute 'yeah-scrollbar
                                         :background nil t))
    (no-focus-on-map . t)
    (no-accept-focus . t)
    (no-other-frame . t)
    (visibility . nil)))

(defun yeah-scrollbar--ensure ()
  "Return the live thumb frame, creating it when it is gone.
The refusal of the port belongs to `make-frame' alone -- a
setup error after the frame exists is a bug of this file and
must be named as one, the lesson the v0.69 journal paid for."
  (let ((frame (if (frame-live-p yeah-scrollbar--frame)
                   yeah-scrollbar--frame
                 (condition-case err
                     (make-frame (yeah-scrollbar--frame-parameters))
                   (error
                    (message
                     "yeah-scrollbar: child frames are not available: %S -- the thumb stays off"
                     (error-message-string err))
                    (yeah-scrollbar-mode -1)
                    nil)))))
    (setq yeah-scrollbar--frame frame)
    (when (frame-live-p frame)
      (condition-case err
          (set-window-buffer (frame-root-window frame)
                             (yeah-scrollbar--buffer))
        (error
         (message "yeah-scrollbar: the thumb frame refused its buffer: %S -- the thumb stays off"
                  (error-message-string err))
         (yeah-scrollbar-mode -1)
         (setq frame nil))))
    frame))

(defun yeah-scrollbar--place (frame)
  "Size FRAME to the thumb and stand it on the window's right edge.
The window owns the placement: the edges are the text area of the
journal window, free of the header line and the mode line.  The
size is set pixelwise and only when it changed -- a visible child
waits for a configure event on Android, and a place that changed
nothing has no reason to pay for one."
  (let* ((window yeah-scrollbar--window)
         (parent yeah-scrollbar--parent)
         (edges (if (window-live-p window)
                    (window-inside-pixel-edges window)
                  (list 0 0 (frame-pixel-width parent)
                        (frame-pixel-height parent))))
         (view (yeah-scrollbar--view window))
         (span (car view))
         (visible (cadr view))
         (width (yeah-scrollbar--width parent))
         (track-h (max 1 (- (nth 3 edges) (nth 1 edges))))
         (height (yeah-scrollbar--height track-h span visible
                                         (yeah-scrollbar--floor parent)))
         (p (yeah-scrollbar--proportion span (caddr view) visible))
         (top (yeah-scrollbar--thumb-top (nth 1 edges) track-h height p))
         (x (yeah-scrollbar--x (nth 0 edges) (nth 2 edges) width
                               (yeah-scrollbar--arrow-boxes)
                               top height)))
    (when (or (/= (frame-text-width frame) width)
              (/= (frame-text-height frame) height))
      (let ((frame-resize-pixelwise t))
        (set-frame-size frame width height t)))
    (set-frame-position frame x top)))

;;; Show, hide, settle

(defun yeah-scrollbar--hide ()
  "Take the thumb off the screen, if it is there.
Nothing left waiting, nothing left standing: a hide cancels the
settle timer too, and a frame that is not visible is not touched
again -- the hot path of a gesture never pays for a hide."
  (setq yeah-scrollbar--shown nil)
  (yeah-scrollbar--cancel-timer)
  (when (and (frame-live-p yeah-scrollbar--frame)
             (frame-visible-p yeah-scrollbar--frame))
    (make-frame-invisible yeah-scrollbar--frame)))

(defun yeah-scrollbar--destroy ()
  "Take the thumb away for good: the mode is off."
  (yeah-scrollbar--cancel-timer)
  (setq yeah-scrollbar--drag nil
        yeah-scrollbar--shown nil)
  (when (frame-live-p yeah-scrollbar--frame)
    (delete-frame yeah-scrollbar--frame))
  (setq yeah-scrollbar--frame nil
        yeah-scrollbar--parent nil
        yeah-scrollbar--window nil))

(defun yeah-scrollbar--cancel-timer ()
  "Cancel the settle timer and empty its slot."
  (when (timerp yeah-scrollbar--timer)
    (cancel-timer yeah-scrollbar--timer))
  (setq yeah-scrollbar--timer nil))

(defun yeah-scrollbar--arm-timer ()
  "Move the thumb after `yeah-scrollbar-settle' of rest.
One timer per gesture: while one waits, the event slides it and
allocates nothing."
  (if (timerp yeah-scrollbar--timer)
      (timer-set-time yeah-scrollbar--timer
                      (+ (float-time) yeah-scrollbar-settle))
    (setq yeah-scrollbar--timer
          (run-with-timer yeah-scrollbar-settle nil
                          #'yeah-scrollbar--reveal))))

(defun yeah-scrollbar--finger-down-p ()
  "Non-nil while a touch tool stands on the glass.
The reveal reads this so it never moves the thumb mid-drag --
the flicker the hints' walk named.  A build without the touch
layer answers nil and the reveal waits on the timer alone."
  (and (boundp 'touch-screen-current-tool)
       touch-screen-current-tool))

(defun yeah-scrollbar--thumb-window-p (window)
  "Non-nil when WINDOW is the root window of the thumb frame."
  (and (window-live-p window)
       (eq (window-frame window) yeah-scrollbar--frame)))

(defun yeah-scrollbar--still-here-p ()
  "Non-nil when the thumb's journal window is still the one in use.
The thumb hangs at rest while the person reads the journal they
scrolled in; the thumb's own window counts as still here, for a
press on the runner selects it."
  (and (window-live-p yeah-scrollbar--window)
       (let ((selected (selected-window)))
         (or (eq selected yeah-scrollbar--window)
             (yeah-scrollbar--thumb-window-p selected)))
       (yeah-scroll-hints--journal-p yeah-scrollbar--window)))

(defun yeah-scrollbar--post-command ()
  "Arm the move on a scroll from the glass, leave otherwise.
The hot path of a gesture allocates nothing and touches no
frame: a scroll stores its window, slides the timer and returns.
A command that is not a scroll only hides a standing thumb when
the person left the journal window they scrolled in."
  (if (and (memq this-command yeah-scroll-hints--scroll-commands)
           (display-graphic-p)
           (frame-live-p (selected-frame))
           (yeah-scroll-hints--journal-p (selected-window)))
      (progn
        (setq yeah-scrollbar--parent (selected-frame)
              yeah-scrollbar--window (selected-window))
        (yeah-scrollbar--arm-timer))
    (unless yeah-scrollbar--drag
      (unless (yeah-scrollbar--still-here-p)
        (yeah-scrollbar--hide)))))

(defun yeah-scrollbar--reveal ()
  "Raise the thumb on the journal window's right edge, at rest.
The single move of a gesture.  A dead window, a switched buffer
or a view that fits its window leaves the screen quiet; an error
would read as a broken app, so it is named and swallowed."
  (setq yeah-scrollbar--timer nil)
  (if (yeah-scrollbar--finger-down-p)
      (yeah-scrollbar--arm-timer)
    (when (and (display-graphic-p)
               (frame-live-p yeah-scrollbar--parent)
               (window-live-p yeah-scrollbar--window)
               (yeah-scroll-hints--journal-p yeah-scrollbar--window))
      (condition-case err
          (let* ((view (yeah-scrollbar--view yeah-scrollbar--window))
                 (span (car view))
                 (visible (cadr view)))
            (if (<= span visible)
                (yeah-scrollbar--hide)
              (let ((frame (yeah-scrollbar--ensure)))
                (when (frame-live-p frame)
                  (yeah-scrollbar--place frame)
                  (make-frame-visible frame)
                  (setq yeah-scrollbar--shown t)))))
        (error
         (message "yeah-scrollbar: the reveal refused: %S"
                  (error-message-string err))
         (yeah-scrollbar--hide))))))

(defun yeah-scrollbar--frame-deleted (frame)
  "React to FRAME going away: a dead parent takes the thumb with it."
  (when (or (equal frame yeah-scrollbar--parent)
            (equal frame yeah-scrollbar--frame))
    (setq yeah-scrollbar--frame nil
          yeah-scrollbar--shown nil
          yeah-scrollbar--drag nil)
    (when (equal frame yeah-scrollbar--parent)
      (setq yeah-scrollbar--parent nil
            yeah-scrollbar--window nil)
      (yeah-scrollbar--cancel-timer))))

(defun yeah-scrollbar--config-change ()
  "Re-place a standing thumb after the window geometry changed."
  (when (and yeah-scrollbar--shown
             (frame-live-p yeah-scrollbar--frame)
             (window-live-p yeah-scrollbar--window))
    (condition-case err
        (yeah-scrollbar--place yeah-scrollbar--frame)
      (error
       (message "yeah-scrollbar: the place refused: %S"
                (error-message-string err))))))

;;; The finger on the runner

(defun yeah-scrollbar--apply (window target-top track-h thumb-h)
  "Scroll WINDOW so its thumb would stand at TARGET-TOP.
The thumb's place is turned back into a view: the proportion of
the track names the character offset, the window start is set,
and the point parks on the start row the display keeps -- a
point parked on the end drags every later start back, the
journal's own law.  Returns the start the window keeps."
  (with-current-buffer (window-buffer window)
    (let* ((view (yeah-scrollbar--view window))
           (span (car view))
           (visible (cadr view))
           (top (nth 1 (window-inside-pixel-edges window)))
           (p (min 1 (max 0 (/ (float (- target-top top))
                               (max 1 (- track-h thumb-h))))))
           (next (+ (point-min) (yeah-scrollbar--offset p span visible))))
      (unless (= next (window-start window))
        (set-window-start window next t)
        (set-window-point window next))
      next)))

(defun yeah-scrollbar--press (start-event)
  "Grab the runner: START-EVENT is the finger's press on the thumb.
The follow of the journal yields here -- the journal reads its
watermark at output time and there is no scroll hook to disarm,
so the thumb clears the flag on the window itself and never
re-arms it; the journal's own return-to-the-end law rearms it
when the view walks back.  The press then tracks the finger the
way `mouse-drag-track' does: `track-mouse' on, movement routed by
a transient map, the lift arriving as a release."
  (interactive "e")
  (when (and yeah-scrollbar--shown
             (frame-live-p yeah-scrollbar--frame)
             (window-live-p yeah-scrollbar--window))
    (let ((frame yeah-scrollbar--frame)
          (window yeah-scrollbar--window))
      ;; size and place first: the geometry the drag measures must
      ;; be the geometry the screen keeps
      (yeah-scrollbar--place frame)
      (let* ((parent-y (yeah-scrollbar--event-y (event-start start-event)))
             (edges (window-inside-pixel-edges window))
             (track-h (max 1 (- (nth 3 edges) (nth 1 edges))))
             (thumb-h (frame-text-height frame))
             (grab (- parent-y (cdr (frame-position frame)))))
        (set-window-parameter window 'yeah-journal-following nil)
        (setq yeah-scrollbar--drag
              (list :window window
                    :frame frame
                    :grab grab
                    :edges edges
                    :track-h track-h
                    :thumb-h thumb-h
                    :parent-y parent-y
                    :top (cdr (frame-position frame))
                    :moved nil))
        (let ((track-mouse 'drag-tracking))
          (set-transient-map
           (let ((map (make-sparse-keymap)))
             (define-key map [mouse-movement]
                         #'yeah-scrollbar--drag-move)
             (define-key map [mouse-1] #'yeah-scrollbar--release-event)
             (define-key map [drag-mouse-1]
                         #'yeah-scrollbar--release-event)
             (define-key map [switch-frame] #'ignore)
             (define-key map [select-window] #'ignore)
             map)
           t #'yeah-scrollbar--release))))))

(defun yeah-scrollbar--drag-move (event)
  "Drag the runner: EVENT carries the finger's new place."
  (interactive "e")
  (let ((state yeah-scrollbar--drag))
    (when state
      (let* ((window (plist-get state :window))
             (frame (plist-get state :frame))
             (parent-y (yeah-scrollbar--event-y (event-start event)))
             (edges (plist-get state :edges))
             (target (yeah-scrollbar--thumb-target
                      parent-y
                      (plist-get state :grab)
                      (nth 1 edges)
                      (plist-get state :track-h)
                      (plist-get state :thumb-h))))
        (setq yeah-scrollbar--drag
              (plist-put state :moved
                         (/= parent-y (plist-get state :parent-y))))
        (unless (= target (plist-get state :top))
          (setq yeah-scrollbar--drag (plist-put state :top target))
          (when (window-live-p window)
            (yeah-scrollbar--apply window target
                                   (plist-get state :track-h)
                                   (plist-get state :thumb-h)))
          (when (frame-live-p frame)
            (set-frame-position frame
                                (car (frame-position frame))
                                target)))))))

(defun yeah-scrollbar--release-event (event)
  "Settle the thumb: EVENT is the finger's lift."
  (interactive "e")
  (ignore event)
  (yeah-scrollbar--release))

(defun yeah-scrollbar--release ()
  "Settle the thumb after a drag or a tap.
A drag already moved the view; a tap -- a lift where the finger
never moved -- centers the runner on the finger and jumps the
view to the tapped proportion."
  (let ((state yeah-scrollbar--drag))
    (setq yeah-scrollbar--drag nil)
    (when state
      (unless (plist-get state :moved)
        (let ((window (plist-get state :window))
              (frame (plist-get state :frame))
              (edges (plist-get state :edges)))
          (when (window-live-p window)
            (let ((target (yeah-scrollbar--thumb-target
                           (plist-get state :parent-y)
                           (/ (plist-get state :thumb-h) 2)
                           (nth 1 edges)
                           (plist-get state :track-h)
                           (plist-get state :thumb-h))))
              (yeah-scrollbar--apply window target
                                     (plist-get state :track-h)
                                     (plist-get state :thumb-h))
              (when (frame-live-p frame)
                (set-frame-position frame
                                    (car (frame-position frame))
                                    target)))))))))

;;; The mode

(define-minor-mode yeah-scrollbar-mode
  "Carry a scroll thumb on the right edge of the journal window.
The thumb is a child frame on the same road as the scroll hint
arrows: no native scroll bar exists on this port.  While the
finger moves it holds still -- the hot path of a scroll event
allocates nothing and touches no frame; at rest, after
`yeah-scrollbar-settle' of scrolling silence, it rises on the
right inside edge of the journal window, sized to the visible
share of the buffer and placed by the view.  A drag on the runner
scrolls the journal proportionally while the drag moves, a tap
jumps to the tapped proportion, and the press yields the
journal's follow so the next output does not yank the view back.
The thumb rides the buffers of `yeah-scroll-hints-modes', the
journal alone, and may stand together with the hint arrows."
  :global t
  :group 'yeah-scrollbar
  :init-value nil
  (if yeah-scrollbar-mode
      (progn
        (add-hook 'post-command-hook #'yeah-scrollbar--post-command)
        (add-hook 'delete-frame-functions
                  #'yeah-scrollbar--frame-deleted)
        (add-hook 'window-configuration-change-hook
                  #'yeah-scrollbar--config-change))
    (progn
      (remove-hook 'post-command-hook
                   #'yeah-scrollbar--post-command)
      (remove-hook 'delete-frame-functions
                   #'yeah-scrollbar--frame-deleted)
      (remove-hook 'window-configuration-change-hook
                   #'yeah-scrollbar--config-change)
      (yeah-scrollbar--destroy))))

(provide 'yeah-scrollbar)
;;; yeah-scrollbar.el ends here
