;;; yeah-sidebar.el --- the sessions of the project beside the transcript -*- lexical-binding: t; -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.
;;
;; Yeah is free software: you can redistribute it and/or modify
;; it under the terms of the Apache License, Version 2.0.

;;; Commentary:
;;
;; The sidebar is the navigation surface of Yeah: a side window that
;; lists the sessions of the project with their state and recency,
;; marks the session the journal is reading, and opens a session on
;; RET.  It refreshes on demand -- `g', the toggle, or the note an
;; open journal leaves -- and never by a poll: no timer is started
;; here and no journal is watched.  The list itself is the full-scan
;; index of `yeah-sessions', paid once per refresh, not per second.
;;
;; The pointer gets one overlay, not one property per line: the
;; complaint of 2026-12-28 read the per-line `mouse-face' as the
;; whole list lit at once under the stylus, and the same complaint
;; asked the current session to carry its ground, not a glyph alone.
;; One idle follower serves both marks -- the pointer's overlay and
;; the marker of the journal in focus.  It watches the pointer and
;; the window selection, never a journal: the no-poll promise of
;; this file is about the sessions, not about the mouse.

;;; Code:

(require 'cl-lib)
(require 'yeah-i18n)
(require 'yeah-faces)
(require 'yeah-mode-line)
(require 'yeah-sessions)
(require 'yeah-touch)
(require 'yeah-layout)

(declare-function yeah-product-open "yeah-product")
(declare-function yeah-product--choose-profile "yeah-product" ())
(declare-function yeah-control-session "yeah-control" (control))
(defvar yeah-product--control)
(defvar yeah-product--root)

(defgroup yeah-sidebar nil
  "The session sidebar of Yeah."
  :group 'yeah)

(defcustom yeah-sidebar-window-width 34
  "The width of the sidebar window, in columns."
  :type 'natnum
  :group 'yeah-sidebar)

(defcustom yeah-sidebar-hover-interval 0.15
  "Seconds of idle before the hover overlay follows the pointer.
The pointer road of the sidebar is an idle peek at the last motion
the port recorded, not a motion event: the display ignores mouse
motion outside a `track-mouse' form, while `mouse-pixel-position'
answers the coordinates of every move (the walk of 2026-12-28).
The tick runs only between input events, and a mouseless or batch
display never arms it and creates nothing."
  :type 'number
  :group 'yeah-sidebar)

