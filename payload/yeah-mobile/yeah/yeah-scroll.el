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

(defvar yeah-scroll-hints--gate-buffer nil
  "The buffer the cached journal verdict of `yeah-scroll-hints--journal-p' reads.")

(defvar yeah-scroll-hints--gate-mode nil
  "The major mode of `yeah-scroll-hints--gate-buffer' when the verdict was taken.
The cache key is the pair: a buffer that changes its mode under
the hints must not keep the verdict of the old one, and reading
the live symbol costs one hash lookup, not a mode walk.")

(defvar yeah-scroll-hints--gate-journal-p nil
  "The cached verdict: does `yeah-scroll-hints--gate-buffer' carry the hints?")

;;; The arrows

(defun yeah-scroll-hints--click (edge)
  "Open EDGE (`min' or `max') of the buffer that was scrolling."
  (when (window-live-p yeah-scroll-hints--window)
    (with-selected-window yeah-scroll-hints--window
      (yeah-scroll-hints--goto-edge edge)))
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
    map)
  "The keymap of the arrow up.")

(defvar yeah-scroll-hints--down-map
  (let ((map (make-sparse-keymap)))
    (define-key map [mouse-1] #'yeah-scroll-hints--click-down)
    map)
  "The keymap of the arrow down.")

;;; The state the scroll drives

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
      (setq buffer (get-buffer-create name))
      (with-current-buffer buffer
        (setq mode-line-format nil
              header-line-format nil
              cursor-type nil)))
    (let ((inhibit-read-only t))
      (with-current-buffer buffer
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
  "The frame alist of a hint: a bare child of the parent frame."
  `((parent-frame . ,yeah-scroll-hints--parent)
    (minibuffer . nil)
    (undecorated . t)
    (skip-taskbar . t)
    (border-width . 0)
    (line-spacing . 0)
    (menu-bar-lines . 0)
    (tool-bar-lines . 0)
    (vertical-scroll-bars . nil)
    (left-fringe . 0)
    (right-fringe . 0)
    (width . 6)
    (height . 1)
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
  "Keep the arrows away while the buffer runs, bring them up at rest."
  (if (and (memq this-command yeah-scroll-hints--scroll-commands)
           (display-graphic-p)
           (frame-live-p (selected-frame))
           (yeah-scroll-hints--journal-p (selected-window)))
      (yeah-scroll-hints--scroll)
    ;; A command that is not a scroll no longer takes the arrows away
    ;; while the person stays in the journal window they scrolled in:
    ;; at rest the arrows hang so a tap can reach them, instead of
    ;; blinking off on the next touch event (the request of
    ;; 2026-12-29).  Only leaving that window dismisses them.
    (unless (yeah-scroll-hints--still-here-p)
      (yeah-scroll-hints--hide))))

(defun yeah-scroll-hints--still-here-p ()
  "Non-nil when the hints' journal window is still the selected one.
The arrows hang at rest while the person reads the journal they
scrolled in; a command that leaves that window -- another buffer,
another window -- takes them away, but a command that stays (a tap,
a touch event, a keystroke in the same buffer) leaves them standing."
  (and (window-live-p yeah-scroll-hints--window)
       (eq yeah-scroll-hints--window (selected-window))
       (yeah-scroll-hints--journal-p yeah-scroll-hints--window)))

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
  (setq yeah-scroll-hints--parent (selected-frame)
        yeah-scroll-hints--window (selected-window))
  (yeah-scroll-hints--arm-timer))

(defun yeah-scroll-hints--reveal ()
  "Show the arrows of the edges that stand far, once the scroll rests.
The single show of a gesture.  The reveal cannot raise: a dead
window or a switched buffer leaves the screen quiet, and an error
would read as a broken app (the phone run of 2026-12-27 taught
the same lesson to the mode line).  The shown flag records what
actually stands on the screen, so the next gesture knows whether
there is anything to take away."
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
        (add-hook 'post-command-hook #'yeah-scroll-hints--post-command)
        (add-hook 'delete-frame-functions
                  #'yeah-scroll-hints--frame-deleted))
    (remove-hook 'post-command-hook
                 #'yeah-scroll-hints--post-command)
    (remove-hook 'delete-frame-functions
                 #'yeah-scroll-hints--frame-deleted)
    (yeah-scroll-hints--destroy)))

(provide 'yeah-scroll)
;;; yeah-scroll.el ends here
