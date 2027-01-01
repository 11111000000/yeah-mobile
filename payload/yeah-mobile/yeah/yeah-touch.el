;;; yeah-touch.el --- touch layer of the Yeah Mobile UI -*- lexical-binding: t; -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.
;;
;; Yeah is free software: you can redistribute it and/or modify
;; it under the terms of the Apache License, Version 2.0.

;;; Commentary:
;;
;; The touch layer of the Yeah Mobile interface (i146), for the
;; official Emacs Android port.  Everything below activates only under
;; the Android window system and relies on built-in facilities: the
;; tool bar with on-screen key modifiers, the context menu, touch
;; selection gestures, pixel scrolling and the system input method.
;; The projection logic lives in `yeah-ui'; this file only wires the
;; input and chrome around it.
;;
;; The chord translation (i206) makes the key modifiers layout-proof:
;; with the Russian layout of Samsung a Ctrl chord arrives attached to
;; the Cyrillic letter (C-с) and binds to nothing, so the translation
;; rewrites the chord to the Latin key of the same physical position
;; before the key lookup sees it.
;;
;; Tool bar icons are placeholders from etc/images; the button set is
;; an owner decision and may grow into per-mode compositions.

;;; Code:

(require 'cl-lib)
(require 'json)
(require 'yeah-i18n)
;; The mobile Russian data merges into the ru catalog the kernel
;; data file registers; a build without the file still answers
;; English for the mobile keys (the fallback), never an error.
(require 'yeah-i18n-ru-mobile nil t)
(require 'button)
(require 'easymenu)
(require 'face-remap)
(require 'yeah-faces)
(require 'yeah-layout)
(require 'yeah-control)
(require 'yeah-model)
(require 'yeah-mode-line)
(require 'yeah-sessions)
(require 'yeah-actions)
;; The scroll hints (the request of 2026-12-26): the edge arrows
;; ride on top of the buffer while the finger scrolls.  The wiring
;; lives here because the hints are input chrome -- they listen to
;; the commands of scrolling and leave the buffer alone otherwise.
;; Required up front: `yeah-touch-activate' turns the mode on, and
;; a library loaded after the activation would leave the mode a
;; free function to the byte compiler.
(require 'winner)
(require 'yeah-scroll)
(require 'yeah-scrollbar)
(require 'subr-x)

(declare-function yeah-journal-cancel-command "yeah-journal" ())
(declare-function yeah-journal-open-composer-command "yeah-journal" ())
;; The picker marks the current session by its journal file, and the
;; details road is the one that already knows where that file lives;
;; the picker borrows it instead of deriving the path a second time.
(declare-function yeah-journal-details--session-path "yeah-journal-details" ())
(declare-function yeah-journal-details-open-at-point "yeah-journal-details" ())
(declare-function yeah-journal-buffer "yeah-journal" (journal))
(declare-function yeah-journal-view "yeah-journal" (journal))
(declare-function yeah-compose--owner-buffer "yeah-compose" ())
(declare-function yeah-selftest-write-ui-diagnostics "yeah-selftest" ())
(declare-function yeah-product-project-root "yeah-product" ())
(declare-function yeah-product-open "yeah-product"
                  (&optional project-root transport answerer budget nudges
                             frozen profile session-id compose))
(declare-function yeah-product--choose-profile "yeah-product" ())
(declare-function yeah-journal-current-session "yeah-journal" ())
(declare-function yeah-control-active-turn "yeah-control" (control))
(declare-function yeah-control-session "yeah-control" (control))
(declare-function yeah-turn-done "yeah-turn" (turn))
(declare-function yeah-settings-open "yeah-settings" ())
(declare-function yeah-doctor-ui-open "yeah-doctor-ui" ())
(declare-function yeah-logs-menu "yeah-logs" ())
(declare-function yeah-splash--backup-open "yeah-splash" ())
(declare-function yeah-splash--load-settings "yeah-splash" ())
(declare-function yeah-approval-ui-count "yeah-approval-ui" ())
(declare-function yeah-approval-ui-raise "yeah-approval-ui" ())
(declare-function yeah-service-ui--request-control "yeah-service-ui"
                  (method params &optional callback))
(declare-function yeah-service-ui-restart "yeah-service-ui" ())
(declare-function yeah-product-render "yeah-product" (&optional buffer))
(declare-function yeah-product-restart "yeah-product" ())
(declare-function yeah-look-enable "yeah-look" ())

(defgroup yeah-touch nil
  "The touch layer of the Yeah Mobile UI."
  :group 'yeah)

(defface yeah-touch-button
  '((t :background "#3D3D6B" :foreground "white" :height 1.2))
  "The face of a touch button: a filled stage, not an outline.
The port drew the one-pixel box displaced from its text, and the
person read the stray rectangles as unclear marks beside the
buttons (the walk of 2026-12-23).  A filled stage has no thin
lines that can detach, and the white glyphs keep the dark stage
the tool bar already wears.")

(defcustom yeah-touch-text-scale-min -4
  "The smallest text scale the zoom of the phone may reach.
-4 is about half the normal height (`text-scale-mode-step' of 1.2
to the power of -4); anything smaller stops being a text a person
can read back to a normal size with the pinch it came from."
  :type 'integer
  :group 'yeah-touch)

(defcustom yeah-touch-text-scale-max 8
  "The largest text scale the zoom of the phone may reach.
8 is about four times the normal height; anything larger turns one
line of the transcript into a screen, and the pinch loses its road
back (the walk of 2026-12-22: two careless fingers put the
transcript at a gigantic or a microscopic height)."
  :type 'integer
  :group 'yeah-touch)

(defvar yeah-touch--clamping nil
  "Non-nil while the clamp itself runs `text-scale-set'.
The clamp sits on `text-scale-set' with an advice, and the advice
hears the clamp's own call too -- without this flag the clamp
would answer itself forever.")

(defun yeah-touch--clamp-text-scale (&rest _)
  "Clamp this buffer's text scale into the phone's bounds.
The built-in pinch of the port multiplies the scale with no bound,
and the menu items Крупнее and Мельче walk the same road.  The
clamp sits on `text-scale-set' -- the one road every zoom of the
phone takes -- and answers an out-of-bounds amount with the bound
itself, so the zoom stops at the wall and the same gesture that
put the text away brings it back."
  (when (and (not yeah-touch--clamping)
             text-scale-mode
             (numberp text-scale-mode-amount))
    (let ((yeah-touch--clamping t)
          (amount text-scale-mode-amount))
      (cond
       ((< amount yeah-touch-text-scale-min)
        (text-scale-set yeah-touch-text-scale-min))
       ((> amount yeah-touch-text-scale-max)
        (text-scale-set yeah-touch-text-scale-max))))))

(defun yeah-touch--install-zoom-clamp ()
  "Put the text-scale clamp on `text-scale-set', once.
`advice-add' with the same function and the same place replaces
the old advice, so an activation that runs again after a new frame
answers nothing and adds nothing."
  (advice-add 'text-scale-set :after #'yeah-touch--clamp-text-scale))

(defun yeah-touch--clamp-page-delta (delta height)
  "Return the page-scroll DELTA no larger than the window HEIGHT.
The port of 2026-12-28 (the v0.69 phone log): a fling longer than
the window hands `pixel-scroll-precision-scroll-up-page' a DELTA
above the window height, its `posn-at-x-y' gets a negative y, and
the scroll answers `Wrong type argument: wholenump' twice per
fling -- the docstring of the function says in so many words that
it does not work when DELTA is larger than the height.  The clamp
keeps the sign, keeps DELTA above zero, and changes nothing when
the height is not measurable: an honest page of the window is
better than a broken page of the finger."
  (cond
   ((not (integerp delta)) delta)
   ((not (and (integerp height) (> height 0))) delta)
   ((zerop delta) delta)
   ((< delta 0) (- (min (- delta) height)))
   (t (max 1 (min delta height)))))

(defun yeah-touch--guard-page-scroll (fn delta)
  "Run the page scroll FN with DELTA clamped to this window's height."
  (funcall fn (yeah-touch--clamp-page-delta
               delta
               (and (window-live-p (selected-window))
                    (window-text-height nil t)))))

(defun yeah-touch--install-page-scroll-guard ()
  "Put the page-delta clamp on the two page scrolls of the port, once.
The same idempotence as `yeah-touch--install-zoom-clamp': an
activation that runs again replaces the advice with itself."
  (advice-add 'pixel-scroll-precision-scroll-up-page
              :around #'yeah-touch--guard-page-scroll)
  (advice-add 'pixel-scroll-precision-scroll-down-page
              :around #'yeah-touch--guard-page-scroll))

(defun yeah-mobile--journal-buffer ()
  "Return a live Yeah journal buffer, the selected one first."
  (or (and (derived-mode-p 'yeah-journal-mode) (current-buffer))
      ;; A composer owns the journal it was opened for.  Looking through
      ;; `window-list' first would hand an unrelated journal to a composer
      ;; when several sessions are visible.
      (and (derived-mode-p 'yeah-compose-mode)
           (fboundp 'yeah-compose--owner-buffer)
           (yeah-compose--owner-buffer))
      ;; The displayed window comes before the buffer list: a prompt
      ;; belongs to the session the person reads on the screen, and a
      ;; journal opened in the background must not steal the ask (the
      ;; walk of 2026-12-21 -- the second prompt went to a session
      ;; whose journal was not the displayed one, and its answer
      ;; never appeared where it was awaited).
      (cl-find-if (lambda (buffer)
                    (and (buffer-live-p buffer)
                         (with-current-buffer buffer
                           (derived-mode-p 'yeah-journal-mode))))
                  (mapcar #'window-buffer (window-list)))
      (cl-find-if (lambda (buffer)
                    (and (buffer-live-p buffer)
                         (with-current-buffer buffer
                           (derived-mode-p 'yeah-journal-mode))))
                  (buffer-list))))

(defun yeah-mobile-agent-focus-command ()
  "Return to the current session, or the sidebar when none is open."
  (if-let* ((buffer (yeah-mobile--journal-buffer)))
      (yeah-layout-show buffer t)
    (require 'yeah-sidebar nil t)
    (if (fboundp 'yeah-sidebar-show)
        (yeah-sidebar-show
         (and (fboundp 'yeah-product-project-root)
              (yeah-product-project-root)))
      (yeah-attached))))

(defun yeah-mobile--data-home ()
  "Return the durable data home visible to the mobile UI."
  (if (and (boundp 'yeah-data-home)
           (stringp yeah-data-home)
           (not (string-empty-p yeah-data-home)))
      yeah-data-home
    (expand-file-name
     "yeah/"
     (or (getenv "XDG_DATA_HOME")
         (expand-file-name ".local/share/" (getenv "HOME"))))))

(defun yeah-mobile--same-directory-p (a b)
  "Return non-nil when A and B name the same directory."
  (and (stringp a) (stringp b)
       (string-equal (file-truename (directory-file-name a))
                     (file-truename (directory-file-name b)))))

(defun yeah-mobile--project-dir-of (root)
  "Return the durable directory ROOT's sessions live in, or nil.
The directory is named by the same hash the opener derives from
ROOT; it is computed here, never created -- a wrong candidate must
not litter the data home with an empty project directory."
  (require 'yeah-product nil t)
  (let ((canonical (and (fboundp 'yeah-product--canonical-root)
                        (yeah-product--canonical-root root))))
    (when canonical
      (expand-file-name
       (format "projects/%s"
               (secure-hash 'sha256
                            (encode-coding-string canonical 'utf-8)))
       (yeah-mobile--data-home)))))

(defun yeah-mobile--session-journal-file (session)
  "Return the durable journal file the SESSION row was built from, or nil."
  (let ((root (plist-get session :project-root))
        (id (plist-get session :id)))
    (and (stringp root) (stringp id) (not (string-empty-p id))
         (expand-file-name (concat id ".jsonl")
                           (expand-file-name "sessions" root)))))

(defun yeah-mobile--session-project (session)
  "Return the project root SESSION's durable directory is named by, or nil.
The directory a journal lives in is named by a hash of its project
root, and a hash runs backwards only by proof: a candidate root --
the cwd the journal's header carries, then the project the picker
stands in -- wins when recomputing its durable directory answers
the one SESSION was found in.  A journal whose project cannot be
proved stays unopened: opening it under a guessed root would grow
an empty twin of it in the wrong project."
  (let ((home (plist-get session :project-root))
        (candidates (delq nil
                          (list (plist-get session :cwd)
                                (and (fboundp 'yeah-product-project-root)
                                     (condition-case nil
                                         (yeah-product-project-root)
                                       (error nil)))))))
    (when (and (stringp home) (not (string-empty-p home)))
      (cl-some
       (lambda (candidate)
         (and (yeah-mobile--same-directory-p
               (yeah-mobile--project-dir-of candidate) home)
              (directory-file-name candidate)))
       candidates))))

(defun yeah-mobile--sessions-across-projects ()
  "Return every durable session, newest first, with its project root.
Each row is a light-index read -- the head and the tail of the
journal, a few kilobytes, whatever the journal weighs -- so the
picker opens as cheaply as it lists.  :project-root is the
directory the journal file actually lives in, the parent of its
sessions/ directory; the cwd the header carries stays only the
display hint of :project-name, never the road of the open: a
header that names another project does not move the journal, and
opening it there grew the empty twins this list once showed."
  (let ((base (expand-file-name "projects/" (yeah-mobile--data-home)))
        (sessions nil))
    (when (file-directory-p base)
      (dolist (project-dir
               (directory-files base t directory-files-no-dot-files-regexp t))
        (when (file-directory-p (expand-file-name "sessions" project-dir))
          (condition-case nil
              (dolist (session (yeah-sessions-index-light project-dir))
                (let* ((cwd (plist-get session :cwd))
                       (file (and (stringp (plist-get session :id))
                                  (not (string-empty-p (plist-get session :id)))
                                  (expand-file-name
                                   (concat (plist-get session :id) ".jsonl")
                                   (expand-file-name "sessions" project-dir)))))
                  (push (append session
                                (list :project-root project-dir
                                      :file file
                                      :project-name
                                      (and (stringp cwd)
                                           (not (string-empty-p cwd))
                                           (file-name-nondirectory
                                            (directory-file-name cwd)))))
                        sessions)))
            (error nil)))))
    (sort (nreverse sessions)
          (lambda (a b)
            (let ((ta (plist-get a :mtime))
                  (tb (plist-get b :mtime)))
              (cond ((and ta tb) (time-less-p tb ta))
                    (ta t)
                    (tb nil)
                    (t (string< (format "%s" (plist-get a :id))
                                (format "%s" (plist-get b :id))))))))))

(defun yeah-mobile--current-session-id ()
  "Return the id of the journal on screen, or nil."
  (let ((buffer (yeah-mobile--journal-buffer)))
    (when (buffer-live-p buffer)
      (with-current-buffer buffer
        (or (and (boundp 'yeah-service-ui--session-id)
                 yeah-service-ui--session-id)
            (and (boundp 'yeah-product--control)
                 yeah-product--control
                 (fboundp 'yeah-control-session)
                 (plist-get (yeah-control-session yeah-product--control) :id))
            (and (fboundp 'yeah-journal-current-session)
                 (plist-get (yeah-journal-current-session) :id)))))))

(defun yeah-mobile--current-session-file ()
  "Return the durable journal file of the session on screen, or nil.
The file, not the id alone, tells which twin the screen reads when
two projects carry journals of one id: the row whose file answers
the screen's file is the one the check of the picker marks.  The
road is the details road -- it already derives the durable path of
the journal from the root and the id of the screen, with the
carried-journal fallback -- borrowed here so both roads name the
same file."
  (require 'yeah-journal-details nil t)
  (let ((buffer (yeah-mobile--journal-buffer)))
    (if (not (and (buffer-live-p buffer)
                  (fboundp 'yeah-journal-details--session-path)))
        nil
      (with-current-buffer buffer
        (condition-case nil
            (yeah-journal-details--session-path)
          (error nil))))))

(defun yeah-mobile--session-label (session current &optional current-file)
  "Return the tappable label of SESSION, marking CURRENT.
CURRENT is the id of the session on screen, CURRENT-FILE the file
its journal lives in.  When two projects carry twins of one id, an
id alone would check both rows and one of the two would lie: the
file the screen reads picks the one row that is true, and when no
file is known the id alone still decides."
  (let* ((status (or (plist-get session :status) 'unknown))
         (face (cond
                ((memq status '(running awaiting-approval))
                 'yeah-faces-running)
                ((eq status 'completed) 'yeah-faces-success)
                ((memq status '(error unfinished cancelled))
                 'yeah-faces-warning)
                (t 'yeah-faces-metadata)))
         (kind (or (cdr (assq status yeah-mode-line--state-icons))
                   (cdr (assq status yeah-faces--status-kinds))))
         (icon (and kind (yeah-faces-icon kind face)))
         (title (or (plist-get session :title)
                    (plist-get session :id)))
         (model (plist-get session :model))
         (project (plist-get session :project-name))
         (file (plist-get session :file))
         (here (and (equal (plist-get session :id) current)
                    (or (null current-file)
                        (null file)
                        (string-equal (file-truename file)
                                      (file-truename current-file))))))
    (concat (if here "✓ " "")
            (if icon icon (concat (format "%s" status) " "))
            " "
            (truncate-string-to-width (format "%s" title) 40 nil nil "…")
            (when model (format " · %s" model))
            (when (and project (not (string-empty-p project)))
              (format " · %s" project)))))

(defun yeah-mobile--open-session (session)
  "Open SESSION where its journal file actually lives.
The journal must still exist where the list found it, and the
project root handed to the opener must be proved to name that very
directory -- the proof is the recomputed hash of a candidate root.
A pick whose journal is gone, or whose project cannot be proved,
refuses here instead of opening an empty twin of the session in a
guessed project: the tap never creates a journal, it only opens
the one the list already read."
  (let ((file (yeah-mobile--session-journal-file session)))
    (unless (and file (file-exists-p file))
      (user-error (yeah-tr "This session's journal no longer exists")))
    (require 'yeah-product nil t)
    (if (not (fboundp 'yeah-product-open))
        (user-error "No session opener is available")
      (let ((project (yeah-mobile--session-project session)))
        (unless project
          (user-error
           (yeah-tr
            "Yeah cannot name the project this session belongs to; open it from the project it was made in")))
        (yeah-product-open project nil nil nil nil nil
                           (plist-get session :profile)
                           (plist-get session :id) nil)))))

(defun yeah-mobile-agent-command ()
  "Open the tappable session picker and the New session road."
  (interactive)
  (let* ((current (yeah-mobile--current-session-id))
         (current-file (yeah-mobile--current-session-file))
         (sessions (yeah-mobile--sessions-across-projects))
         (journal (yeah-mobile--journal-buffer))
         (groups nil))
    (cond
     ;; With no journal the session list, whose first road is New session,
     ;; is the most useful screen; the list is also the one place that
     ;; names every durable session before one is open.
     ((null journal)
      (require 'yeah-sidebar nil t)
      (if (fboundp 'yeah-sidebar-show)
          (yeah-sidebar-show
           (and (fboundp 'yeah-product-project-root)
                (yeah-product-project-root)))
        (user-error "No session opener is available")))
     (t
      (when sessions
        (push (cons (yeah-tr "Sessions")
                    (mapcar (lambda (session)
                              (cons (yeah-mobile--session-label
                                     session current current-file)
                                    (lambda ()
                                      (interactive)
                                      (yeah-mobile--open-session session))))
                            sessions))
              groups))
      (push (cons (yeah-tr "Other")
                  (append
                   (list (cons (yeah-tr "New session")
                               'yeah-mobile-new-session-command))
                   (when current
                     (list (cons (yeah-tr "Restart agent")
                                 'yeah-mobile-restart-agent)))))
            groups)
      (yeah-touch--command-menu-open
       (yeah-tr "Sessions")
       (nreverse groups)
       (and (buffer-live-p journal) journal))))))

(defun yeah-mobile-restart-agent ()
  "Restart the agent of the session on screen without losing its history."
  (interactive)
  (let ((buffer (yeah-mobile--journal-buffer)))
    (unless (buffer-live-p buffer)
      (user-error (yeah-tr "No journal is open")))
    (with-current-buffer buffer
      (cond
       ((derived-mode-p 'yeah-service-ui-mode)
        (unless (fboundp 'yeah-service-ui-restart)
          (require 'yeah-service-ui nil t))
        (funcall #'yeah-service-ui-restart))
       ((derived-mode-p 'yeah-mode)
        (unless (fboundp 'yeah-product-restart)
          (require 'yeah-product nil t))
        (funcall #'yeah-product-restart))
       (t
        (user-error (yeah-tr "This session does not support restart")))))))

(defun yeah-mobile-input-command ()
  "Open or focus the composer of the displayed journal.
The composer belongs to the journal on the screen: it is never a
global toggle that can hide another session's composer."
  (interactive)
  (cond
   ((derived-mode-p 'yeah-compose-mode)
    (when-let* ((window (get-buffer-window (current-buffer))))
      (select-window window)))
   ((derived-mode-p 'yeah-journal-mode)
    (yeah-journal-open-composer-command))
   ((if-let* ((buffer (yeah-mobile--journal-buffer)))
        (with-current-buffer buffer
          (yeah-journal-open-composer-command)
          t)))
   (t
    (yeah-mobile-agent-command))))

(defun yeah-mobile--current-model (buffer)
  "Return the model of BUFFER's session, or the model default."
  (with-current-buffer buffer
    (cond
     ((derived-mode-p 'yeah-service-ui-mode)
      (or (let ((records (and (boundp 'yeah-service-ui--records)
                              yeah-service-ui--records)))
            (and (listp records)
                 (cl-loop for record in (reverse records)
                          when (and (equal (plist-get record :type)
                                           "session-model")
                                    (plist-get record :model))
                          return (format "%s" (plist-get record :model)))))
          (yeah-model-default)))
     ((and (boundp 'yeah-product--control)
           yeah-product--control)
      (or (let ((session (and (fboundp 'yeah-control-session)
                              (yeah-control-session
                               yeah-product--control))))
            (and session
                 (plist-get session :model)
                 (format "%s" (plist-get session :model))))
          (and (boundp 'gptel-model)
               gptel-model
               (format "%s" gptel-model))
          (yeah-model-default)))
     (t (yeah-model-default)))))

(defun yeah-mobile--select-model (model)
  "Make MODEL the model of the current session's next run."
  (let ((buffer (yeah-mobile--journal-buffer)))
    (unless (buffer-live-p buffer)
      (user-error (yeah-tr "No journal is open")))
    (with-current-buffer buffer
      (cond
       ((derived-mode-p 'yeah-service-ui-mode)
        (unless (and (boundp 'yeah-service-ui--client)
                     yeah-service-ui--client
                     (boundp 'yeah-service-ui--session-id)
                     yeah-service-ui--session-id
                     (fboundp 'yeah-service-ui--request-control))
          (user-error (yeah-tr "No service session in this buffer")))
        (yeah-service-ui--request-control
         "session/set_config_option"
         (list :sessionId yeah-service-ui--session-id
               :configId (if (boundp 'yeah-acp-model-option-id)
                             yeah-acp-model-option-id
                           "model")
               :value model))
        (message (yeah-tr "Model: %s" model)))
       ((and (boundp 'yeah-product--control)
             yeah-product--control)
        (let ((session (yeah-control-session yeah-product--control)))
          (setq gptel-model (yeah-model-symbol model))
          (when (fboundp 'yeah-events-write)
            (yeah-events-write session "session-model" :model model))
          (when (fboundp 'yeah-product-render)
            (yeah-product-render buffer))
          (force-mode-line-update)
          (message (yeah-tr "Model: %s" model))))
       (t
        (user-error (yeah-tr "No active session model")))))))

(defun yeah-mobile-model-picker ()
  "Open a tappable list of the models a session may run on."
  (interactive)
  (let* ((buffer (or (let ((journal (yeah-mobile--journal-buffer)))
                       (and (buffer-live-p journal) journal))
                     (current-buffer)))
         (current (if (buffer-live-p buffer)
                      (yeah-mobile--current-model buffer)
                    (yeah-model-default)))
         (models (yeah-model-names)))
    (when (and (null models)
               (fboundp 'yeah-splash--load-settings))
      (yeah-splash--load-settings)
      (setq models (yeah-model-names)))
    (unless models
      (user-error (yeah-tr "No models are configured")))
    (yeah-touch--command-menu-open
     (yeah-tr "Model")
     (list
      (cons (yeah-tr "Choose a model")
            (mapcar
             (lambda (model)
               (cons (if (equal model current)
                         (concat "✓ " model)
                       model)
                     (lambda ()
                       (interactive)
                       (yeah-mobile--select-model model))))
             models)))
     buffer)))

(defun yeah-mobile-context-menu (menu menu-prefix)
  "Append the Yeah section to the touch context MENU.
The tools the toolbar gave up -- the zoom, the theme, the doctor,
the backup -- live here, one section among the editing verbs."
  (define-key-after menu [yeah-sep] menu-separator menu-prefix)
  (define-key-after menu [yeah-zoom-in]
    (list 'menu-item (yeah-tr "Larger") 'text-scale-increase) 'yeah-sep)
  (define-key-after menu [yeah-zoom-out]
    (list 'menu-item (yeah-tr "Smaller") 'text-scale-decrease) 'yeah-zoom-in)
  (define-key-after menu [yeah-theme]
    (list 'menu-item (yeah-tr "Theme") 'yeah-mobile--theme-toggle) 'yeah-zoom-out)
  (define-key-after menu [yeah-doctor]
    (list 'menu-item (yeah-tr "Diagnostics") 'yeah-doctor-ui-open) 'yeah-theme)
  (define-key-after menu [yeah-backup]
    (list 'menu-item (yeah-tr "Backup") 'yeah-splash--backup-open) 'yeah-doctor)
  (define-key-after menu [yeah-splash]
    (list 'menu-item (yeah-tr "Splash screen") 'yeah-splash-show) 'yeah-backup)
  (define-key-after menu [yeah-wizard]
    (list 'menu-item (yeah-tr "Provider and models") 'yeah-splash--wizard-open) 'yeah-splash)
  menu)

(defun yeah-touch--icon (name)
  "The image spec of the shipped Yeah Mobile icon NAME.
The payload icons under lib/yeah/icons travel with every OTA
update, so they win; the APK assets under etc/images/yeah are the
fallback that only a new APK install refreshes (the v0.34 index
fix).  PNG only: `tool-bar-local-item' builds its candidates from
XPM, PBM and XBM only -- with it the images resolve to nil and the
bar draws six invisible buttons, which is exactly the empty bar of
v0.32.  The spec is explicit, so the PNG is the one thing it looks
for.  Both branches return an `(image ...)' spec, the shape the
native tool bar tests with `imagep' before drawing a button: a bare
`:type'/`:file' plist is not an image and every item that carries
one is silently skipped."
  (or (let ((file (expand-file-name
                   (concat "yeah-mobile/lib/yeah/icons/" name ".png")
                   user-emacs-directory)))
        (and (file-exists-p file)
             (find-image (list (list :type 'png :file file
                                     :ascent 'center)))))
      (find-image (list (list :type 'png
                              :file (concat "yeah/" name ".png")
                              :ascent 'center)))))

(defconst yeah-touch--brand "#3D3D6B"
  "The stage of the tool bar; the same value as `yeah-splash--brand'.
The white glyphs need a dark stage: on a light tool bar they were
invisible, which is the plain squares of the 2026-12-21 walk.")

(defun yeah-touch--style-tool-bar ()
  "Give the tool bar the brand stage of the white glyphs.
A light tool bar swallowed the white PNG glyphs (the plain squares
of the 2026-12-21 walk); a theme load repaints the face, so the
theme hook re-asserts the style after every enable-theme."
  (set-face-attribute 'tool-bar nil
                      :background yeah-touch--brand
                      :foreground "white")
  ;; The v0.37 regression died here: re-deriving the tool bar window
  ;; on every style pass (modify-frame-parameters of
  ;; `tool-bar-position' after the bar was mapped) made the port drop
  ;; the window and never rebuild it.  The position is set once, in
  ;; the activation, before the mode turns on; a style pass paints the
  ;; face and nothing else.
  (when (frame-live-p (selected-frame))
    (redraw-frame (selected-frame))))

(defun yeah-touch--style-approval-buttons ()
  "Paint the kernel's approval answer buttons with the touch stage.
The shape belongs to the kernel and the paint to the surface: the
inverted stage the kernel ships reads on a desktop, and the phone
wears the brand colours the tool bar and the header buttons carry --
one stage on every button a finger presses (the walk of 2026-12-24
met the answers as bare links, and a stage that changes colour
between the toolbar and the question reads as two different
interfaces)."
  (when (facep 'yeah-approval-button)
    (set-face-attribute 'yeah-approval-button nil
                        :inverse-video nil
                        :background yeah-touch--brand
                        :foreground "white")))

(defvar yeah-touch--errors nil
  "Errors the activation survived, newest first.
One failing decoration must not take the tool bar down with it --
the empty bar of the 2026-12-21 walk was exactly such an abort,
and nothing on the screen named it.")

(defun yeah-touch--safe (label fn)
  "Call FN under LABEL, recording a failure in `yeah-touch--errors'."
  (condition-case err
      (funcall fn)
    (error (push (format "%s: %s" label (error-message-string err))
                 yeah-touch--errors))))

(defun yeah-mobile-send-command ()
  "Send the composer draft from the composer buffer.
Kept for callers of the old tool-bar verb; the phone's visible Send
lives inside the composer field now."
  (interactive)
  (if (derived-mode-p 'yeah-compose-mode)
      (yeah-compose-send)
    (yeah-mobile-input-command)))

(defun yeah-touch--posn-point-here (posn)
  "Return POSN's point when it names a place in the buffer being read.
The mirror of `yeah-faces--posn-point-here' in the kernel (wave
i275): the journal re-renders between press and release, and a
stale release point makes `get-char-property' signal
args-out-of-range inside the guarded drag -- the phone log of
v0.69 names that error nine times, each one killing the press of
the button the guard was supposed to keep alive.  A stale position
is the drag walking away from the stage, and it reads as gone,
never as a signal."
  (let ((point (and (consp posn) (posn-point posn))))
    (and (integerp point)
         (>= point (point-min))
         (<= point (point-max))
         point)))

(defun yeah-touch--drag-stayed-on-map (event map)
  "Return non-nil when EVENT ended on a stage carrying MAP.
A release whose position the journal has left behind reads as gone,
not as a signal (the phone log of 2026-12-28, the kernel wave i275
of the same defect)."
  (let ((point (yeah-touch--posn-point-here (event-end event))))
    (and point
         (eq (get-char-property point 'keymap) map))))

(defun yeah-touch--press-keymap (command)
  "Return a buffer keymap that runs COMMAND on finger and stylus.
The press is a no-op so the Android touch road can recognize a tap;
the release answers the clean click, and a drag answers only when it
stayed on the same stage.  Event-taking commands receive the drag
event through `call-interactively'."
  (let* ((map (make-sparse-keymap))
         (drag (lambda (event)
                 (interactive "e")
                 (when (yeah-touch--drag-stayed-on-map event map)
                   (call-interactively command)))))
    (define-key map "\r" command)
    (define-key map [down-mouse-1] #'ignore)
    (define-key map [down-mouse-3] #'ignore)
    (define-key map [mouse-1] command)
    (define-key map [mouse-2] command)
    (define-key map [mouse-3] command)
    (define-key map [drag-mouse-1] drag)
    (define-key map [drag-mouse-3] drag)
    map))

(defun yeah-touch--push-button-drag (event)
  "Push a button when a stylus or finger drag stayed on it."
  (interactive "e")
  (let* ((start (event-start event))
         (end (event-end event))
         (from (and (consp start) (posn-point start)))
         (to (and (consp end) (posn-point end)))
         (button (and from (button-at from))))
    (when (and button (eq button (and to (button-at to))))
      (push-button event t))))

(defvar yeah-touch--button-map
  (let ((map (make-sparse-keymap)))
    (define-key map "\r" #'push-button)
    (define-key map [follow-link] 'mouse-face)
    (define-key map [down-mouse-1] #'ignore)
    (define-key map [down-mouse-3] #'ignore)
    (define-key map [mouse-1] #'push-button)
    (define-key map [mouse-2] #'push-button)
    (define-key map [mouse-3] #'push-button)
    (define-key map [drag-mouse-1] #'yeah-touch--push-button-drag)
    (define-key map [drag-mouse-3] #'yeah-touch--push-button-drag)
    (define-key map [touchscreen-down] #'push-button)
    map)
  "The touch road of an `insert-button' on the phone.")

(defun yeah-touch--nobreak-label (label)
  "Return LABEL with every plain space made non-breaking.
The label is rebuilt character by character, and each character
carries its own properties into the new string: the help-echo and
the face of the icon and of the text ride with their spaces, so
the filled pill stays one painted stage.  `string-replace' and
friends were measured on 2026-12-30 and drop the properties at
the replaced spaces -- a hole in the pill's own paint -- so the
walk is done by hand.

With the spaces no-break, the space between two buttons stays the
only break opportunity of a row, and `word-wrap' moves a button
that does not fit to the next line whole, instead of breaking it
mid-label (the walk of 2026-12-30).  A label longer than the
whole line still breaks at the edge -- the worst case is the old
behavior, never worse."
  (let ((parts nil))
    (dotimes (i (length label))
      (let* ((char (aref label i))
             (char (if (eq char ?\s) ?\u00A0 char))
             (props (text-properties-at i label)))
        (push (if props
                  (apply #'propertize (string char) props)
                (string char))
              parts)))
    (apply #'concat (nreverse parts))))

(defun yeah-touch--label-key (key)
  "Return KEY as a body button label reads in the buffer.
The label is one atomic tap target: its plain spaces are no-break
spaces (`yeah-touch--nobreak-label'), so a search for a button by
its label reads the characters the button really carries."
  (string-replace " " "\u00A0" key))

(defun yeah-touch--insert-button (label &rest properties)
  "Insert LABEL as a button that answers finger and stylus alike.
PROPERTIES are passed to `insert-button'.  The overlay keeps its
button action and receives the one phone keymap for body buttons,
including the guarded drag that keeps a swipe from firing it.

The label rides as one atomic tap target: its plain spaces become
no-break spaces (`yeah-touch--nobreak-label') and the buffer
wraps at words, so a button that does not fit the line moves to
the next line whole (the walk of 2026-12-30).  The special
display of the no-break space stays off in the buffer
(`nobreak-char-display'), or the pill would paint inverse-video
holes over its own spaces."
  (let ((start (point)))
    (setq-local word-wrap t)
    (setq-local nobreak-char-display nil)
    (apply #'insert-button (yeah-touch--nobreak-label label) properties)
    (let ((button (button-at start)))
      (when button
        (overlay-put button 'keymap yeah-touch--button-map))
      button)))

(defun yeah-touch--choose-profile ()
  "The profile question of the phone: buttons instead of a keyboard.
A minibuffer question on a phone means typing a word into a field the
system keyboard fights for; the same three variants as buttons answer
with one tap.  The question blocks the session start, so it runs
inside a recursive edit, and the buttons leave it."
  (let* ((choices (list (cons (yeah-tr "Build — ask before changes") "build")
                        (cons (yeah-tr "Plan — read only") "plan")
                        (cons (yeah-tr "Auto — nobody answers") "auto")))
         (answer nil)
         (config (current-window-configuration))
         (buffer (get-buffer-create "*Yeah профиль*")))
    (with-current-buffer buffer
      ;; The writable comes first: the view of a previous question
      ;; stays on the disk read-only, and an erase against it answered
      ;; «Buffer is read-only» instead of a second question (the walk
      ;; of 2026-12-21, v0.41).
      (setq buffer-read-only nil)
      (erase-buffer)
      (insert (yeah-tr "Choose the session profile:\n\n"))
      (dolist (choice choices)
        (yeah-touch--insert-button
         (concat "  " (car choice) "  ")
         'face '(:inherit yeah-touch-button :height 1.3)
         'action (lambda (_button)
                   (setq answer (cdr choice))
                   (kill-buffer buffer)
                   (exit-recursive-edit)))
        (insert "\n\n"))
      (insert (propertize (yeah-tr "No typing needed — tap a variant.")
                          'face 'shadow))
      (goto-char (point-min))
      (setq buffer-read-only t))
    (switch-to-buffer buffer)
    ;; Whatever exits the question -- a variant button, the system
    ;; back, a quit -- the view never lingers read-only on the road:
    ;; a lingering view turned every later open of the agent into the
    ;; read-only error above.
    (unwind-protect
        (recursive-edit)
      (ignore-errors (kill-buffer buffer))
      (set-window-configuration config))
    (or answer "build")))

(defvar yeah-touch--menu-editing nil
  "Non-nil while a Yeah menu sits in its recursive edit.
The ✕ of a menu answers the edit: a screen that is a recursive
edit closes by ending the edit, not by burying the buffer.")

(defun yeah-touch--context-journal-buffer ()
  "Return the journal buffer of the toolbar's current context, or nil.
A journal answers for itself; a composer answers through the
session it is typing into -- the same displayed journal that owns
the run.  A foreign screen answers for nobody."
  (cond
   ((derived-mode-p 'yeah-journal-mode)
    (current-buffer))
   ((derived-mode-p 'yeah-compose-mode)
    (yeah-mobile--journal-buffer))))

(defun yeah-touch--context-live-p ()
  "Return non-nil when the toolbar context has a live run.
The control's active turn is the fact the button must follow: the
projection can lag behind the run, and a Stop that outlives the
run is a button aimed at nothing.  In the service placement the
turn runs in the child Emacs: the service-ui buffer is all the UI
holds of it, and its busy flag (set from the prompt until the
service answers the outcome) and its live view state are the run.
Without that branch a service turn showed no Stop in the toolbar
or the header strip -- the one cancel the person could not take."
  (when-let* ((buffer (yeah-touch--context-journal-buffer)))
    (with-current-buffer buffer
      (and (derived-mode-p 'yeah-journal-mode)
           (or
            ;; The attached placement: the control owns the active turn.
            (and (boundp 'yeah-product--control)
                 yeah-product--control
                 (let ((turn (and (fboundp 'yeah-control-active-turn)
                                  (yeah-control-active-turn
                                   yeah-product--control))))
                   (and turn
                        (or (not (fboundp 'yeah-turn-done))
                            (not (yeah-turn-done turn))))))
            ;; The service placement: the view of the child's run.
            (and (derived-mode-p 'yeah-service-ui-mode)
                 (or (and (boundp 'yeah-service-ui--busy)
                          yeah-service-ui--busy)
                     (let* ((journal (and (boundp 'yeah-journal--current)
                                          yeah-journal--current))
                            (state (and journal
                                        (plist-get
                                         (plist-get
                                          (yeah-journal-view journal)
                                          :status)
                                         :state))))
                       (member state '("running" "cancelling"))))))))))

(defun yeah-touch--permission-count ()
  "Return how many approval questions the kernel holds, or 0.
The queue and the count live in the kernel; this layer only reads
them.  A payload older than the queue answers 0, so a bar built on
it carries no permission button."
  (if (and (fboundp 'yeah-approval-ui-count)
           (fboundp 'yeah-approval-ui-raise))
      (yeah-approval-ui-count)
    0))

(defun yeah-touch--permission-label ()
  "Return the tool-bar label of the permission button.
The count rides the label when more than one question waits, so the
person knows the answer they give is not the last one the run needs."
  (let ((count (yeah-touch--permission-count)))
    (if (> count 1)
        (yeah-tr "Permission ·%d" count)
      (yeah-tr "Permission"))))

(defun yeah-touch--add-permission-item (map)
  "Add the permission button to MAP when a question waits.
The journal may be closed while a question waits, so the button
belongs in the bar of every screen, not only the agent's own.  The
tap walks the road the queue names: one question takes the view (the
walk of 2026-12-24 lost the oldest question exactly because a second
one replaced it), more than one opens the list the person picks
from -- the picker the owner asked for beside the one-line question
(PLAN §17.1 item 18).  No icon is shipped for it yet, so the item
stays textual -- a text button is the one shape every renderer
draws."
  (when (> (yeah-touch--permission-count) 0)
    (yeah-touch--tool-bar-item map [permission]
                               (yeah-touch--permission-label)
                               (if (> (yeah-touch--permission-count) 1)
                                   #'yeah-approval-ui-pick
                                 #'yeah-approval-ui-raise)
                               (yeah-touch--icon "yeah-permission"))))

(defun yeah-touch--tool-bar-item (map key label command icon)
  "Add to MAP the tool bar item KEY with LABEL and COMMAND.
The item carries ICON when the image resolved; without an image the
item stays textual -- a tool bar that loses its icons must not lose
its buttons (the walk of 2026-12-21 drew a bar with no buttons at
all, and a text button is the one shape every renderer draws)."
  (define-key-after map key
    (if icon
        `(menu-item ,label ,command :image ,icon)
      `(menu-item ,label ,command))))

(defun yeah-touch--build-tool-bar-map ()
  "Return the tool bar map of the current context, images when they resolve.
The map is built at activation and after every theme change, not at
require time: at require the payload may have just landed on the
device, and a stale map drew a bar with no buttons at all."
  (let ((map (make-sparse-keymap))
        (journal-p (derived-mode-p 'yeah-journal-mode))
        (compose-p (derived-mode-p 'yeah-compose-mode))
        (live-p (yeah-touch--context-live-p)))
    ;; Icons are the Yeah Mobile PNG set shipped in the payload
    ;; (lib/yeah/icons) and in assets/etc/images/yeah: drawn for the
    ;; phone instead of the stock desktop placeholders.  The core
    ;; buttons stay global; the verbs that name a run ride only with
    ;; that run's screen.
    ;; The permission button stands first: a question that waits must
    ;; catch the eye on every screen, and the journal that would carry
    ;; the header strip may not be open at all.
    (yeah-touch--add-permission-item map)
    (yeah-touch--tool-bar-item map [home] (yeah-tr "Home")
                              #'yeah-splash-show
                              (yeah-touch--icon "yeah-splash"))
    (yeah-touch--tool-bar-item map [agent] (yeah-tr "Agent")
                              #'yeah-mobile-agent-command
                              (yeah-touch--icon "yeah-agent"))
    (yeah-touch--tool-bar-item map [new-session] (yeah-tr "New session")
                              #'yeah-mobile-new-session-command
                              (yeah-touch--icon "yeah-new-session"))
    (yeah-touch--tool-bar-item map [sessions] (yeah-tr "Sessions")
                              #'yeah-sidebar-toggle
                              (yeah-touch--icon "yeah-sessions"))
    ;; The logs button is one question with three answers: the whole
    ;; journal, its errors, its warnings -- one dropdown from one
    ;; button, not a row of buttons (the owner's request of
    ;; 2026-12-29).
    (yeah-touch--tool-bar-item map [logs] (yeah-tr "Logs")
                              #'yeah-logs-menu
                              (yeah-touch--icon "yeah-logs"))
    ;; The screen history the edge gesture was meant to carry: the
    ;; system gesture of Android 10+ owns the screen edge and answers
    ;; the swipe with its own step, so the road the person can
    ;; actually take is the pair of buttons (the walk of 2026-12-29).
    (yeah-touch--tool-bar-item map [back] (yeah-tr "Back")
                              #'yeah-touch--winner-back
                              (yeah-touch--icon "yeah-back"))
    (yeah-touch--tool-bar-item map [forward] (yeah-tr "Forward")
                              #'yeah-touch--winner-forward
                              (yeah-touch--icon "yeah-forward"))
    ;; The journal opens its composer with «Написать».  The composer
    ;; itself has no Send in the tool bar: its Send is a visible button
    ;; inside the input field, so the command cannot run in whatever
    ;; window happened to be selected when the frame-level bar fired.
    (when journal-p
      (yeah-touch--tool-bar-item map [input] (yeah-tr "Write")
                                #'yeah-mobile-input-command
                                (yeah-touch--icon "yeah-compose")))
    (when (and (or journal-p compose-p) live-p)
      (yeah-touch--tool-bar-item map [stop] (yeah-tr "Stop")
                                #'yeah-journal-cancel-command
                                (yeah-touch--icon "yeah-stop")))
    ;; Long-press is reserved for drag selection, so the context menu
    ;; gets its own button -- and the toolbar uses the same tappable
    ;; menu the strip uses, not the port's keyboard-facing context
    ;; menu.
    (yeah-touch--tool-bar-item map [menu] (yeah-tr "Menu")
                              #'yeah-mobile-menu-command
                              (yeah-touch--icon "yeah-menu"))
    map))

(defun yeah-touch--set-local-tool-bar ()
  "Install the context tool bar in the current buffer.
The global map stays the quiet map of a foreign screen; a journal
or composer gets its own verbs, and the Stop verb is present only
while its run is live."
  (setq-local tool-bar-map (yeah-touch--build-tool-bar-map))
  (when (fboundp 'tool-bar--flush-cache)
    (tool-bar--flush-cache)))

(defvar yeah-touch--winner-last nil
  "The last screen-history action the wrappers took: `undo' or `redo'.
`winner-undo' continues a back run only when `last-command' is
`winner-undo', and `winner-redo' refuses to run unless it was.  The
phone reaches both through wrappers -- the toolbar buttons and the
edge swipe inside `touch-screen-scroll' -- so the command loop never
puts the winner name into `last-command'; `yeah-touch--winner-call'
binds it from this state around the call.  A command that intervenes
clears the state: a redo after another command would cancel an undo
sequence whose ring has already moved.")

(defun yeah-touch--winner-call (command)
  "Call winner COMMAND with the sequence state it expects.
`winner-undo' continues an undo run only when `last-command' is
`winner-undo', and `winner-redo' refuses to run unless it was.  This
wrapper `let'-binds `last-command' from `yeah-touch--winner-last'
around the call; the command loop still sees the real command name."
  (let ((last-command (if (eq yeah-touch--winner-last 'undo)
                          'winner-undo
                        last-command)))
    (funcall command)))

(defun yeah-touch--winner-back ()
  "Step one screen back in the window history, naming an empty one.
`winner-undo' signals when the history has nothing behind it, and
an error inside a toolbar tap is the bell the phone answers with a
vibration (the walk of 2026-12-29).  The button says so in words
instead: the same honesty `yeah-touch--winner-step' keeps for the
edge gesture, on the road the person can actually reach when the
system gesture eats the screen edge."
  (interactive)
  (condition-case err
     (progn
       (yeah-touch--winner-call #'winner-undo)
       (setq yeah-touch--winner-last 'undo))
    (error
     (message (yeah-tr "Yeah: nowhere back — the window history is empty (%.60s)"
                       (error-message-string err))))))

(defun yeah-touch--winner-forward ()
  "Step one screen forward in the window history, naming an empty one.
The mirror of `yeah-touch--winner-back': the forward road answers
only after a back step has left history ahead, and a tap that finds
nothing says it without ringing."
  (interactive)
  (condition-case err
     (if (eq yeah-touch--winner-last 'undo)
         (progn
           (yeah-touch--winner-call #'winner-redo)
           (setq yeah-touch--winner-last 'redo))
       (user-error "No further window configuration forward"))
    (error
     (message (yeah-tr "Yeah: nowhere forward — the window history is empty (%.60s)"
                       (error-message-string err))))))

;; The sync of the journal bar follows; the winner commands above are
;; the toolbar road of the screen history.
(defun yeah-touch--sync-journal-tool-bar (journal &rest _)
  "Rebuild the context tool bar of JOURNAL after its view moves.
A toolbar cache keyed only by the old keymap keeps a vanished Stop
alive; rebuilding after every projection application lets the
button follow the run, not the first render.  The permission queue
rides the same projections -- a request lands as a record before the
view opens and the decision lands as one when it closes -- so this
is the moment the default bar of every other screen learns the
button appeared or went away."
  (yeah-touch--sync-permission-tool-bar)
  (when-let* ((buffer (and (fboundp 'yeah-journal-buffer)
                           (yeah-journal-buffer journal)))
              (live (buffer-live-p buffer)))
    (with-current-buffer buffer
      (yeah-touch--set-local-tool-bar))
    ;; The composer shares the run and therefore the Stop state; a
    ;; refresh that repaints only the journal leaves a stale Stop
    ;; under the person's fingers.
    (dolist (candidate (buffer-list))
      (when (and (buffer-live-p candidate)
                 (with-current-buffer candidate
                   (derived-mode-p 'yeah-compose-mode)))
        (with-current-buffer candidate
          (when (eq (yeah-touch--context-journal-buffer) buffer)
            (yeah-touch--set-local-tool-bar)))))))

(defvar yeah-touch--permission-state nil
  "The permission count the default tool bar was last built with.
The default bar of a foreign screen cannot re-render a changed map
by itself -- the port builds its tool-bar view once -- so the sync
compares this count with the queue and pays the off-on cycle only
when the queue actually crossed.")

(defun yeah-touch--refresh-tool-bar ()
  "Rebuild the tool bars by the one order that works on the port.
The map first, the flush, the full off-on cycle, the style, the
redraw -- the order v0.37 proved; a second implementation of the
rebuild is a second behaviour of the rebuild.  The permission sync
and the language cycler both call it.  The local bars of the journal
and the composer re-install too: they rebuild on every projection,
and a language change is a projection the person asked for."
  (setq-default tool-bar-map (yeah-touch--build-tool-bar-map))
  (when (fboundp 'tool-bar--flush-cache)
    (tool-bar--flush-cache))
  (tool-bar-mode -1)
  (tool-bar-mode 1)
  (yeah-touch--style-tool-bar)
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer
      (when (derived-mode-p 'yeah-journal-mode 'yeah-compose-mode)
        (yeah-touch--set-local-tool-bar))))
  (when (frame-live-p (selected-frame))
    (redraw-frame (selected-frame))))

(defun yeah-touch--sync-permission-tool-bar ()
  "Rebuild the default tool bar when the permission queue changed.
The journal and the composer rebuild their local bars on every
projection; a screen that shows the default bar -- the splash, the
session list, the settings -- learns of a waiting question only
here.  The rebuild is the one order that worked before v0.37: the
map first, the full off-on cycle, the redraw; a state that did not
change pays nothing."
  (let ((count (yeah-touch--permission-count)))
    (unless (eql count yeah-touch--permission-state)
      (setq yeah-touch--permission-state count)
      (yeah-touch--refresh-tool-bar))))

(defun yeah-touch--menu-window ()
  "Return the live window showing the menu buffer, or nil."
  (when-let* ((buffer (get-buffer "*Yeah меню*")))
    (get-buffer-window buffer)))

(defun yeah-touch--menu-close ()
  "Close the menu: delete its bottom window, leave the origin screen.
The menu is a side window, not a recursive edit, so the close is a
plain window delete -- the same road the composer's own cross
answers on the phone.  The window that opened the menu keeps its
buffer and its place."
  (interactive)
  (if (and (boundp 'yeah-layout-compact-mode) yeah-layout-compact-mode
           (fboundp 'yeah-layout-sheet-window)
           (yeah-layout-sheet-window))
      (yeah-layout-hide-sheet)
    (when-let* ((window (yeah-touch--menu-window)))
      (when (window-live-p window)
        (delete-window window)))))

(defun yeah-touch--menu-run (command target)
  "Run COMMAND on TARGET once the menu has closed.
TARGET is the journal the menu serves; its window takes the
selection so the command acts where the person looks.  A menu with
no target runs the command in the screen the close left selected."
  (when (and target (buffer-live-p target))
    (when-let* ((window (get-buffer-window target)))
      (when (window-live-p window)
        (select-window window))))
  (if (and target (buffer-live-p target))
      (with-current-buffer target (call-interactively command))
    (call-interactively command)))

(defun yeah-touch--menu-show (buffer)
  "Show the menu BUFFER as the one sheet of the compact layout.
The menu is a band as wide as the frame, above the dock -- never a
column beside the composer -- and one slot serves every menu.  A
page that cannot spare the sheet's room loses its place, and the
close brings it back.  Without the compact mode the road stays the
bottom side window it always was."
  (if (and (boundp 'yeah-layout-compact-mode) yeah-layout-compact-mode
           (fboundp 'yeah-layout-show-sheet))
      (yeah-layout-show-sheet buffer t)
    (let ((window (yeah-touch--menu-window)))
      (if (window-live-p window)
          (set-window-buffer window buffer)
        (setq window
              (display-buffer
               buffer
               '(display-buffer-in-side-window
                 (side . bottom) (slot . 1)
                 (window-height . 12)))))
      (when (window-live-p window)
        (select-window window))
      buffer)))

(defun yeah-touch--command-menu-open (title groups &optional target)
  "Open TITLE as a tappable menu whose buttons run GROUPS.
GROUPS is an alist of section titles to alists of labels to
commands.  TARGET, when live, receives the chosen command -- the
menu must not leave a journal command running in the menu buffer.
The menu is a scratch side window below the screen that opened it,
never a replacement of that screen; its single header cross closes
it.  No recursive edit: the close is a plain window delete, the
road the composer's cross already answers on the phone (the owner
walk of 2026-12-29 found the recursive menu's close buttons dead)."
  (let ((buffer (get-buffer-create "*Yeah меню*")))
    (with-current-buffer buffer
      (let ((inhibit-read-only t))
        (setq buffer-read-only nil)
        (erase-buffer)
        (insert (concat title ":\n\n"))
        (pcase-dolist (`(,section . ,commands) groups)
          (insert (propertize (concat section "\n")
                              'face '(:weight bold) 'read-only t))
          (dolist (entry commands)
            (let* ((tail (cdr entry))
                   (descriptor (and (consp tail)
                                    (commandp (car tail))
                                    (symbolp (cadr tail))
                                    (null (cddr tail))))
                   (label (car entry))
                   (command (if descriptor (car tail) tail))
                   (action (and descriptor (cadr tail)))
                   (shown (if action
                              (yeah-actions-label
                               action label 'yeah-actions-icon nil)
                            label)))
              (yeah-touch--insert-button
               (concat "  " shown "  ")
               'face '(:height 1.2 :box (:line-width 1 :color "#3D3D6B"))
               'mouse-face 'highlight
               'action (lambda (_button)
                         (yeah-touch--menu-close)
                         (yeah-touch--menu-run command target))))
            (insert " "))
          (insert "\n\n"))
        (insert (propertize (yeah-tr "No typing needed -- tap an action.")
                            'face 'shadow))
        (goto-char (point-min))
        (setq buffer-read-only t))
      ;; The single cross is the whole close: no word beside it, and
      ;; it deletes the menu window rather than ending a recursive
      ;; edit (the owner's law of 2026-12-29).
      (setq-local header-line-format
                  (yeah-touch--close-button #'yeah-touch--menu-close nil 5)))
    (yeah-touch--menu-show buffer)))

(defun yeah-touch--global-menu-open ()
  "Open the tappable menu of the app-level commands."
  (interactive)
  (yeah-touch--command-menu-open
   (yeah-tr "Menu")
   (list (cons (yeah-tr "Screens")
               (list (list (yeah-tr "Home") 'yeah-splash-show 'home)
                     (list (yeah-tr "Agent") 'yeah-mobile-agent-command 'agent)
                     (list (yeah-tr "Sessions") 'yeah-sidebar-toggle 'sessions)
                     (list (yeah-tr "New session")
                           'yeah-mobile-new-session-command 'new-session)))
         (cons (yeah-tr "Other")
               (list (list (yeah-tr "Settings") 'yeah-settings-open 'settings)
                     (list (yeah-tr "Messages") 'view-echo-area-messages 'logs)
                     (list (yeah-tr "Diagnostics") 'yeah-doctor-ui-open 'diagnostics)
                     (list (yeah-tr "Model") 'yeah-mobile-model-picker 'model)
                     (list (yeah-tr "Restart agent")
                           'yeah-mobile-restart-agent 'restart)
                     (list (yeah-tr "UI report")
                           'yeah-mobile-ui-report-command 'diagnostics)
                     (list (yeah-tr "Backup") 'yeah-splash--backup-open 'backup))))
   nil))

(defun yeah-mobile-ui-report-command ()
  "Write the live UI's display and font diagnostics for the service."
  (interactive)
  (require 'yeah-selftest)
  (call-interactively #'yeah-selftest-write-ui-diagnostics))

(defun yeah-mobile-menu-command ()
  "Open the tappable menu of the current toolbar context.
A journal or its composer gets the journal menu; every other
screen gets the app menu.  Neither road goes through the port's
keyboard-facing context menu, which is the wrong shape for a tap."
  (interactive)
  (if (or (derived-mode-p 'yeah-journal-mode)
          (derived-mode-p 'yeah-compose-mode))
      (yeah-touch--journal-menu-open)
    (yeah-touch--global-menu-open)))

(defun yeah-mobile-new-session-command ()
  "Open a fresh session in the project of the journal on screen.
The journal menu's «Новая сессия»: the project comes from the
session the journal reads, so a new session lands beside the old
ones of the same project.  The profile question and the composer
ride the same road the sidebar's new-session button takes."
  (interactive)
  (require 'yeah-product nil t)
  (unless (fboundp 'yeah-product-open)
    (user-error "No session opener is available"))
  (let* ((journal (yeah-mobile--journal-buffer))
         (project (and (buffer-live-p journal)
                       (with-current-buffer journal
                         (and (fboundp 'yeah-journal-current-session)
                              (plist-get (yeah-journal-current-session)
                                         :project)))))
         (root (or (and (stringp project)
                        (not (string-empty-p project))
                        project)
                   (yeah-product-project-root))))
    (yeah-product-open root nil nil nil nil nil
                       (and (fboundp 'yeah-product--choose-profile)
                            (yeah-product--choose-profile))
                       nil t)))

(defvar yeah-mobile--notify-turn-end-enabled t
  "When non-nil, a completed turn posts a system notification.")

(defun yeah-mobile--notify-turn-end (session type fields id)
  "Post a system notification when a whole turn completes.
An observer of `yeah-events-write-functions': the walk of the agent
continues with the screen off, and the person deserves a tap that
the answer has arrived."
  (when (and yeah-mobile--notify-turn-end-enabled
             (equal type "turn-end")
             (fboundp 'android-notifications-notify))
    (android-notifications-notify
     :title "Yeah Mobile"
     (yeah-tr "The answer is ready — the turn is done.")
     :urgency 'normal)))

(defun yeah-touch--header-button (label command &optional face)
  "Return the header-line segment LABEL that runs COMMAND on a tap.
FACE, when given, dresses this one button -- the blink of the
waiting question paints it quiet and bright without a second timer.
The mouse face is a fresh specification per button: Emacs extends a
mouse-face highlight over the whole contiguous run of equal values,
so three buttons concatenated with \='highlight' lit as one strip
(the complaint of 2026-12-30), and the person read them as one
button."
  (let ((text (concat " " label " ")))
    ;; A glyph the provider dressed carries its own :family; adding the
    ;; button face must not overwrite it, or the port boxes the glyph.
    (add-face-text-property 0 (length text)
                            (or face 'yeah-touch-button) t text)
    (propertize text
                'mouse-face (yeah-touch--mouse-face)
                'keymap (yeah-touch--close-keymap command))))

(defun yeah-touch--header-action-button (action label command
                                                &optional face compact)
  "Return a header button for ACTION with LABEL and COMMAND.
ACTION names an entry of `yeah-actions': the icon is the semantic
prefix of LABEL where the bundled font is ready, and the compact form
keeps the icon alone with LABEL as its help text.  FACE styles the
stage; the icon keeps its provider face because `yeah-touch--header-button'
adds the button face without replacing it."
  (yeah-touch--header-button
   (yeah-actions-label action label 'yeah-actions-icon
                       (or compact (yeah-actions-compact-p)))
   command face))

(defun yeah-touch--drag-stayed (event)
  "Return non-nil when the drag EVENT ended in the header line.
A stylus tap slides between press and release, and the port
delivers the slide as a drag; a scroll that only began on a button
leaves the strip.  The release names which one it was -- the walk
of 2026-12-26 tapped Send and Close with the pen and nothing
happened, because a slide past the click fuzz never arrives as a
clean click."
  (and (consp (event-end event))
       (eq (posn-area (event-end event)) 'header-line)))

(defun yeah-touch--release (command)
  "Return a command that runs COMMAND when a drag EVENT stayed.
The guarded drag road of a header button: a stylus tap whose nib
slid fires here, and a swipe that began on the button but left the
header line runs nothing.  The press stays unbound -- a press
fires before the port can see the drag (the walk of 2026-12-23) --
and the release answers only when it stayed."
  (lambda (event)
    (interactive "e")
    (when (yeah-touch--drag-stayed event)
      (funcall command))))

(defvar yeah-touch--header-fuzz 12
  "Pixels a finger may slide on a header button and still be a tap.
The header line is thin and a stylus nib slides; a movement larger
than this is a drag, not a press (the walk of 2026-12-26).")

(defvar yeah-touch--header-press nil
  "The header button press waiting for its release, or nil.
A list (ID POSN WINDOW COMMAND): the touch identifier, the starting
position, the window, and the command the button's mouse road runs.")

(defun yeah-touch--header-command (posn)
  "Return the header button command at POSN, or nil.
The keymap text property of the button string is the one road of
every header button; the mouse-1 binding names the command, so the
touch road and the mouse road cannot drift apart."
  (and (consp posn)
       (eq (posn-area posn) 'header-line)
       (let ((command (key-binding [header-line mouse-1] t nil posn)))
         (and (commandp command) command))))

(defun yeah-touch--header-press (event)
  "Remember a touch press on a header button until its release.
EVENT is a `touchscreen-begin' event on the header line.  The press
never runs the button: the command answers when `touchscreen-end'
arrives on the same button and within `yeah-touch--header-fuzz', so
a swipe that starts on a button does not press it (the guarded
release of the mouse road, restated for the raw touch events)."
  (interactive "e")
  (let* ((id (caadr event))
         (posn (cdadr event))
         (window (posn-window posn))
         (command (yeah-touch--header-command posn)))
    (setq yeah-touch--header-press
          (and command
               (windowp window)
               (list id posn window command)))))

(defun yeah-touch--header-release (event)
  "Run the pressed header button when EVENT is its tap.
EVENT is a `touchscreen-end' event.  The press recorded by
`yeah-touch--header-press' answers only when the identifier matches,
the gesture was not cancelled, the release sits on the same button
command and the finger moved no more than
`yeah-touch--header-fuzz' between the two positions."
  (interactive "e")
  (let* ((state yeah-touch--header-press)
         (id (caadr event))
         (posn (cdadr event))
         (canceled (caddr event))
         (command (yeah-touch--header-command posn)))
    (setq yeah-touch--header-press nil)
    (when (and state
               (eq id (nth 0 state))
               (not canceled)
               (eq command (nth 3 state)))
      (let ((start (nth 1 state))
            (window (nth 2 state)))
        (when (and (consp start)
                   (<= (abs (- (car (posn-x-y posn))
                               (car (posn-x-y start))))
                       yeah-touch--header-fuzz)
                   (<= (abs (- (cdr (posn-x-y posn))
                               (cdr (posn-x-y start))))
                       yeah-touch--header-fuzz))
          (when (window-live-p window)
            (select-window window))
          (call-interactively (nth 3 state)))))))

(defun yeah-touch--mouse-face ()
  "Return a fresh mouse-face specification for one touch button.
Two adjacent buttons share no `eq' face value, so Emacs draws two
highlights instead of one run; `(:inherit highlight)' merges the
standard highlight face unchanged."
  (list :inherit 'highlight))

(defun yeah-touch--close-keymap (command)
  "Return the keymap of a header button answering every pointer.
The stylus answers mouse-3, the finger answers mouse-1 -- one
pointer that answers one button only is a button half the phone
cannot press (the walk of 2026-12-21).  Both answer on the release:
a press fires before the port can see a drag, and a swipe that
began on the button must not run the button (the walk of
2026-12-23).  The drag answers too, guarded: the pen tap slides,
and a release past the click fuzz arrives as a `drag-mouse-*' the
clean bindings never saw (the walk of 2026-12-26)."
  (let ((map (make-sparse-keymap))
        (drag (yeah-touch--release command)))
    ;; The press answers with a no-op, never with the action: the
    ;; touch road reads the press at the touch begin to choose the
    ;; road of a tap, and an unbound press makes it read the tap as
    ;; plain text -- the slide of a tap becomes a scroll and no click
    ;; is born at all (the walk of 2026-12-27: the pen tapped Send
    ;; three times, and only the tap that landed still answered).  A
    ;; press that runs nothing keeps the walk of 2026-12-23 whole,
    ;; and the guarded release answers only when it stayed.
    (define-key map [header-line mouse-1] command)
    (define-key map [header-line mouse-3] command)
    (define-key map [header-line down-mouse-1] #'ignore)
    (define-key map [header-line down-mouse-3] #'ignore)
    (define-key map [header-line drag-mouse-1] drag)
    (define-key map [header-line drag-mouse-3] drag)
    ;; The raw touch events of the port (Emacs 30/31: touchscreen-begin,
    ;; touchscreen-update, touchscreen-end) answer the same press and
    ;; release road directly.  A real key binding in the button's own
    ;; keymap wins over the function-key-map translation, so the touch
    ;; never depends on the translated mouse event reaching the header
    ;; keymap (the complaint of 2026-12-30: the doctor's Refresh/Tests/
    ;; Font, Back and the cross dead on the phone, while the stylus lit
    ;; them).  The mouse road above stays for a real mouse.
    (define-key map [header-line touchscreen-begin] #'yeah-touch--header-press)
    (define-key map [header-line touchscreen-end] #'yeah-touch--header-release)
    map))

(defun yeah-touch--window-closable-p (&optional window)
  "Return non-nil when WINDOW can be closed without leaving a sidebar alone.
Only a real window deletion counts: `window-deletable-p' must answer
`t', not `frame' or `tab', and at least one non-side window must
remain on the frame.  A last window, or a main window whose only
companion is a sidebar, is not closable."
  (let* ((window (or window (selected-window)))
         (frame (and (window-live-p window) (window-frame window)))
         (remaining (and frame (delq window (window-list frame nil)))))
    (and frame
         (not (eq window (minibuffer-window frame)))
         (eq (window-deletable-p window) t)
         (cl-some (lambda (candidate)
                    (not (window-parameter candidate 'window-side)))
                  remaining))))

(defun yeah-touch--close-window (window)
  "Delete WINDOW when it is genuinely closable; return non-nil on success."
  (cond
   ;; A window of the compact sheet closes by the sheet's own road:
   ;; the band is deleted, a page that the sheet took comes back.
   ;; The road answers before the closable question, because a sheet
   ;; that took the page's place is the one window whose deletion
   ;; would leave no plain window -- and closing it is exactly what
   ;; the person asked for.
   ((and (window-live-p window)
         (window-parameter window 'yeah-layout-sheet)
         (fboundp 'yeah-layout-hide-sheet))
    (yeah-layout-hide-sheet))
   ((and (window-live-p window)
         (yeah-touch--window-closable-p window))
    (delete-window window)
    t)))

(defun yeah-touch--close-window-at-event (event)
  "Delete the exact window whose header carried the close EVENT."
  (interactive "e")
  (yeah-touch--close-window (posn-window (event-start event))))

(defun yeah-touch--close-screen ()
  "Close the current screen only when it is a real closable window.
Navigation to the launch board is not a window close: the journal
and splash carry no close button, the composer closes its side
window, and a menu closes its recursive edit."
  (interactive)
  (cond
   ((derived-mode-p 'yeah-compose-mode)
    (yeah-compose-cancel))
   (yeah-touch--menu-editing
    (exit-recursive-edit))
   (t
    (yeah-touch--close-window (selected-window)))))

(defun yeah-touch--button (label command &optional help)
  "Return LABEL as one tappable button running COMMAND.
The label rides with a space on each side inside the propertized
text: the tap target is the whole stage, not the glyph alone --
the walk of 2026-12-24 saw the bare ✕ highlight and refuse the
tap, because a release that drifted a hair off a one-column glyph
landed on the unpropertized space beside it."
  (let ((text (concat " " label " ")))
    (add-face-text-property 0 (length text) 'yeah-touch-button t text)
    (propertize text
                'mouse-face (yeah-touch--mouse-face)
                'help-echo (or help label)
                'keymap (yeah-touch--close-keymap command))))

(defun yeah-touch--pressable (label command &optional face &rest properties)
  "Return a body button string labelled LABEL running COMMAND.
This is the body analogue of `yeah-faces-pressable' with the one
difference the Android port needs: its stage face is appended to the
label instead of replacing the face of a semantic icon embedded in
LABEL.  PROPERTIES are carried on the whole stage, as in the kernel
helper."
  (let* ((plain (substring-no-properties label))
         (text (concat "    " label "    "))
         (map (yeah-touch--press-keymap command)))
    (add-face-text-property 0 (length text)
                            (or face 'yeah-faces-press) t text)
    (apply #'propertize text
           'mouse-face 'highlight
           'help-echo (format "%s -- click, tap or RET" plain)
           'keymap map
           properties)))

(defun yeah-touch--right-align-space (columns)
  "Return the space that ends COLUMNS short of the right edge.
What follows the space sits at the right border of the header
line -- the touch road to a button the keyboard never reaches."
  (propertize " " 'display `((space :align-to (- right ,columns)))))

(defun yeah-touch--close-button (&optional command label columns)
  "Return the right-aligned close segment of a window's header line.
LABEL defaults to the build's close label (`yeah-touch--close-label':
the registry's `close' glyph where the font is ready, then U+00D7 on
Android and ✕ elsewhere); COMMAND defaults to closing the
screen the way `yeah-touch--close-screen' closes it; COLUMNS defaults
to 5 -- the room the padded button keeps from the right border.  The
touch interface closes each screen from itself, not from a keyboard."
  (concat
   (yeah-touch--right-align-space (or columns 5))
   (yeah-touch--button (or label (yeah-touch--close-label))
                       (or command #'yeah-touch--close-screen)
                       (yeah-tr "Close the screen"))))

(defun yeah-touch--verb-icon (kind)
  "Return the decoration glyph the registry offers for the verb KIND.
The header verbs — the refresh of the session surfaces, the close of
every touch screen — ask the central registry of `yeah-faces' and
paint its answer in the face of a pressed thing, so the glyph of a
verb adjusts in one place and no surface names it.  The whole policy
of decoration stays with the kernel: `yeah-icons', the display, the
fonts and the Android readiness all have to agree, and nil means the
word stands alone.  The word never rides alone *because* of the icon:
the icon decorates the label beside it (the law of wave i274).  No
`nf-' literal appears here — the call reads a kind, not a glyph."
  (yeah-faces-icon kind 'yeah-actions-icon))

(defun yeah-touch--close-label ()
  "Return the label of a close button for this build.
The Android system font carries no glyph for U+2715, and the port
drew the glyphless box with the hex code -- the walk of 2026-12-24
read the wrapped digits «27/15» as truncated text.  U+00D7 is
Latin-1: every font the build ships covers it.  The build comes
from `yeah-faces--android-build-p' -- a function, not an inline
`featurep', so a check can stub it the way the icons policy lets a
check stub it.

The registry of the kernel has the last word: when
`yeah-faces-icon' answers for the `close' kind -- the codicon mark
the decoration font carries, gated by `yeah-icons', the display and
the font-readiness of `auto' -- that glyph is the whole label: one
close mark, never a glyph plus the fallback cross.  The glyph comes
through the registry alone: this file names no `nf-' literal, so the
icon of the verb adjusts in one place.  A fontless build -- the
batch, or a phone that never received the family -- answers nil and
the plain cross is the label."
  (let ((glyph (yeah-faces-icon 'close 'yeah-actions-icon)))
    ;; One mark, never two: the registry glyph replaces the readable
    ;; cross when the display carries the decoration font; the cross is
    ;; the fallback of the fontless screen.
    (or glyph
        (if (yeah-faces--android-build-p) "×" "✕"))))

(defun yeah-touch--new-label ()
  "Return the label of the new-session header button for this build.
The semantic action registry supplies the plus; a fontless display
falls back to the plain word rather than a geometric glyph the
system font cannot draw."
  (yeah-actions-label 'new-session (yeah-tr "New")))

(defcustom yeah-touch-composer-always t
  "When non-nil, the input of an active session is never a hunt.
The journal of the session shows with the composer below it, on
every open and every refresh; the ✕ of the composer clears the
draft, and the window returns on the next journal display.  The
person asked for minimum taps: the input is the one window the
agent always needs (the walk of 2026-12-22)."
  :type 'boolean
  :group 'yeah-touch)

(defvar yeah-touch--composer-restoring nil
  "Non-nil while the composer window is being restored.
Restoring the composer changes windows, and the restore must not
answer itself.")

(defvar yeah-touch--winner-gesture nil
  "The tool of the gesture that already took its winner step.
One horizontal swipe walks one screen of the history: a drag that
called winner per column jumped a dozen layouts at once and read
as buffers changing on their own (the walk of 2026-12-22).")

(defcustom yeah-touch-edge-zone 96
  "The width of the screen edge that owns the history gesture.
A horizontal drag that begins within this many pixels of the left
or the right screen edge walks the screen history once: the left
edge is the road the Android back gesture promises, the right edge
goes forward.  A drag that begins in the body of the screen scrolls
the window and never turns the page (the walk of 2026-12-23: a
swipe across the middle of the transcript, even a vertical one with
a drift, jumped the window layout and read as a buffer changing on
its own)."
  :type 'natnum
  :group 'yeah-touch)

(defun yeah-touch--tool-start-frame-x ()
  "Return the frame-relative X where the tracked touch began, or nil.
The initial position rides in the tool's fourth field as a position
list; the frame coordinate is the one the screen edge lives in."
  (when-let* ((tool (and (boundp 'touch-screen-current-tool)
                         (listp touch-screen-current-tool)
                         touch-screen-current-tool))
              (start (nth 4 tool)))
    (if (fboundp 'touch-screen-relative-xy)
        (car (touch-screen-relative-xy start 'frame))
      (car (posn-x-y start)))))

(defun yeah-touch--edge-history-or-scroll (origin &optional arg set-margin)
  "Dispatch a horizontal scroll through the screen's edge zones.
ORIGIN is the standard scroll command the port called -- `scroll-left'
or `scroll-right'.  A gesture that began inside an edge zone walks
the screen history once -- the left edge back, the right edge
forward -- and a gesture from the body of the screen keeps the
standard scroll: the centre of the screen never turns the page, it
only scrolls (the walk of 2026-12-23)."
  (let ((x (yeah-touch--tool-start-frame-x))
        (width (frame-pixel-width)))
    (cond
     ((and x width (<= x yeah-touch-edge-zone))
      (yeah-touch--winner-step #'winner-undo))
     ((and x width (>= x (- width yeah-touch-edge-zone)))
      (yeah-touch--winner-step #'winner-redo))
     (t (funcall origin arg set-margin)))))

(defun yeah-touch--install-edge-history ()
  "Put the edge history on the port's hscroll road, once.
The advice wraps the standard commands, so the body of the screen
keeps the scrolling the port meant; the redefinition the previous
walk installed answered every centre swipe with a window layout
from the history, and the person read it as a buffer switch."
  (advice-add 'scroll-left :around
              (lambda (origin &optional arg set-margin)
                (yeah-touch--edge-history-or-scroll origin arg set-margin)))
  (advice-add 'scroll-right :around
              (lambda (origin &optional arg set-margin)
                (yeah-touch--edge-history-or-scroll origin arg set-margin)))
  (add-hook 'post-command-hook #'yeah-touch--winner-post-command))

(defun yeah-touch--winner-post-command ()
  "Forget an open winner sequence when another command intervenes.
`winner-redo' cancels the undo sequence only as the very next
command: an intervening scroll or tap can move the winner ring, and
the redo would then restore the wrong configuration.  The events of
the edge gesture that stepped the history keep the state."
  (unless (or (memq this-command '(yeah-touch--winner-back
                                   yeah-touch--winner-forward))
              (and (eq this-command 'touch-screen-scroll)
                   (boundp 'touch-screen-current-tool)
                   (eq touch-screen-current-tool yeah-touch--winner-gesture)))
    (setq yeah-touch--winner-last nil)))

(defun yeah-touch--winner-step (command)
  "Run COMMAND once per gesture, and name an empty history honestly.
The step answers one screen of the history per gesture -- the
history follows the swipe, not every column of it (the walk of
2026-12-22) -- and a history with no recorded configuration says
so instead of erroring inside a touch handler, where an error is a
loop (the walk of 2026-12-21).  The vertical gate the old road
carried is gone with the centre override: only an edge-started
drag reaches this step at all, and the edge is the deliberate
road."
  (let ((tool (and (boundp 'touch-screen-current-tool)
                   touch-screen-current-tool)))
    (when (and (listp tool)
               (not (eq tool yeah-touch--winner-gesture)))
      (setq yeah-touch--winner-gesture tool)
      (condition-case nil
          (progn
            (yeah-touch--winner-call command)
            (setq yeah-touch--winner-last
                  (if (eq command #'winner-undo) 'undo 'redo)))
        (error nil)))))

(defun yeah-touch--ensure-composer (buffer &optional _select)
  "Ensure the composer of the journal BUFFER rides below it.
The input of an active session is the one window the agent always
needs; when `yeah-touch-composer-always' stands and no composer
window lives on this frame, the current session's composer opens
in the narrow bottom window of the layout.  The restore answers
nothing when the setting stands down or the buffer is not a
journal of a session.  SELECT is ignored: an advice after
`yeah-layout-show' must accept the two-argument road it wraps, and
the journal already owns the selection."
  (when (and yeah-touch-composer-always
             (not yeah-touch--composer-restoring)
             (buffer-live-p buffer))
    (with-current-buffer buffer
      (when (and (derived-mode-p 'yeah-journal-mode)
                 ;; The attached placement names its control in the
                 ;; buffer; the service placement names it by mode --
                 ;; the driver of the service-ui journal is the road
                 ;; to the child, and the composer's send rides it.
                 (or (and (boundp 'yeah-product--control)
                          yeah-product--control)
                     (derived-mode-p 'yeah-service-ui-mode))
                 (not (cl-some
                       (lambda (window)
                         (and (window-live-p window)
                              (with-current-buffer (window-buffer window)
                                (derived-mode-p 'yeah-compose-mode))))
                       (window-list))))
        (let ((yeah-touch--composer-restoring t))
          (condition-case nil
              (yeah-journal-ask-command)
            (error nil)))))))

(defun yeah-touch--agent-strip ()
  "Return the journal strip for the current run.
The session list already has its toolbar button, so the strip does
not duplicate it.  Stop stays only while this journal's run is
live; «Написать» and menu are the journal's own verbs."
  (let ((stop (when (yeah-touch--context-live-p)
                (list (cons (yeah-tr "Stop") 'yeah-journal-cancel-command)))))
    (append
     (list (cons (yeah-tr "Write") 'yeah-mobile-input-command))
     stop
     (list (cons (yeah-tr "Menu") 'yeah-touch--journal-menu-open)))))

(defun yeah-touch--header-strip ()
  "Return the strip of the current window: what THIS window needs.
The journal window carries «Написать», Меню and (while live) Стоп; a
foreign window carries none.  The journal root carries no close X:
it is the last window, not a closable overlay.  Surfaces that build
their own header -- the splash, the settings, the sidebar, the
composer -- override the default and are never seen here."
  ;; The strip runs inside redisplay: an error here is an error loop,
  ;; and the error bell of the walk of 2026-12-21 was exactly that
  ;; loop.  A broken strip renders as no strip, never as a hang.
  (condition-case nil
      (if (and (memq (window-system) '(nil android))
               (derived-mode-p 'yeah-journal-mode))
          (let ((buttons
                 (append
                  (when-let* ((journal (and (fboundp 'yeah-mobile--journal-buffer)
                                            (yeah-mobile--journal-buffer))))
                    (list (list 'model
                                (or (and (fboundp 'yeah-mobile--current-model)
                                         (condition-case nil
                                             (yeah-mobile--current-model journal)
                                           (error nil)))
                                    (yeah-tr "Model"))
                                #'yeah-mobile-model-picker)))
                  (list
                   (list 'write (yeah-tr "Write")
                         #'yeah-mobile-input-command)
                   (when (yeah-touch--context-live-p)
                     (list 'stop (yeah-tr "Stop")
                           #'yeah-journal-cancel-command))
                   ;; The raw record page of the row the finger tapped:
                   ;; the page opens in a window of its own and the
                   ;; journal keeps the screen (the request of
                   ;; 2026-12-31).
                   (list 'record (yeah-tr "Record")
                         #'yeah-journal-details-open-at-point)
                   (list 'menu (yeah-tr "Menu")
                         #'yeah-touch--journal-menu-open)))))
            (concat
             (when (> (yeah-touch--permission-count) 0)
               (concat (yeah-touch--permission-button) " "))
             (mapconcat
              (lambda (pair)
                (yeah-touch--header-action-button
                 (nth 0 pair) (nth 1 pair) (nth 2 pair)))
              (delq nil buttons)
              " ")))
        "")
    (error "")))

(defun yeah-touch--permission-button ()
  "Return the strip's permission button.
The label blinks while a question waits: the kernel's blink phase
paints the button bright and quiet -- the kernel's blink tick
already asks every journal to redraw its lines, so the strip pays
no second timer of its own (PLAN §18 T4.7).  The tap walks the road
the queue names: one question takes the view, more than one opens
the list the person picks from."
  (let ((label (yeah-touch--permission-label)))
    (yeah-touch--header-action-button
     'permission
     label
     (if (> (yeah-touch--permission-count) 1)
         #'yeah-approval-ui-pick
       #'yeah-approval-ui-raise)
     (if (and (boundp 'yeah-approval-ui--blink) yeah-approval-ui--blink)
         'yeah-touch-button
       '(:inherit yeah-touch-button :foreground "grey50")))))

(defconst yeah-touch--qwerty-cyrillic
  '((?й . "q") (?ц . "w") (?у . "e") (?к . "r") (?е . "t") (?н . "y")
    (?г . "u") (?ш . "i") (?щ . "o") (?з . "p")
    (?ф . "a") (?ы . "s") (?в . "d") (?а . "f") (?п . "g") (?р . "h")
    (?о . "j") (?л . "k") (?д . "l")
    (?я . "z") (?ч . "x") (?с . "c") (?м . "v") (?и . "b") (?т . "n")
    (?ь . "m") (?х . "[") (?ъ . "]") (?э . "'") (?б . ",") (?ю . ".")
    (?ё . "`"))
  "The ЙЦУКЕН key and the Latin key of the same physical position.
The letter rides the layout; the chord must ride the position.
With the Russian layout of Samsung the key that draws C commits
«с», and C-с binds to nothing -- every Ctrl chord dies (the walk
of 2026-12-21, wave i206).")

(defconst yeah-touch--chord-prefixes
  '("C-" "M-" "C-M-" "A-" "C-A-" "s-" "H-")
  "The modifier prefixes the chord translation covers.
Shift is absent on purpose: the shift of a Cyrillic layout lives
inside the letter itself (С), and the shifted chords have no
mobile bindings.")

(defun yeah-touch--install-chord-translation ()
  "Translate Cyrillic modifier chords to their Latin positions.
The on-screen modifiers (modifier-bar) and the physical Ctrl both
attach to the letter the layout drew, so under the Russian layout
the same finger runs C-с and binds nothing.  `input-decode-map'
rewrites the event before the key lookup -- the same road the
modifier bar itself takes -- and only a chord passes through: a
plain «с» carries no modifier bits and stays text."
  (dolist (pair yeah-touch--qwerty-cyrillic)
    (dolist (prefix yeah-touch--chord-prefixes)
      (define-key input-decode-map
                  (kbd (concat prefix (string (car pair))))
                  (kbd (concat prefix (cdr pair)))))))

;; The port defines the variable in C (src/androidfns.c) with the
;; default t; the defvar here names it off Android -- a variable
;; that is already defined keeps its value.
(defvar android-intercept-control-space t)

(defun yeah-touch--cspc-default ()
  "Hand C-SPC to the system layout switch, always.
The port intercepts C-SPC for set-mark by default; on the phone of
2026-12-27 the key belongs to the system layout switch (Samsung
keyboard).  The mark chord is C-; and C-SPC never starts a selection
on the phone: an old explicit settings line cannot bring set-mark
back, so the policy is applied again after settings.el is loaded."
  (when (and (boundp 'android-intercept-control-space)
             (or (eq window-system 'android)
                 (featurep 'android)))
    (setq android-intercept-control-space nil)))

(defun yeah-touch--install-mark-chord ()
  "Bind the mark chord to C-; directly.
C-SPC rides to the system layout switch now, so a translation of
C-; through C-SPC would chase a key the IME owns (the request of
2026-12-27)."
  (global-set-key (kbd "C-;") #'set-mark-command))

(defun yeah-touch--journal-menu-open ()
  "Open the tappable menu of the journal commands.
The transient menu of the desktop needs a keyboard and a popup the
port struggles with; the phone answers with buttons in a bottom
scratch window that never replaces the journal.  «Спросить» and
«Написать» were the same act on the phone -- both open the composer
-- so one «Написать» carries it, and «Новая сессия» opens a fresh
session of the journal's project (the owner walk of 2026-12-29)."
  (interactive)
  (let ((target (cond
                 ((derived-mode-p 'yeah-journal-mode) (current-buffer))
                 ((derived-mode-p 'yeah-compose-mode)
                  (and (fboundp 'yeah-compose--owner-buffer)
                       (yeah-compose--owner-buffer))))))
    (yeah-touch--command-menu-open
     (yeah-tr "Journal menu")
     (list (cons (yeah-tr "Run")
                 (list (list (yeah-tr "Write")
                             'yeah-journal-open-composer-command 'write)
                       (list (yeah-tr "Model") 'yeah-mobile-model-picker 'model)
                       (list (yeah-tr "Steer") 'yeah-journal-steer-command 'send)
                       (list (yeah-tr "Stop") 'yeah-journal-cancel-command 'stop)
                       (list (yeah-tr "New session")
                             'yeah-mobile-new-session-command 'new-session)
                       (list (yeah-tr "Restart agent")
                             'yeah-mobile-restart-agent 'restart)))
           (cons (yeah-tr "View")
                 (list (list (yeah-tr "Next") 'yeah-journal-goto-next 'forward)
                       (list (yeah-tr "Previous")
                             'yeah-journal-goto-previous 'back)
                       (list (yeah-tr "Refresh") 'yeah-journal-refresh 'refresh)
                       (list (yeah-tr "View mode")
                             'yeah-journal-toggle-view 'diagnostics)
                       (list (yeah-tr "Export") 'yeah-journal-export 'save)
                       (list "Diff" 'yeah-journal-diff 'tests)))
           (cons (yeah-tr "Other")
                 (list (list (yeah-tr "Bury") 'yeah-journal-bury 'close)
                       (list (yeah-tr "Messages")
                             'view-echo-area-messages 'logs)
                       (list (yeah-tr "UI report")
                             'yeah-mobile-ui-report-command 'diagnostics))))
     target)))

(defvar yeah-touch--active nil
  "Non-nil once the touch layer has been activated this session.")

(defun yeah-touch-activate ()
  "Activate the touch layer of the phone, once per session.
Runs at require time and again from `window-setup-hook' and after
a new frame: `window-system' is 'android only once a frame exists,
and an early require must not stay a silently skipped layer -- that
was the no-tool-bar session of v0.32.  The essential steps (the
tool bar map and its mode) run first, and every decoration is
guarded separately: one failing step must not abort the rest -- the
walk of 2026-12-21 lost the whole bar to exactly such an abort, and
nothing on the screen named it."
  (interactive)
  (when (and (eq window-system 'android)
             (not yeah-touch--active))
    (setq yeah-touch--active t)
    (setq yeah-touch--errors nil)
    ;; 1. the tool bar: the custom one-line panel of real Emacs
    ;;    buttons.  The native `tool-bar-mode' never drew its buttons
    ;;    on the port -- three releases of an invisible bar -- so the
    ;;    bar is text now, the thing this port always renders, and it
    ;;    carries every main action plus «Назад» (the screen history).
    ;; The native tool bar returns with the one order that worked
    ;; before v0.37: the map and the position come first, the mode
    ;; turns on last, one redraw follows.  The header strip stays as
    ;; the road of the agent screen; it complements the bar, it does
    ;; not replace it.
    (yeah-touch--safe
     "tool-bar"
     (lambda ()
       (setq-default tool-bar-map (yeah-touch--build-tool-bar-map))
       (add-hook 'yeah-journal-mode-hook #'yeah-touch--set-local-tool-bar)
       (add-hook 'yeah-compose-mode-hook #'yeah-touch--set-local-tool-bar)
       (when (fboundp 'yeah-journal--apply-view)
         (advice-add 'yeah-journal--apply-view :after
                     #'yeah-touch--sync-journal-tool-bar))
       (when (boundp 'tool-bar-position)
         (setopt tool-bar-position 'bottom))
      ;; The bar of the walk of 2026-12-21 stayed invisible with the
      ;; map set and the mode on: the port builds its tool-bar view
      ;; once, and a map that changed afterwards never re-renders.
      ;; One full off-on cycle forces the port to build the view over
      ;; the finished map.
      (tool-bar-mode -1)
      (tool-bar-mode 1)
      (yeah-touch--style-tool-bar)
      (when (frame-live-p (selected-frame))
        (redraw-frame (selected-frame)))))
    (yeah-touch--safe
     "approval-buttons"
     (lambda ()
       (yeah-touch--style-approval-buttons)))
    (yeah-touch--safe
     "header-strip"
     (lambda ()
       (setq-default header-line-format
                     '(:eval (yeah-touch--header-strip)))
       (when (fboundp 'yeah-journal-menu)
         (define-key yeah-journal-mode-map (kbd "?")
                     #'yeah-touch--journal-menu-open))))
    (yeah-touch--safe
     "modifier-bar"
     (lambda () (modifier-bar-mode 1)))
    ;; 2. the screen history: winner-mode, and the horizontal swipes
    ;;    -- the screen history owns the screen edges, and the body
    ;;    of the screen owns the scroll: a drag that starts at the
    ;;    left edge walks the history back, one from the right edge
    ;;    walks it forward, and a drag across the middle scrolls the
    ;;    window the way the port meant -- the override that turned
    ;;    every centre swipe into a history step read as buffers
    ;;    changing on their own (the walk of 2026-12-23)
    (yeah-touch--safe
     "winner"
     (lambda ()
       (winner-mode 1)
       (setq touch-screen-enable-hscroll t)
       (yeah-touch--install-edge-history)))
    ;; The logs views ride the activation: the bar names the command,
    ;; and the file is loaded before the first tap can reach it.  The
    ;; require is soft — a payload that lost the file keeps every
    ;; other button alive (the law of a bar that loses no buttons,
    ;; the walk of 2026-12-21).
    (yeah-touch--safe
     "logs"
     (lambda () (require 'yeah-logs nil t)))
    (yeah-touch--safe
     "journal-details"
     (lambda () (require 'yeah-journal-details nil t)))
    ;; 3. decorations, each guarded separately
    (yeah-touch--safe
     "mode-line"
     (lambda ()
       (when (fboundp 'yeah-look-enable)
         (yeah-look-enable))
       (setopt mode-line-compact t)))
    (yeah-touch--safe
     "events"
     (lambda ()
       (add-hook 'yeah-events-write-functions
                 #'yeah-mobile--notify-turn-end)))
    (yeah-touch--safe
     "pixel-scroll"
     (lambda ()
       (pixel-scroll-precision-mode 1)
       (setq touch-screen-precision-scroll t)
       ;; the page-scroll guard belongs to the road that enables
       ;; precision scrolling: the v0.69 log names the type error of
       ;; a fling longer than the window (the kernel wave i275)
       (yeah-touch--install-page-scroll-guard)))
    (yeah-touch--safe
     "zoom-clamp"
     (lambda ()
       (yeah-touch--install-zoom-clamp)))
    (yeah-touch--safe
     "context-menu"
     (lambda ()
       (context-menu-mode 1)
       (add-hook 'context-menu-functions #'yeah-mobile-context-menu)))
    (yeah-touch--safe
     "delete-selection"
     (lambda () (delete-selection-mode 1)))
    (yeah-touch--safe
     "which-key"
     (lambda () (which-key-mode 1)))
    (yeah-touch--safe
     "profile-asker"
     (lambda ()
       (setq yeah-product-profile-asker #'yeah-touch--choose-profile)))
    (yeah-touch--safe
     "agent-open"
     (lambda ()
       ;; The picker chooses a journal, and the journal is the first
       ;; thing a pick should show.  A fresh session still gets its
       ;; composer from `yeah-product-compose-on-open'; a resumed
       ;; session keeps its transcript instead of hiding it.
       (setq yeah-product-sidebar-on-open nil
             yeah-product-compose-on-open-always nil)))
    (yeah-touch--safe
     "touch-vars"
     (lambda ()
       (setq touch-screen-word-select t
             touch-screen-extend-selection t
             touch-screen-preview-select t
             touch-screen-delay 0.5)
      (when (fboundp 'yeah-layout-show)
        (advice-add 'yeah-layout-show :after
                    #'yeah-touch--ensure-composer))))
    (yeah-touch--safe
     "mark-chord"
     #'yeah-touch--install-mark-chord)
    (yeah-touch--safe
     "chord-translation"
     (lambda ()
       (yeah-touch--install-chord-translation)))
    (yeah-touch--safe
     "cspc-default"
     #'yeah-touch--cspc-default)
    (yeah-touch--safe
     "composer"
     (lambda ()
       (add-hook 'yeah-compose-mode-hook
                 (lambda ()
                   (setq-local text-conversion-style t)
                   (setq-local touch-screen-display-keyboard t)))))
    (yeah-touch--safe
     "journal-key"
     (lambda ()
       (with-eval-after-load 'yeah-journal
         (define-key yeah-journal-mode-map (kbd "C-c C-c")
                     #'yeah-mobile-input-command))))
    (yeah-touch--safe
     "scroll-hints"
     (lambda ()
       ;; The hints ride the activation: the mode is global and a
       ;; positive arg re-asserts it idempotently, so the enablement
       ;; restarts with the layer and with the first frame instead
       ;; of being switched on once at require time.  What kept the
       ;; arrows off on the v0.69 phone was not the old require-time
       ;; guard -- the journal showed it passing -- but a void
       ;; `set-frame-buffer' inside `yeah-scroll' that read itself
       ;; as a refusal of the port.
       (when (and (featurep 'android) (display-graphic-p))
         (yeah-scroll-hints-mode 1))))
    (yeah-touch--safe
     "scrollbar"
     (lambda ()
       ;; The thumb rides the activation the way the hints do: the
       ;; mode is global and a positive arg re-asserts it
       ;; idempotently, so the enablement restarts with the layer
       ;; and with the first frame instead of being switched on
       ;; once at require time.
       (when (and (featurep 'android) (display-graphic-p))
         (yeah-scrollbar-mode 1))))))

(defun yeah-touch--style-tool-bar-after-theme (&optional _theme)
  "Re-assert the brand stage of the tool bar after a theme loads.
A theme load repaints the `tool-bar' face with the theme's own
background, and the white glyphs drown on it again -- the stage is
the one thing between the icons and the plain squares of the
2026-12-21 walk.  The approval answer buttons wear the same stage."
  (when (eq window-system 'android)
    (yeah-touch--style-tool-bar)
    (yeah-touch--style-approval-buttons)))

(add-hook 'enable-theme-functions #'yeah-touch--style-tool-bar-after-theme)

(yeah-touch-activate)
(add-hook 'window-setup-hook #'yeah-touch-activate)
(add-hook 'after-make-frame-functions
          (lambda (_frame) (yeah-touch-activate)))


;;;; The compact layout: the phone turns the kernel mode on

(defun yeah-mobile--sheet-display (buffer alist)
  "The road of transient menus on the phone: the one sheet.
ALIST is transient's action alist and is ignored; the display is the
sheet's own."
  (ignore alist)
  (yeah-layout-show-sheet buffer))

(defvar transient-display-buffer-action)

(with-eval-after-load 'transient
  (setq transient-display-buffer-action
        '(yeah-mobile--sheet-display . nil)))

;; The mode stays off on a desktop Emacs, where nothing loads this
;; file; the phone loads it and holds the narrow-frame roads.
(yeah-layout-compact-mode 1)


(provide 'yeah-touch)
;;; yeah-touch.el ends here