(defface yeah-sidebar-current
  '((t :extend t :inherit secondary-selection))
  "Face of the sidebar line of the session the journal is reading.
The complaint of 2026-12-28: the current session was marked by the
» glyph alone, and on the phone one glyph in a column of glyphs is
noise -- the line the person stands on must carry its own ground.
`:extend t' lets the face behind the line paint the whole width of
the side window; `secondary-selection' is the theme's second
highlight, readable on a dark and a light frame alike, and it keeps
the hover highlight a shade apart."
  :group 'yeah-sidebar)

(defface yeah-sidebar-hover
  '((t :extend t :inherit highlight))
  "Face of the sidebar line the pointer rests on.
One overlay wears it, never a `mouse-face' property per line: the
port lit the whole column under a moving stylus (the complaint of
2026-12-28).  `yeah-sidebar--hover-set' moves this single face."
  :group 'yeah-sidebar)

(defvar-local yeah-sidebar--root nil
  "The project root whose sessions this sidebar lists.")

(defvar-local yeah-sidebar--current nil
  "The session id the journal of this sidebar is reading.")

(defvar-local yeah-sidebar--hover nil
  "The single hover overlay of this sidebar, or nil.
`yeah-sidebar--hover-set' follows the pointer with it: there is
never more than one, a re-set moves it, and the tick deletes it
when the pointer leaves the sidebar's window.")

(defvar yeah-sidebar--hover-timer nil
  "The idle timer that follows the pointer, or nil.
Armed by `yeah-sidebar-show' on a graphical display, cancelled when
the sidebar goes away -- one timer for the one sidebar buffer, and
never a watch of a journal.")

(defvar-local yeah-sidebar--open nil
  "Function called with a session id when RET opens a session.
Interactive use leaves it nil and opens through `yeah-product'.")

(defvar yeah-sidebar--line-keymap
  (yeah-touch--press-keymap #'yeah-sidebar-open-at-event)
  "Keymap of a session line: a tap -- finger or stylus -- opens it.
The press is a no-op and a sliding tap answers only when it stayed
on the line.")

(defun yeah-sidebar-open-at-event (event)
  "Open the session line under the mouse EVENT.
The command of a tap: the point of a mouse-3 click does not move
first, so the position rides in the event.  Without an event --
`M-x', or the phone road of 2026-12-28 that reached this command
with no event parameters at all (`must be bound to an event' while
the person had pressed a line) -- the open falls back to the line
at point, so the session the person aimed at still opens."
  (interactive
   (list (let ((input (if (boundp (quote last-nonmenu-event))
                          last-nonmenu-event
                        nil)))
           (and (eventp input) input))))
  (let* ((end (and (eventp event) (event-end event)))
         (position (and (consp end) (posn-point end)))
         (window (and position (posn-window end)))
         (buffer (and (window-live-p window)
                      (window-buffer window))))
    (if (and position buffer)
        (with-current-buffer buffer
          (save-excursion
            (goto-char position)
            (yeah-sidebar-open-session)))
      (yeah-sidebar-open-session))))

(defun yeah-sidebar--line-bounds (position)
  "Return the bounds of the session line at POSITION, or nil.
A session line is a whole clickable stage: the faces of the sidebar
wear it from its first column to its last, never the glyph alone."
  (save-excursion
    (goto-char position)
    (let ((begin (line-beginning-position))
          (end (line-end-position)))
      (when (get-text-property begin 'yeah-sidebar--id)
        (cons begin end)))))

(defun yeah-sidebar--hover-set (bounds)
  "Move the single hover overlay to BOUNDS, a (BEGIN . END) pair.
One overlay for the whole list is the answer to the complaint of
2026-12-28: a `mouse-face' on every line lit the entire column at
once under the pointer, and a property cannot be limited to one --
an overlay can."
  (unless (and yeah-sidebar--hover (overlay-buffer yeah-sidebar--hover))
    (setq yeah-sidebar--hover
          (make-overlay (car bounds) (cdr bounds)))
    (overlay-put yeah-sidebar--hover 'face 'yeah-sidebar-hover)
    ;; Above the ground of the current line: the pointer names what
    ;; the finger is about to pick, even when it rests on the marker.
    (overlay-put yeah-sidebar--hover 'priority 60))
  (move-overlay yeah-sidebar--hover (car bounds) (cdr bounds)))

(defun yeah-sidebar--hover-clear ()
  "Delete the hover overlay, if this buffer carries one."
  (when (and yeah-sidebar--hover (overlay-buffer yeah-sidebar--hover))
    (delete-overlay yeah-sidebar--hover))
  (setq yeah-sidebar--hover nil))

(defun yeah-sidebar--hover-follow ()
  "Follow the pointer with the one overlay, or clear it.
The road that replaces `mouse-face': the display ignores mouse
motion outside a `track-mouse' form and the port consumes it for
its own highlight, while `mouse-pixel-position' answers where the
last motion landed (androidterm.c keeps the coordinates of every
move for exactly this read) -- so the sidebar reads the pointer
where it stands instead of waiting for an event that never comes.
A mouseless display, a batch run and a pointer outside a session
line answer nothing, and the overlay goes away: in batch the peek
creates nothing at all."
  (let* ((where (mouse-pixel-position))
         (frame (car-safe where))
         (x (car-safe (cdr-safe where)))
         (y (cdr-safe (cdr-safe where))))
    (if (not (and frame (integerp x) (integerp y)))
        (yeah-sidebar--hover-clear)
      ;; The window under the pixel, the text area only: a pointer
      ;; on the header line wears no row and claims no line.
      ;; `window-list' takes (FRAME MINIBUF WINDOW): the third slot
      ;; is a window, and a frame there is the phone error of
      ;; 2026-12-29 — «Error running timer: (wrong-type-argument
      ;; windowp #<frame *Yeah: files* ...>)» rang on every idle
      ;; tick while a person read any screen.  The second slot is
      ;; the minibuffer answer: any value that is neither nil nor t
      ;; never includes it, which is exactly what the follower wants.
      (let ((window (cl-loop
                      for candidate in (window-list frame 'no-minibuf)
                      when (eq (window-buffer candidate) (current-buffer))
                      when (let ((edges (window-absolute-pixel-edges candidate)))
                             (and (>= x (nth 0 edges)) (< x (nth 2 edges))
                                  (>= y (nth 1 edges)) (< y (nth 3 edges))))
                        return candidate)))
        ;; A pointer on the header line answers no point, and claims
        ;; no line: the overlay goes away there.
        (if-let* ((position (when window
                              (let ((edges (window-absolute-pixel-edges window)))
                                (posn-point (posn-at-x-y (- x (nth 0 edges))
                                                          (- y (nth 1 edges))
                                                          window)))))
                  (bounds (yeah-sidebar--line-bounds position)))
            (yeah-sidebar--hover-set bounds)
          (yeah-sidebar--hover-clear))))))

(defun yeah-sidebar--hover-arm ()
  "Arm the pointer follower of the sidebar, once per show.
The idle timer runs only between input events and only while the
pointer rests; the same call re-arms it on a fresh show, so one
sidebar buffer carries one follower.  A batch or mouseless display
never arms it and creates nothing."
  (when (and (display-graphic-p) (not noninteractive))
    (when yeah-sidebar--hover-timer
      (cancel-timer yeah-sidebar--hover-timer))
    (setq yeah-sidebar--hover-timer
          (run-with-idle-timer
          yeah-sidebar-hover-interval t
          (lambda ()
            ;; One tick, two roads: the focus road moves the marker
            ;; of the current session with the window the person
            ;; selected (the complaint of 2026-12-28 kept the »
            ;; behind), and the pointer road follows the stylus with
            ;; the single hover overlay.  The follower watches the
            ;; pointer and the selection, never a journal -- the
            ;; no-poll promise of this file stands.
            ;;
            ;; A repeating timer that signals rings the bell on every
            ;; fire, and on the phone the bell is the vibrator: the
            ;; `window-list' frame-as-window error of 2026-12-29 turned
            ;; one bad tick into an endless buzz that outlived swiping
            ;; the app away and stopped only at a force kill.  The tick
            ;; is now guarded: any error disarms the follower instead
            ;; of ringing, so a pointer peek that broke goes quiet
            ;; rather than buzzing.
            (condition-case err
                (if-let* ((buffer (get-buffer "*Yeah Sidebar*"))
                          (window (get-buffer-window buffer)))
                    (with-current-buffer buffer
                      (yeah-sidebar--note-journal-current)
                      (yeah-sidebar--hover-follow))
                  (when yeah-sidebar--hover-timer
                    (cancel-timer yeah-sidebar--hover-timer)
                    (setq yeah-sidebar--hover-timer nil)))
              (error
               (when yeah-sidebar--hover-timer
                 (cancel-timer yeah-sidebar--hover-timer))
               (setq yeah-sidebar--hover-timer nil)
               (message "yeah-sidebar: the pointer follower stopped: %S"
                        (error-message-string err)))))))))

(defun yeah-sidebar--note-journal-current ()
  "Move the marker to the journal the person last selected.
The complaint of 2026-12-28 had a second half: after the person
switched to another journal on the screen, the sidebar still wore
the mark of the session the first tap had opened.  The note of an
open fixes the tap; this fixes the focus.  It reads the session of
the selected window when that window shows a Yeah journal, and does
nothing otherwise -- the navigation follows the person, never the
other way."
  (when-let* ((window (frame-selected-window))
              (buffer (and (window-live-p window)
                           (window-buffer window))))
    (when (and (buffer-live-p buffer)
               (not (eq buffer (current-buffer))))
      (with-current-buffer buffer
        (when (derived-mode-p 'yeah-journal-mode)
          (let ((session (when (and (boundp 'yeah-product--control)
                                    yeah-product--control)
                           (yeah-control-session yeah-product--control))))
            (when session
              ;; The guard lives here, not in the note: the focus
              ;; follower asks on every beat, and a sidebar that
              ;; already wears this id must not be rebuilt under the
              ;; pointer.
              (unless (equal (format "%s" (plist-get session :id))
                             (format "%s"
                                     (buffer-local-value
                                      'yeah-sidebar--current
                                      (get-buffer "*Yeah Sidebar*"))))
                (yeah-sidebar-note-current
                 (or (when (boundp 'yeah-product--root)
                       yeah-product--root)
                     (plist-get session :project-root)
                     (plist-get session :project))
                 (plist-get session :id))))))))))

(defun yeah-sidebar--open-session-1 (id)
  "Open session ID through this sidebar's opener or the product."
  (if (functionp yeah-sidebar--open)
      (funcall yeah-sidebar--open id)
    (require 'yeah-product nil t)
    (if (fboundp 'yeah-product-open)
        ;; The pick of a session is a request for its journal: the
        ;; transcript is the thing the person chose to see, and a
        ;; resumed session does not bury the journal under an input
        ;; pane -- the phone's own walk of 2026-12-23, held by
        ;; check-user-paths (the kernel's i198 is the desktop's road).
        (yeah-product-open yeah-sidebar--root
                           nil nil nil nil nil nil id nil)
      (user-error "No session opener is available"))))

(defun yeah-sidebar--short-title (title)
  "Return the first line of TITLE, at most 40 columns."
  (let* ((text (format "%s" (or title "")))
         (first (or (car (split-string text "\n" t "[ \t]*\r?\n[ \t]*")) text)))
    (truncate-string-to-width (string-trim first) 40 nil nil "…")))

(defun yeah-sidebar--state-face (state)
  "Return the semantic face of a sidebar STATE."
  (cond
   ((memq state '(running awaiting-approval)) 'yeah-faces-running)
   ((eq state 'completed) 'yeah-faces-success)
   ((memq state '(error unfinished cancelled)) 'yeah-faces-warning)
   (t 'yeah-faces-metadata)))

(defun yeah-sidebar--state-icon (state face)
  "Return the decoration icon of a sidebar STATE in FACE, or nil.
The kind of a state comes from the tables the project already owns:
the pulse map of `yeah-mode-line--state-icons' names the run states
this list prints -- `awaiting-approval' among them -- and the
registry map of `yeah-faces--status-kinds' names the rest.  The
sidebar copies no table and hard-codes no glyph: `yeah-faces-icon'
is the one road, and the registry is the one point of adjustment
(the request of 2026-12-30 -- the icon is the whole status when the
display draws it; the word is the fontless fallback).  A state neither table names
-- `unknown' among them -- reads as text alone.  The icon answers
nil unless the policy, the fonts and the build all agree, so the
batch session and the port without the Symbols font keep the plain
word."
  (when-let* ((kind (or (cdr (assq state yeah-mode-line--state-icons))
                        (cdr (assq state yeah-faces--status-kinds)))))
    (yeah-faces-icon kind face)))

(defun yeah-sidebar--session-root (root)
  "Return the durable session directory of ROOT.
The journals of a project live in the `sessions/' directory of the
durable root.  The product stores the journals of a project in its data
home --
`projects/<hash>/' of `yeah-data-home' -- not in the project tree,
and a sidebar that looks under the project lists nothing: the live
run of 2026-12-13 showed `sessions 0' beside a session that had just
finished.  A root that already carries a literal `sessions/' is a
session root and is returned unchanged; anything else asks the
product for the durable directory, when the product is loaded."
  (if (file-directory-p (expand-file-name "sessions" root))
      root
    (if (fboundp 'yeah-product-session-root)
        (yeah-product-session-root root)
      root)))

(defun yeah-sidebar--line (session current-p)
  "Return one sidebar line for SESSION.
CURRENT-P marks the session the journal is reading."
  (let* ((id (format "%s" (plist-get session :id)))
         (title (yeah-sidebar--short-title (plist-get session :title)))
         (status (plist-get session :status))
         (state (format "%s" (or status "unknown")))
         (mtime (plist-get session :mtime))
         (when (if (or (numberp mtime) (consp mtime))
                   (format-time-string "%m-%d %H:%M" mtime t)
                 "---"))
         (prefix (if current-p "» " "  "))
         (title-face (if current-p 'bold 'yeah-faces-metadata))
         (state-face (yeah-sidebar--state-face status))
         (icon (yeah-sidebar--state-icon status state-face))
         (state-echo
          (concat
           (format "state: %s" state)
           (when (memq status '(running awaiting-approval))
             " -- the journal ends mid-run; the run may be dead - open the session to see")))
         (status-part
          (if icon
              ;; The icon is the whole glance when the display can draw
              ;; it; the full state stays in its tooltip.
              (propertize icon 'help-echo state-echo)
            (propertize state 'face state-face 'help-echo state-echo)))
         (text
          (concat
           (propertize prefix 'face 'yeah-faces-dimmed)
           status-part
           "  "
           (propertize title 'face title-face)
           "  "
           (propertize when 'face 'yeah-faces-dimmed))))
    (propertize (concat text "\n")
                'yeah-sidebar--id id
                'keymap yeah-sidebar--line-keymap
                'rear-nonsticky t)))

(defun yeah-sidebar--render (buffer)
  "Render the session list of BUFFER's root into BUFFER.
Return the number of sessions listed."
  (let* ((root (buffer-local-value 'yeah-sidebar--root buffer))
         (current (buffer-local-value 'yeah-sidebar--current buffer))
         ;; The light index: the list renders the head and the tail of
         ;; every journal, never the journals whole -- a refresh costs
         ;; the same few kilobytes whatever the sessions weigh.
         (sessions (sort (yeah-sessions-index-light root)
                         (lambda (a b)
                           (not (time-less-p
                                 (plist-get a :mtime)
                                 (plist-get b :mtime)))))))
    (with-current-buffer buffer
      (let ((inhibit-read-only t))
        (erase-buffer)
        ;; The erase took the hover overlay with it; forget the corpse.
        (setq yeah-sidebar--hover nil)
        ;; New session is always the first road, whether the list is
        ;; empty or full.
        (yeah-touch--insert-button
         (concat "  " (yeah-actions-label
                       'new-session
                       (string-trim (yeah-tr "  New session  "))
                       'yeah-actions-icon nil)
                 "  ")
         'face '(:inherit yeah-touch-button :height 1.2)
         'mouse-face 'highlight
         'action (lambda (_button) (yeah-sidebar-new-session)))
        (insert "\n\n")
        (if (null sessions)
            (insert (propertize
                     (format "No Yeah sessions under %s/sessions\n"
                             (or root "this project"))
                     'face 'yeah-faces-metadata))
          (dolist (session sessions)
            (insert (yeah-sidebar--line
                     session (equal (plist-get session :id) current)))))
        ;; The line the journal is reading carries its own ground:
        ;; the » glyph alone was noise in a column of glyphs (the
        ;; complaint of 2026-12-28).  An overlay, not a face property
        ;; -- the segments of the line wear their semantic faces, and
        ;; a face under a text property never paints over them.
        (when current
          (let ((wanted (format "%s" current)))
            (save-excursion
              (goto-char (point-min))
              (while (not (eobp))
                (when (equal (get-text-property (point) 'yeah-sidebar--id)
                             wanted)
                  (let ((ground (make-overlay (line-beginning-position)
                                              (line-end-position))))
                    (overlay-put ground 'face 'yeah-sidebar-current)
                    ;; Below the pointer's face: the hover answers
                    ;; what the finger is about to pick.
                    (overlay-put ground 'priority 40)))
                (forward-line 1)))))
        (goto-char (point-min))))
    (length sessions)))

(defun yeah-sidebar--header-button (label command)
  "Return the sidebar header segment LABEL that runs COMMAND.
The button answers a finger and a stylus alike: both mouse buttons
carry the command (the walk of 2026-12-21) -- on the release, never
on the press: a press fires before the port can see a drag, and a
swipe that began on the button must not run the button (the walk of
2026-12-23).  The road is the one header button road of the touch
layer, and the guarded drag answers a pen tap that slid (the walk
of 2026-12-26)."
  (let ((text (concat " " label " ")))
    (add-face-text-property 0 (length text) 'yeah-touch-button t text)
    (propertize text
                'mouse-face 'highlight
                'keymap (yeah-touch--close-keymap command))))

(defun yeah-sidebar--buffer (&optional root)
  "Return the sidebar buffer for ROOT, creating it if needed."
  (or (get-buffer "*Yeah Sidebar*")
      (with-current-buffer (get-buffer-create "*Yeah Sidebar*")
        (yeah-sidebar-mode)
        (setq yeah-sidebar--root (or root default-directory))
        (current-buffer))))

(defun yeah-sidebar--window ()
  "Return the live sidebar window, or nil."
  (when-let* ((buffer (get-buffer "*Yeah Sidebar*")))
    (get-buffer-window buffer)))

(defun yeah-sidebar-refresh ()
  "Refresh the session list of the sidebar."
  (interactive)
  (let ((buffer (get-buffer "*Yeah Sidebar*")))
    (if (not buffer)
        (user-error "No Yeah sidebar is open")
      (let ((count (yeah-sidebar--render buffer)))
        (with-current-buffer buffer
          (setq mode-line-format
                (yeah-mode-line-count "sessions" count))
          (force-mode-line-update))))))

;;;###autoload
(defun yeah-sidebar-show (&optional root)
  "Show the Yeah session sidebar for ROOT beside the journal.
The sidebar that is already open stays where it is: the road is
idempotent, an open never closes what the person left open.  The
sidebar lists the sessions of the project, marks the one the journal
is reading and opens one on RET.  It refreshes here and on `g' --
never on a timer.  Return the sidebar buffer."
  ;; The mark of the current session: the follower reads the journal
  ;; on the selected window and notes it before the render, so the
  ;; list opens already marked (the complaint of the owner,
  ;; 2027-01-01: the mark appeared only after a journal focus).
  (when (fboundp 'yeah-sidebar--note-journal-current)
    (yeah-sidebar--note-journal-current))
  (let* ((raw (or root
                  (bound-and-true-p yeah-product--root)
                  (when (fboundp 'project-current)
                    (when-let* ((project (project-current nil default-directory)))
                      (project-root project)))
                  default-directory))
         (root (yeah-sidebar--session-root raw))
         (buffer (yeah-sidebar--buffer root))
         (count 0))
    (with-current-buffer buffer
      (setq yeah-sidebar--root (expand-file-name root)))
    (setq count (yeah-sidebar--render buffer))
    (with-current-buffer buffer
      (setq mode-line-format
            (yeah-mode-line-count "sessions" count))
      (unless (window-live-p (yeah-sidebar--window))
        (if (yeah-layout-side-window-fits-p yeah-sidebar-window-width)
            (display-buffer
             buffer
             `(display-buffer-in-side-window
               (side . left) (slot . 0)
               (window-width . ,yeah-sidebar-window-width)))
          ;; a narrow frame: the list takes the page's screen, and the
          ;; close brings the journal back
          (let ((window (yeah-layout--main-window)))
            (set-window-parameter window 'yeah-sidebar-return
                                  (window-buffer window))
            (set-window-buffer window buffer))))
      (yeah-sidebar--hover-arm)
      (current-buffer))))

;;;###autoload
(defun yeah-sidebar-toggle (&optional root)
  "Toggle the Yeah session sidebar for ROOT.
With the sidebar open, close it; with it closed, open it beside the
journal.  The sidebar lists the sessions of the project, marks the
one the journal is reading and opens one on RET.  It refreshes here
and on `g' -- never on a timer."
  (interactive)
  (let ((window (yeah-sidebar--window)))
    (if (window-live-p window)
        (if (window-parameter window 'yeah-sidebar-return)
            ;; the page road: the list took the screen, the close
            ;; brings the journal back
            (progn
              (set-window-buffer window
                                 (window-parameter window
                                                   'yeah-sidebar-return))
              (set-window-parameter window 'yeah-sidebar-return nil))
          (when (yeah-touch--window-closable-p window)
            (delete-window window)))
      (yeah-sidebar-show root))))

(defun yeah-sidebar-note-current (root id)
  "Set the session ID that the journal of ROOT is showing.
The note refreshes a sidebar that is already open; a closed sidebar
stays closed -- navigation follows the person, not the other way."
  (when-let* ((buffer (get-buffer "*Yeah Sidebar*")))
    (with-current-buffer buffer
      (setq yeah-sidebar--current id)
      (when (and root (not (string-empty-p root))
                 (equal yeah-sidebar--root
                        (expand-file-name (yeah-sidebar--session-root root))))
        (yeah-sidebar--render buffer)
        (force-mode-line-update)))))

(defun yeah-sidebar-open-session ()
  "Open the session under point through the sidebar."
  (interactive)
  (unless (derived-mode-p 'yeah-sidebar-mode)
    (user-error "Not in the Yeah sidebar"))
  (let ((id (get-text-property (point) 'yeah-sidebar--id)))
    (unless id
      (user-error "No session is under point"))
    (yeah-sidebar--open-session-1 id)))

(defun yeah-sidebar-new-session ()
  "Open a new Yeah session from this sidebar.
The empty list still has a road forward: the button asks the
profile question through the placement and opens the composer."
  (interactive)
  (unless yeah-sidebar--root
    (user-error "No Yeah project is under this sidebar"))
  (require 'yeah-product nil t)
  (if (fboundp 'yeah-product-open)
      (yeah-product-open
       yeah-sidebar--root nil nil nil nil nil
       (and (fboundp 'yeah-product--choose-profile)
            (yeah-product--choose-profile))
       nil t)
    (user-error "No session opener is available")))

(defvar-keymap yeah-sidebar-mode-map
  :doc "Keymap of the Yeah sidebar."
  "RET" #'yeah-sidebar-open-session
  "g" #'yeah-sidebar-refresh
  "q" #'bury-buffer)

(define-derived-mode yeah-sidebar-mode special-mode "Yeah-Sidebar"
  "A side window that lists the sessions of one Yeah project."
  (setq buffer-read-only t)
  (setq header-line-format
        (list (propertize "Yeah sessions" 'face 'mode-line-emphasis)
              "  "
              (yeah-sidebar--header-button
               (yeah-actions-label
                'refresh (yeah-tr "Refresh")
                'yeah-actions-icon t)
               #'yeah-sidebar-refresh)
              "  "
              (propertize "RET open · g · q"
                          'face 'shadow
                          'help-echo "RET open · g refresh · q close")
              ;; The close is the cross of every touch screen, not a
              ;; word (the owner's law of 2026-12-29, restated after
              ;; the phone walk: every window's header carries the
              ;; same `yeah-touch--close-button' mark, and a word
              ;; where the other screens wear a cross reads as a
              ;; different act).  The act is the sidebar's own: the
              ;; cross takes the strip off the screen.
              (yeah-touch--close-button #'yeah-sidebar-toggle)))
  (yeah-faces-adopt))

(provide 'yeah-sidebar)
;;; yeah-sidebar.el ends here
