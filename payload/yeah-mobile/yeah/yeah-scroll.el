;;; yeah-scroll.el --- touch scroll hints of the Yeah Mobile UI -*- lexical-binding: t; -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.
;;
;; Yeah is free software: you can redistribute it and/or modify
;; it under the terms of the Apache License, Version 2.0.

;;; Commentary:
;;
;; The rhythm of 2026-12-29: while the finger moves and the buffer
;; runs, the screen carries no arrows at all; a moment after the
;; scroll rests, the edges that are still far rise once -- the arrow
;; up at the head of the window, the arrow down at its foot -- and
;; HANG at rest while the person reads the journal they scrolled in.
;; A command that stays in that window -- a tap, a touch event, a
;; keystroke -- leaves them standing; only leaving the window takes
;; them away, and the next scroll hides them again until it rests.
;; The earlier rhythm dismissed them on ANY other command, so the
;; touch events of a gesture blinked them off and the reveal never
;; survived the finger's lift (the flicker the owner reported again
;; on 2026-12-29).  A blinking mark is a mark the eye chases: the
;; hints are here to be tapped, not to be watched, and they must not
;; strain.  The reveal also waits for the finger to lift
;; (`touch-screen-current-tool'): while a touch tool stands on the
;; glass the gesture is not over, and rising mid-drag between the
;; finger's own events is the flicker.
;;
;; The refinement of 2026-12-30: the hints ride the glass alone.
;; A scroll the wheel or the keyboard drives never arms the reveal
;; and takes standing arrows away -- the hints belong to the finger
;; and the stylus, not to a view the keyboard moved.  The direction
;; of the gesture is still measured: the net of the whole gesture --
;; a snapshot of the window start at the first event, read against
;; the view at every event -- and a tap on an arrow re-aims it.
;;
;; The word of 2027-01-01: at rest after a touch scroll, EVERY far
;; edge rises -- the arrow up when the beginning of the buffer is
;; far, the arrow down when its end is far -- so a scroll toward
;; the beginning leaves the arrow down standing ready to return.
;; The earlier rule rose the arrow of the gesture's direction only
;; and left the other side quiet even when its edge stood far: the
;; person who scrolled up stood before a screen whose only road
;; back had never risen.  The direction names the last gesture
;; still; the far edges alone decide what rises.
;; The truncation dollar the owner's crop caught beside the arrow is
;; gone with the frame's own `no-special-glyphs': a frame without
;; fringes draws its truncation glyph into the text, and this frame
;; draws nothing but the arrow.
;;
;; The hot path of a scroll event allocates nothing and touches no
;; frame (the measurement of 2026-12-29, the same day): the gate
;; reads a cached verdict for the window's buffer, one reused timer
;; slides instead of being cancelled and rebuilt, and the dismiss
;; runs only while the arrows actually stand shown.  The frames are
;; the work of the reveal -- once per gesture, after the rest -- and
;; a frame the finger never touches is a frame the port never has to
;; composite.  Scrolling must stay smooth before the hints exist,
;; while they wait, and after they rise.
;;
;; The arrows ride the scrolling WINDOW, not the frame: the bottom
;; of the frame stands past the mode line and the tool bar, and the
;; arrow measured from the frame blinked on the toolbar's face.
;; The placement is the text area of the window
;; (`window-inside-pixel-edges', its edges free of the header line
;; and the mode line); a window that died mid-scroll falls back to
;; the frame.
;;
;; The frame is the arrow picture and nothing else: Emacs inflates a
;; child frame to the window-safe minimum (10 columns by 4 lines,
;; 82x70 px on the walk of 2026-12-29) unless the frame names its
;; own `min-width'/`min-height', and that box covered four lines of
;; the journal, swallowed the taps beside the arrow and blinked the
;; hints (the owner's walk of 2026-12-29).  The hint buffer carries
;; no mode line, header line or truncation, the frame borders are
;; zero, and the frame is resized to the measured pixel box of the
;; arrow text before it is mapped.  `no-focus-on-map' and
;; `no-accept-focus' keep the child from taking the focus on Android:
;; the port calls `view.requestFocus' on a mapped child frame, the
;; selected frame moves to the hint, and the next command reads the
;; journal as left and hides the arrows -- the flicker that repeated
;; on every scroll after the first reveal.
;;
;; The hints belong to the journal first: `yeah-scroll-hints-modes'
;; names the major modes whose windows carry them, and the journal
;; is the only one until the owner says otherwise.
;;
;; The Android port carries child frames (`androidfns' keeps the
;; parent frame and the stacking order), so the arrows are frames,
;; not buffer text: nothing in the buffer changes under the finger.
;; A port that refuses a child frame turns the mode off with a
;; message instead of pretending the hints are there -- and only
;; `make-frame' earns that message: the journal of the v0.69 phone
;; showed a setup error of this very file riding the refusal and
;; switching the mode off (a call to a function `set-frame-buffer',
;; which no Emacs ever defined).
;;
;; The scroll of the phone is not only the finger under glass: a
;; fling runs `pixel-scroll-precision-scroll-up-page' and its down
;; twin (the page road guarded by `yeah-touch'), so the command set
;; names those too.  A page command that read as a non-scroll took
;; the arrows away at the very end of the gesture -- exactly where
;; the person reaches for them (the walk of 2026-12-29).

;;; Code:

(require 'subr-x)
(require 'yeah-i18n)
(require 'pixel-scroll nil t)

(defgroup yeah-scroll nil
  "Touch scroll hints of the Yeah Mobile UI."
  :group 'yeah)

(defface yeah-scroll-hint
  '((t :background "#3D3D6B" :foreground "white"
       :height 1.4 :weight bold))
  "The face of a scroll hint arrow.
The filled brand stage of the touch layer: no outlines -- the
port draws thin lines displaced from their text (the walk of
2026-12-23), and the stage is the shape the finger can hit.")

(defcustom yeah-scroll-hints-settle 0.35
  "Seconds of scrolling silence that bring the hints up.
While the scroll commands run, the arrows stay away; when no
scroll command has run for this many seconds, the far edges rise
once.  The timer is a plain one, not an input-idle: a fling
animates after the finger has left the glass, and the arrows
should wait for the rest of the gesture, not the silence of the
keyboard.  Every scroll event slides the same armed timer to this
distance from now, so a long gesture never arms a second one."
  :type 'number
  :group 'yeah-scroll)

(defcustom yeah-scroll-hints-modes '(yeah-journal-mode)
  "The major modes whose windows carry the scroll hints.
The journal asked for the hints first (the owner's word of
2026-12-29); set this to nil to carry every buffer, and a window
whose major mode derives from one of these modes counts as one."
  :type '(repeat (symbol :tag "Major mode"))
  :group 'yeah-scroll)

(defvar yeah-scroll-hints--scroll-commands
  '(pixel-scroll-precision
    pixel-scroll-precision-scroll-up
    pixel-scroll-precision-scroll-down
    pixel-scroll-precision-scroll-up-page
    pixel-scroll-precision-scroll-down-page
    mwheel-scroll
    touch-screen-scroll
    scroll-up-command
    scroll-down-command
    scroll-up
    scroll-down
    scroll-other-window
    scroll-other-window-down)
  "The commands the hints treat as scrolling.
The finger on the phone drives `touch-screen-scroll', a fling
drives the page scrolls of `pixel-scroll-precision', the wheel
drives `mwheel-scroll'.  Every other command dismisses the hints:
the person who moves through the buffer by a tap sees none of
them.")

(defvar yeah-scroll-hints--touch-commands
  '(touch-screen-scroll
    pixel-scroll-precision-scroll-up-page
    pixel-scroll-precision-scroll-down-page)
  "The scroll commands a finger or a stylus drives.
The drag names `touch-screen-scroll' and the fling drives the
page twins of `pixel-scroll-precision' -- the touch roads of the
port, the only roads that may arm the reveal.  The wheel and the
keyboard read the wider `yeah-scroll-hints--scroll-commands' and
never rise the hints (the owner's word of 2026-12-30).")

(defvar yeah-scroll-hints--parent nil
  "The frame the hints ride on, or nil.")

(defvar yeah-scroll-hints--window nil
  "The window whose buffer the arrows jump in, or nil.")

(defvar yeah-scroll-hints--up nil
  "The child frame of the arrow up, or nil.")

(defvar yeah-scroll-hints--down nil
  "The child frame of the arrow down, or nil.")

(defvar yeah-scroll-hints--timer nil
  "The settle timer that brings the hints up, or nil.
One timer for the life of a gesture: a scroll event slides it, an
armed event never builds a second one, and a fired or cancelled
timer leaves the slot nil.")

(defvar yeah-scroll-hints--shown nil
  "Non-nil while an arrow of this gesture actually stands on screen.
The dismiss of a scroll event runs only when this reads t: while
nothing is shown, the hot path of the gesture touches no frame at
all, and a frame the port was never asked to show is a frame the
port never composites.")

(defvar yeah-scroll-hints--gesture-start nil
  "The window start the current touch gesture began from, or nil.
The pre-command hook of a fresh gesture -- the first scroll event
after the timer went quiet -- takes this snapshot, and the scroll
events measure the gesture's direction against it: a start that
walked backward names the beginning, one that walked forward names
the end.  A mid-gesture event keeps the snapshot, so the direction
is the net of the whole gesture, not of its last pixel.")

(defvar yeah-scroll-hints--direction nil
  "The direction of the last touch gesture, or nil.
`up' names a view that walked toward the beginning of the buffer,
`down' one that walked toward its end, nil a view that did not
move.  The direction names the gesture; it does not gate the
reveal -- every far edge rises at rest (the owner's word of
2027-01-01) -- and a tap on an arrow re-aims it for the next
gesture.")

(defvar yeah-scroll-hints--gate-buffer nil
  "The buffer the cached journal verdict of `yeah-scroll-hints--journal-p' reads.")

(defvar yeah-scroll-hints--gate-mode nil
  "The major mode of `yeah-scroll-hints--gate-buffer' when the verdict was taken.
The cache key is the pair: a buffer that changes its mode under
the hints must not keep the verdict of the old one, and reading
the live symbol costs one hash lookup, not a mode walk.")

(defvar yeah-scroll-hints--gate-journal-p nil
  "The cached verdict: does `yeah-scroll-hints--gate-buffer' carry the hints?")

(defconst yeah-scroll--gc-threshold (* 64 1024 1024)
  "The collector threshold used while one pixel-scroll command runs.
The measured scroll of 2026-12-30 spent more time in two collector
pauses than in redisplay.  A local bind gives one gesture a private
allocation budget and restores the ordinary collector when the
command returns, so scrolling does not move a permanent memory
policy.")

(defun yeah-scroll--without-gc (original &rest arguments)
  "Call ORIGINAL scroll ARGUMENTS safely with a local GC budget.
The bind is scoped to the command, never a global `setq'.  A fling
that reaches an edge can make the built-in pixel scroll signal for
every remaining animation frame; on this port each signal rings the
bell, and the bell is the vibrator the owner felt as an endless
buzz.  Only the two boundary signals are quiet here: they mean the
finger asked for more road than the journal has, not a broken
command.  Every other error keeps its signal."
  (condition-case boundary
      (let ((gc-cons-threshold
             (max gc-cons-threshold yeah-scroll--gc-threshold))
            (gc-cons-percentage 0.8))
        (apply original arguments))
    ((beginning-of-buffer end-of-buffer) nil)))

(defconst yeah-scroll--pixel-commands
  '(pixel-scroll-precision
    pixel-scroll-precision-scroll-up
    pixel-scroll-precision-scroll-down
    pixel-scroll-precision-scroll-up-page
    pixel-scroll-precision-scroll-down-page)
  "Pixel-scroll commands that get the local collector budget.")

;;; The arrows

(defun yeah-scroll-hints--click (edge)
  "Open EDGE (`min' or `max') of the buffer that was scrolling."
  (when (window-live-p yeah-scroll-hints--window)
    (with-selected-window yeah-scroll-hints--window
      (yeah-scroll-hints--goto-edge edge)
      ;; The jump is the new still point of the gesture state: the
      ;; next touch gesture measures its direction from here, not
      ;; from where the finger last left the glass.
      (setq yeah-scroll-hints--gesture-start (window-start))
      (setq yeah-scroll-hints--direction
            (if (eq edge 'min) 'down 'up))))
  (when (frame-live-p yeah-scroll-hints--parent)
    (ignore-errors (select-frame-set-input-focus
                    yeah-scroll-hints--parent)))
  (yeah-scroll-hints--hide)
  ;; The jump changed which edge stands far: let the reveal rise again
  ;; so the arrow back the other way stands ready at rest.
  (yeah-scroll-hints--arm-timer))

(defun yeah-scroll-hints--click-up ()
  "Open the very beginning of the buffer."
  (interactive)
  (yeah-scroll-hints--click 'min))

(defun yeah-scroll-hints--click-down ()
  "Open the very end of the buffer."
  (interactive)
  (yeah-scroll-hints--click 'max))

(defun yeah-scroll-hints--goto-edge (edge)
  "Move point of the current buffer to EDGE (`min' or `max')."
  (cond ((eq edge 'min)
         (goto-char (point-min))
         (when (display-graphic-p) (recenter 0)))
        ((eq edge 'max)
         (goto-char (point-max))
         (when (display-graphic-p) (recenter -1)))
        (t (user-error "yeah-scroll: unknown edge %S" edge))))

(defvar yeah-scroll-hints--up-map
  (let ((map (make-sparse-keymap)))
    (define-key map [mouse-1] #'yeah-scroll-hints--click-up)
    ;; A link under the pointer is translated to mouse-2; the arrow
    ;; is one picture, so both tap roads answer the same jump.
    (define-key map [mouse-2] #'yeah-scroll-hints--click-up)
    map)
  "The keymap of the arrow up.")

(defvar yeah-scroll-hints--down-map
  (let ((map (make-sparse-keymap)))
    (define-key map [mouse-1] #'yeah-scroll-hints--click-down)
    (define-key map [mouse-2] #'yeah-scroll-hints--click-down)
    map)
  "The keymap of the arrow down.")

;;; The state the scroll drives

(defun yeah-scroll-hints--touch-scroll-p ()
  "Non-nil when THIS-COMMAND's scroll came from the glass.
A drag names `touch-screen-scroll', a fling drives the page twins
-- the touch commands -- and any scroll that runs while a touch
tool stands on the glass is a touch scroll whatever command the
port picked for it.  The wheel and the keyboard answer nil: their
scrolls must never rise the hints (the owner's word of
2026-12-30)."
  (or (memq this-command yeah-scroll-hints--touch-commands)
      (and (boundp 'touch-screen-current-tool)
           touch-screen-current-tool)))

(defun yeah-scroll-hints--pre-command ()
  "Take the still point a fresh touch gesture measures from.
The first scroll event after the timer went quiet snapshots the
window start; the events of the gesture then read their direction
against it.  A mid-gesture event keeps the snapshot -- the timer
stands armed -- so the gesture answers with its net walk.  The
path is two `eq' tests for every command the app runs and one
`window-start' read for a scroll: nothing is allocated."
  (when (and (memq this-command yeah-scroll-hints--scroll-commands)
             (null yeah-scroll-hints--timer)
             (yeah-scroll-hints--journal-p (selected-window)))
    (setq yeah-scroll-hints--gesture-start
          (window-start (selected-window)))))

(defun yeah-scroll-hints--track-direction ()
  "Read the gesture's direction from where the view stands now.
The view walked toward the beginning names `up', toward the end
names `down', and a start equal to the snapshot names a gesture
that moved nothing -- nil, the quiet direction.  The read is one
`window-start' and two comparisons: the hot path of the gesture
allocates nothing."
  (when (and (integerp yeah-scroll-hints--gesture-start)
             (yeah-scroll-hints--journal-p (selected-window)))
    (let ((start (window-start (selected-window))))
      (setq yeah-scroll-hints--direction
            (cond ((< start yeah-scroll-hints--gesture-start) 'up)
                  ((> start yeah-scroll-hints--gesture-start) 'down)
                  (t nil))))))

(defun yeah-scroll-hints--far-p (position window)
  "Non-nil when POSITION is not visible in WINDOW.
The window is named, not assumed: the reveal runs when the settle
timer fires, and the selected window by then is anybody's."
  (and (display-graphic-p)
       (window-live-p window)
       (not (pos-visible-in-window-p position window t))))

(defun yeah-scroll-hints--journal-p (window)
  "Non-nil when WINDOW shows a buffer the hints belong to.
`yeah-scroll-hints-modes' names the modes, and nil there names
every buffer.  The verdict caches on the pair (buffer . major
mode): a scroll event reads t or nil at the price of two `eq'
tests, and a buffer that changes its mode re-reads the walk --
the hot path stays flat and the cache never outlives its truth
(the check of 2026-12-29 caught the single-key version stale).
This is the file's one `if-let*': Emacs 31.1 obsoleted the plain
`if-let', and the claim `the-phone-scroll-does-not-call-if-let'
keeps its site here."
  (if-let* ((buffer (and (window-live-p window) (window-buffer window))))
      (if (null yeah-scroll-hints-modes)
          t
        (let ((mode (buffer-local-value 'major-mode buffer)))
          (if (and (eq yeah-scroll-hints--gate-buffer buffer)
                   (eq yeah-scroll-hints--gate-mode mode))
              yeah-scroll-hints--gate-journal-p
            (setq yeah-scroll-hints--gate-buffer buffer
                  yeah-scroll-hints--gate-mode mode
                  yeah-scroll-hints--gate-journal-p
                  (or (memq mode yeah-scroll-hints-modes)
                      (with-current-buffer buffer
                        (apply #'derived-mode-p yeah-scroll-hints-modes)))))))
    nil))

;;; The child frames

(defun yeah-scroll-hints--buffer (which)
  "Return the live one-line buffer of the arrow WHICH (`up' or `down')."
  (let* ((name (concat " *yeah-scroll-hint-" (symbol-name which) "*"))
         (buffer (get-buffer name)))
    (unless (buffer-live-p buffer)
      (setq buffer (get-buffer-create name)))
    (let ((inhibit-read-only t))
      (with-current-buffer buffer
        ;; The buffer is the picture: no mode line, no header line, no
        ;; cursor and no truncation.  Asserted on every call, because a
        ;; buffer that outlived an older build must not keep the mode
        ;; line it was born with (the owner's walk of 2026-12-29).
        (setq mode-line-format nil
              header-line-format nil
              cursor-type nil
              truncate-lines t)
        (erase-buffer)
        (insert (propertize
                 (if (eq which 'up) "  ↑  " "  ↓  ")
                 'face 'yeah-scroll-hint
                 'pointer 'hand
                 'help-echo (if (eq which 'up)
                                (yeah-tr "To the beginning of the buffer")
                              (yeah-tr "To the end of the buffer"))
                 'local-map (if (eq which 'up)
                                yeah-scroll-hints--up-map
                              yeah-scroll-hints--down-map)))))
    buffer))

(defun yeah-scroll-hints--set-buffer (frame which)
  "Show the arrow buffer of WHICH (`up' or `down') in FRAME.
The buffer rides the frame's root window through
`set-window-buffer': there is no `set-frame-buffer' in any Emacs,
and the v0.69 phone read its void-function error as a refusal of
the port and took the hints off on a name."
  (set-window-buffer (frame-root-window frame)
                     (yeah-scroll-hints--buffer which)))

(defun yeah-scroll-hints--frame-parameters ()
  "The frame alist of a hint: a bare child the size of the arrow.
`min-width' and `min-height' are 1 so Emacs does not stretch the
child to the window-safe 10x4 minimum, the borders are zero so no
band stands between the picture and the frame edge, and the focus
parameters keep the child from stealing the selection when Android
maps it.  The size itself comes from `yeah-scroll-hints--fit' once
the arrow text is in the buffer."
  `((parent-frame . ,yeah-scroll-hints--parent)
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
    ;; The frame has no fringes, so a truncation glyph would be
    ;; drawn into the text area -- the dollar the owner's crop of
    ;; 2026-12-30 caught standing beside the arrow.  `no-special-glyphs'
    ;; is the tooltip's own answer: no truncation or continuation
    ;; glyph is drawn in this frame, whatever the font metrics say.
    (no-special-glyphs . t)
    (min-width . 1)
    (min-height . 1)
    (width . 1)
    (height . 1)
    (no-focus-on-map . t)
    (no-accept-focus . t)
    (no-other-frame . t)
    (visibility . nil)))

(defun yeah-scroll-hints--position (edges cw ch inset at-bottom)
  "Return (X . Y) of a hint CW by CH on the text area EDGES.
EDGES are the pixel edges of the scrolling window's text area,
INSET lifts the arrow off the very edge, and AT-BOTTOM sinks it to
the foot of the window instead of its head.  The center never
leaves the window and the foot never crosses it: a pure function,
so the check reads the geometry without a display."
  (let* ((left (nth 0 edges))
         (top (nth 1 edges))
         (right (nth 2 edges))
         (bottom (nth 3 edges))
         (x (max left (+ left (/ (- (- right left) cw) 2))))
         (y (if at-bottom
                (max top (- bottom ch inset))
              (max top (+ top inset)))))
    (cons x y)))

(defun yeah-scroll-hints--place (frame at-bottom)
  "Center FRAME over the scrolling window, AT-BOTTOM puts it at the foot.
The window owns the placement: the bottom of the frame stands past
the mode line and the tool bar, and an arrow measured from the
frame blinked on the toolbar's face (the phone's walk of
2026-12-29).  A window that died mid-scroll falls back to the
frame."
  (let* ((parent yeah-scroll-hints--parent)
         (window yeah-scroll-hints--window)
         (edges (if (window-live-p window)
                    (window-inside-pixel-edges window)
                  (list 0 0 (frame-pixel-width parent)
                        (frame-pixel-height parent))))
         (cw (max 1 (frame-pixel-width frame)))
         (ch (max 1 (frame-pixel-height frame)))
         (inset (frame-char-height parent))
         (pos (yeah-scroll-hints--position edges cw ch inset at-bottom)))
    (set-frame-position frame (car pos) (cdr pos))))

(defun yeah-scroll-hints--fit (frame)
  "Resize FRAME to the exact pixel box of its arrow text.
The frame is the picture and nothing else: the text pixel size
comes from `window-text-pixel-size', measured with no X limit so a
truncated line is not mistaken for a narrow arrow, and the frame is
resized pixelwise before it is mapped.  The bounds are `let'-bound,
not set globally: exact pixels belong to this child frame, not to
the person's frames.  When the frame already stands at the exact
box the resize is skipped -- a visible child waits for a configure
event on Android, and a reveal that changed nothing has no reason
to pay for one."
  (let* ((root (frame-root-window frame))
         (buffer (window-buffer root)))
    (when (buffer-live-p buffer)
      (let* ((size (with-current-buffer buffer
                     (window-text-pixel-size root (point-min) (point-max)
                                             t nil nil nil)))
             (width (max 1 (car size)))
             (height (max 1 (cdr size))))
        (unless (and (= (frame-text-width frame) width)
                     (= (frame-text-height frame) height))
          (let ((frame-resize-pixelwise t))
            (set-frame-size frame width height t)))))))

(defun yeah-scroll-hints--ensure (which)
  "Show the arrow WHICH (`up' or `down'); return the frame or nil."
  (let* ((slot (if (eq which 'up) 'up 'down))
         (existing (if (eq slot 'up)
                       yeah-scroll-hints--up
                     yeah-scroll-hints--down))
         frame)
    ;; The refusal of the port belongs to `make-frame' alone.  A
    ;; setup error after the frame exists is a bug of this file and
    ;; must be named as one: the old call to `set-frame-buffer' was
    ;; a void function no Emacs ever defined, its error rode the
    ;; child-frame message, and the mode took itself off on a name,
    ;; not on a refusal (the phone's journal of v0.69).
    (if (frame-live-p existing)
        (setq frame existing)
      (condition-case err
          (setq frame (make-frame
                       (yeah-scroll-hints--frame-parameters)))
        (error
         (message "yeah-scroll: child frames are not available: %S -- the hints stay off"
                  (error-message-string err))
         (yeah-scroll-hints-mode -1)
         (setq frame nil))))
    (if (eq slot 'up)
        (setq yeah-scroll-hints--up frame)
      (setq yeah-scroll-hints--down frame))
    (when (frame-live-p frame)
      (condition-case err
          (yeah-scroll-hints--set-buffer frame which)
        (error
         (message "yeah-scroll: the hint frame refused its buffer: %S -- the hints stay off"
                  (error-message-string err))
         (yeah-scroll-hints-mode -1)
         (setq frame nil)))
      (when (frame-live-p frame)
        (yeah-scroll-hints--fit frame)
        (yeah-scroll-hints--place frame (eq slot 'down))
        (make-frame-visible frame)))
    frame))

;;; Show, hide, destroy

(defun yeah-scroll-hints--dismiss (which)
  "Take the arrow WHICH off the screen, if it is there."
  (let ((frame (if (eq which 'up)
                   yeah-scroll-hints--up
                 yeah-scroll-hints--down)))
    (when (and (frame-live-p frame) (frame-visible-p frame))
      (make-frame-invisible frame))))

(defun yeah-scroll-hints--cancel-timer ()
  "Cancel the settle timer, if one waits."
  (when (timerp yeah-scroll-hints--timer)
    (cancel-timer yeah-scroll-hints--timer))
  (setq yeah-scroll-hints--timer nil))

(defun yeah-scroll-hints--hide ()
  "Take both arrows off the screen and forget the waiting reveal.
The cancel and the flag reset are cheap whether or not anything
was shown; the dismiss itself asks the frame only when a frame is
actually there."
  (yeah-scroll-hints--cancel-timer)
  (when yeah-scroll-hints--shown
    (setq yeah-scroll-hints--shown nil)
    (yeah-scroll-hints--dismiss 'up)
    (yeah-scroll-hints--dismiss 'down)))

(defun yeah-scroll-hints--destroy ()
  "Delete the hint frames and forget everything about them."
  (yeah-scroll-hints--cancel-timer)
  (dolist (frame (list yeah-scroll-hints--up yeah-scroll-hints--down))
    (when (frame-live-p frame) (delete-frame frame)))
  (setq yeah-scroll-hints--up nil
        yeah-scroll-hints--down nil
        yeah-scroll-hints--parent nil
        yeah-scroll-hints--window nil
        yeah-scroll-hints--shown nil
        yeah-scroll-hints--gesture-start nil
        yeah-scroll-hints--direction nil
        yeah-scroll-hints--gate-buffer nil
        yeah-scroll-hints--gate-mode nil
        yeah-scroll-hints--gate-journal-p nil))

(defun yeah-scroll-hints--frame-deleted (frame)
  "React to FRAME going away: a dead parent takes the hints with it."
  (when (or (equal frame yeah-scroll-hints--parent)
            (equal frame yeah-scroll-hints--up)
            (equal frame yeah-scroll-hints--down))
    (when (or (equal frame yeah-scroll-hints--up)
              (equal frame yeah-scroll-hints--down))
      (setq yeah-scroll-hints--shown nil))
    (setq yeah-scroll-hints--up nil
          yeah-scroll-hints--down nil)
    (when (equal frame yeah-scroll-hints--parent)
      (setq yeah-scroll-hints--parent nil
            yeah-scroll-hints--window nil)
      (yeah-scroll-hints--cancel-timer))))

(defun yeah-scroll-hints--arm-timer ()
  "Bring the hints up after `yeah-scroll-hints-settle' of rest.
One timer per gesture: while one waits, the event slides it and
allocates nothing; a gesture builds exactly one."
  (if (timerp yeah-scroll-hints--timer)
      (timer-set-time yeah-scroll-hints--timer
                      (+ (float-time) yeah-scroll-hints-settle))
    (setq yeah-scroll-hints--timer
          (run-with-timer yeah-scroll-hints-settle nil
                          #'yeah-scroll-hints--reveal))))

(defun yeah-scroll-hints--post-command ()
  "Keep the arrows away while the buffer runs, bring them up at rest.
Only a scroll from the glass may arm the reveal: the wheel and the
keyboard take standing arrows away and leave them away -- a view
the keyboard moved carries no hints (the owner's word of
2026-12-30).  A command that is not a scroll leaves the arrows
hanging while the person stays in the journal window they scrolled
in, and only leaving that window dismisses them (the request of
2026-12-29)."
  (if (and (memq this-command yeah-scroll-hints--scroll-commands)
           (display-graphic-p)
           (frame-live-p (selected-frame))
           ;; A scroll that began on the arrow itself is still a
           ;; scroll: the small picture is the only part of the journal
           ;; it covers, and the arrows must not stand while the
           ;; finger moves over them (the walk of 2026-12-29).
           (or (yeah-scroll-hints--journal-p (selected-window))
               (yeah-scroll-hints--hint-window-p (selected-window)))
           (yeah-scroll-hints--touch-scroll-p))
      ;; Only a scroll from the glass runs the gesture: the line
      ;; below is the claim's control site -- the station swaps it
      ;; for `yeah-scroll-hints--hide' and the check must fail.
      (yeah-scroll-hints--scroll)
    ;; The wheel and the keyboard never carry the hints: their
    ;; scroll hides what stands and cancels what waits, so a reveal
    ;; a touch gesture armed cannot rise over a view the keyboard
    ;; moved.
    (if (memq this-command yeah-scroll-hints--scroll-commands)
        (yeah-scroll-hints--hide)
      ;; A command that is not a scroll leaves the arrows hanging
      ;; while the person stays in the journal window they scrolled
      ;; in; only leaving that window dismisses them.
      (unless (yeah-scroll-hints--still-here-p)
        (yeah-scroll-hints--hide)))))

(defun yeah-scroll-hints--still-here-p ()
  "Non-nil when the hints' journal window is still the selected one.
The arrows hang at rest while the person reads the journal they
scrolled in; a command that leaves that window -- another buffer,
another window -- takes them away, but a command that stays (a tap,
a touch event, a keystroke in the same buffer) leaves them standing.
The hint child frame counts as still here: a port that focused it on
map selects the arrow window, and that is not the person leaving the
journal."
  (and (window-live-p yeah-scroll-hints--window)
       (let ((selected (selected-window)))
         (or (eq selected yeah-scroll-hints--window)
             (yeah-scroll-hints--hint-window-p selected)))
       (yeah-scroll-hints--journal-p yeah-scroll-hints--window)))

(defun yeah-scroll-hints--hint-window-p (window)
  "Non-nil when WINDOW is the root window of a hint child frame."
  (and (window-live-p window)
       (memq (window-frame window)
             (list yeah-scroll-hints--up yeah-scroll-hints--down))))

(defun yeah-scroll-hints--finger-down-p ()
  "Non-nil while a touch tool stands on the glass: the gesture is live.
The reveal reads this so it never rises mid-drag, between the finger's
own events -- the flicker of 2026-12-29.  A build without the touch
layer answers nil and the reveal waits on the settle timer alone."
  (and (boundp 'touch-screen-current-tool)
       touch-screen-current-tool))

(defun yeah-scroll-hints--scroll ()
  "Track the scrolling window and take the arrows away.
The hiding is the whole of it while the finger moves: one show per
gesture, by the reveal, so the marks never blink between events.
The path allocates nothing and asks no frame for anything while
the arrows stand hidden -- which is most of a gesture."
  (when yeah-scroll-hints--shown
    (setq yeah-scroll-hints--shown nil)
    (yeah-scroll-hints--dismiss 'up)
    (yeah-scroll-hints--dismiss 'down))
  ;; A scroll that started on the arrow runs in the hint child frame;
  ;; that window is not the journal, so the stored window stays the
  ;; one the person scrolled before the arrows rose.
  (when (yeah-scroll-hints--journal-p (selected-window))
    (setq yeah-scroll-hints--parent (selected-frame)
          yeah-scroll-hints--window (selected-window)))
  (yeah-scroll-hints--track-direction)
  (yeah-scroll-hints--arm-timer))

(defun yeah-scroll-hints--reveal ()
  "Show every far edge of the scrolling window, once, at rest.
The single show of a gesture.  The reveal cannot raise: a dead
window or a switched buffer leaves the screen quiet, and an error
would read as a broken app (the phone run of 2026-12-27 taught
the same lesson to the mode line).  The shown flag records what
actually stands on the screen, so the next gesture knows whether
there is anything to take away.  The far edges carry the arrows:
the arrow up rises when the beginning stands far, the arrow down
when the end stands far, so after a scroll toward the beginning
the arrow down is already there to return (the owner's word of
2027-01-01).  `yeah-scroll-hints--direction' still names the last
gesture; it gates nothing here."
  (setq yeah-scroll-hints--timer nil)
  ;; The finger still on the glass means the gesture is not over: wait
  ;; for the lift instead of rising mid-drag, which blinked the arrows
  ;; between the finger's own events (the flicker of 2026-12-29).
  (if (yeah-scroll-hints--finger-down-p)
      (yeah-scroll-hints--arm-timer)
    (let ((window yeah-scroll-hints--window)
          (parent yeah-scroll-hints--parent)
          (showed nil))
    (when (and (display-graphic-p)
               (frame-live-p parent)
               (window-live-p window)
               (yeah-scroll-hints--journal-p window))
      (condition-case err
          (with-current-buffer (window-buffer window)
            (when (yeah-scroll-hints--far-p (point-min) window)
              (when (yeah-scroll-hints--ensure 'up)
                (setq showed t)))
            (when (yeah-scroll-hints--far-p (point-max) window)
              (when (yeah-scroll-hints--ensure 'down)
                (setq showed t)))
            (unless showed
              (yeah-scroll-hints--dismiss 'up)
              (yeah-scroll-hints--dismiss 'down))
            (setq yeah-scroll-hints--shown showed))
        (error
         (message "yeah-scroll: the reveal refused: %S"
                  (error-message-string err))
         (setq yeah-scroll-hints--shown nil)
         (yeah-scroll-hints--dismiss 'up)
         (yeah-scroll-hints--dismiss 'down)))))))

;;; The mode

(define-minor-mode yeah-scroll-hints-mode
  "Show the edge arrows when the finger's scroll comes to rest.
While the scroll commands run the screen stays free of arrows; a
moment after the last one, the edges that are still far rise at
the head and the foot of the scrolling window -- the arrow up
opens the very beginning of the buffer, the arrow down the very
end.  The hints ride the buffers of `yeah-scroll-hints-modes', the
journal alone by default.  At rest they hang while the person stays
in the journal window they scrolled in, so a tap can reach them; a
command that leaves that window takes them away, and the next scroll
hides them until it rests.  The reveal waits for the finger to lift,
so the arrows never rise mid-drag.  The hot path of scrolling
allocates nothing and touches no frame: smoothness belongs to the
scroll, not to the hints."
  :global t
  :group 'yeah-scroll
  :init-value nil
  (if yeah-scroll-hints-mode
      (progn
        (add-hook 'pre-command-hook #'yeah-scroll-hints--pre-command)
        (add-hook 'post-command-hook #'yeah-scroll-hints--post-command)
        (add-hook 'delete-frame-functions
                  #'yeah-scroll-hints--frame-deleted)
        (dolist (command yeah-scroll--pixel-commands)
          (when (fboundp command)
            (advice-add command :around #'yeah-scroll--without-gc
                        '((name . yeah-scroll-gc))))))
      (progn
        (remove-hook 'pre-command-hook #'yeah-scroll-hints--pre-command)
        (remove-hook 'post-command-hook
                     #'yeah-scroll-hints--post-command)
        (remove-hook 'delete-frame-functions
                     #'yeah-scroll-hints--frame-deleted)
        (dolist (command yeah-scroll--pixel-commands)
          (advice-remove command #'yeah-scroll--without-gc))
        (yeah-scroll-hints--destroy))))

(provide 'yeah-scroll)
;;; yeah-scroll.el ends here
