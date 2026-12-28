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
;; While the person scrolls with a finger, the edges that are still
;; far away carry an arrow: a child frame rides on top of the
;; buffer, the arrow up at the top of the screen, the arrow down at
;; the bottom.  A tap on the arrow opens the very edge of the
;; buffer -- the beginning or the end -- in the window that was
;; scrolling.  The hints appear only while the scroll commands run
;; and go away on any other command or shortly after the scrolling
;; stops: the person who moves through the buffer by other means
;; sees none of them.
;;
;; The Android port carries child frames (`androidfns' keeps the
;; parent frame and the stacking order), so the arrows are frames,
;; not buffer text: nothing in the buffer changes under the
;; finger.  A port that refuses a child frame turns the mode off
;; with a message instead of pretending the hints are there -- and
;; only `make-frame' earns that message: the journal of the v0.69
;; phone showed a setup error of this very file riding the refusal
;; and switching the mode off (a call to a function `set-frame-buffer',
;; which no Emacs ever defined).

;;; Code:

(require 'subr-x)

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

(defcustom yeah-scroll-hints-idle 0.9
  "Seconds of scrolling silence that take the hints away."
  :type 'number
  :group 'yeah-scroll)

(defvar yeah-scroll-hints--scroll-commands
  '(pixel-scroll-precision
    pixel-scroll-precision-scroll-up
    pixel-scroll-precision-scroll-down
    mwheel-scroll
    touch-screen-scroll
    scroll-up-command
    scroll-down-command
    scroll-up
    scroll-down
    scroll-other-window
    scroll-other-window-down)
  "The commands the hints treat as scrolling.
The finger on the phone drives `touch-screen-scroll', the wheel
drives `mwheel-scroll'.  Every other command dismisses the hints:
the person who moves through the buffer by a tap sees no arrows.")

(defvar yeah-scroll-hints--parent nil
  "The frame the hints ride on, or nil.")

(defvar yeah-scroll-hints--window nil
  "The window whose buffer the arrows jump in, or nil.")

(defvar yeah-scroll-hints--up nil
  "The child frame of the arrow up, or nil.")

(defvar yeah-scroll-hints--down nil
  "The child frame of the arrow down, or nil.")

(defvar yeah-scroll-hints--timer nil
  "The idle timer that hides the hints after scrolling stops.")

;;; The arrows

(defun yeah-scroll-hints--click (edge)
  "Open EDGE (`min' or `max') of the buffer that was scrolling."
  (when (window-live-p yeah-scroll-hints--window)
    (with-selected-window yeah-scroll-hints--window
      (yeah-scroll-hints--goto-edge edge)))
  (when (frame-live-p yeah-scroll-hints--parent)
    (ignore-errors (select-frame-set-input-focus
                    yeah-scroll-hints--parent)))
  (yeah-scroll-hints--hide))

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

(defun yeah-scroll-hints--far-p (position)
  "Non-nil when POSITION is not visible in the selected window."
  (and (display-graphic-p)
       (not (pos-visible-in-window-p position nil t))))

(defun yeah-scroll-hints--direction ()
  "Return `up', `down' or `both' for the scroll that just ran."
  (if-let* ((event last-command-event))
      (let ((type (event-basic-type event)))
        (cond ((memq type '(wheel-down mouse-5)) 'down)
              ((memq type '(wheel-up mouse-4)) 'up)
              (t 'both)))
    'both))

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
                                "В начало буфера"
                              "В конец буфера")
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

(defun yeah-scroll-hints--place (frame at-bottom)
  "Center FRAME over the parent, AT-BOTTOM puts it at the bottom."
  (let* ((parent yeah-scroll-hints--parent)
         (pw (frame-pixel-width parent))
         (ph (frame-pixel-height parent))
         (cw (frame-pixel-width frame))
         (ch (frame-pixel-height frame))
         (margin (* 2 (frame-char-height parent)))
         (x (max 0 (/ (- pw cw) 2)))
         (y (if at-bottom
                (max 0 (- ph ch margin))
              margin)))
    (set-frame-position frame x y)))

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
  "Cancel the idle hide timer, if one runs."
  (when (timerp yeah-scroll-hints--timer)
    (cancel-timer yeah-scroll-hints--timer))
  (setq yeah-scroll-hints--timer nil))

(defun yeah-scroll-hints--hide ()
  "Take both arrows off the screen."
  (yeah-scroll-hints--cancel-timer)
  (yeah-scroll-hints--dismiss 'up)
  (yeah-scroll-hints--dismiss 'down))

(defun yeah-scroll-hints--destroy ()
  "Delete the hint frames and forget everything about them."
  (yeah-scroll-hints--cancel-timer)
  (dolist (frame (list yeah-scroll-hints--up yeah-scroll-hints--down))
    (when (frame-live-p frame) (delete-frame frame)))
  (setq yeah-scroll-hints--up nil
        yeah-scroll-hints--down nil
        yeah-scroll-hints--parent nil
        yeah-scroll-hints--window nil))

(defun yeah-scroll-hints--frame-deleted (frame)
  "React to FRAME going away: a dead parent takes the hints with it."
  (when (or (equal frame yeah-scroll-hints--parent)
            (equal frame yeah-scroll-hints--up)
            (equal frame yeah-scroll-hints--down))
    (setq yeah-scroll-hints--up nil
          yeah-scroll-hints--down nil)
    (when (equal frame yeah-scroll-hints--parent)
      (setq yeah-scroll-hints--parent nil
            yeah-scroll-hints--window nil)
      (yeah-scroll-hints--cancel-timer))))

(defun yeah-scroll-hints--arm-timer ()
  "Hide the hints after `yeah-scroll-hints-idle' of silence."
  (yeah-scroll-hints--cancel-timer)
  (setq yeah-scroll-hints--timer
        (run-with-idle-timer yeah-scroll-hints-idle nil
                             #'yeah-scroll-hints--hide)))

(defun yeah-scroll-hints--post-command ()
  "Show the arrows after a scroll, dismiss them after anything else."
  (if (memq this-command yeah-scroll-hints--scroll-commands)
      (yeah-scroll-hints--show)
    (yeah-scroll-hints--hide)))

(defun yeah-scroll-hints--show ()
  "Show the arrows the current scroll state asks for."
  (when (and (display-graphic-p)
             (frame-live-p (selected-frame))
             (window-live-p (selected-window)))
    (setq yeah-scroll-hints--parent (selected-frame)
          yeah-scroll-hints--window (selected-window))
    (let ((direction (yeah-scroll-hints--direction)))
      (if (and (memq direction '(up both))
               (yeah-scroll-hints--far-p (point-min)))
          (yeah-scroll-hints--ensure 'up)
        (yeah-scroll-hints--dismiss 'up))
      (if (and (memq direction '(down both))
               (yeah-scroll-hints--far-p (point-max)))
          (yeah-scroll-hints--ensure 'down)
        (yeah-scroll-hints--dismiss 'down))
      (when (or (and (frame-live-p yeah-scroll-hints--up)
                     (frame-visible-p yeah-scroll-hints--up))
                (and (frame-live-p yeah-scroll-hints--down)
                     (frame-visible-p yeah-scroll-hints--down)))
        (yeah-scroll-hints--arm-timer)))))

;;; The mode

(define-minor-mode yeah-scroll-hints-mode
  "Show the edge arrows while the finger scrolls the buffer.
The arrow up opens the very beginning of the buffer, the arrow
down opens the very end; the hints live only while the scroll
commands run and go away on any other command or shortly after
the scrolling stops."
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
