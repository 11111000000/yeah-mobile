;;; yeah-session-list.el --- browse Yeah sessions -*- lexical-binding: t; -*-

;; Copyright (C) 2026  Petr Kosov
;;
;; Part of Yeah.

;;; Commentary:
;;
;; Sessions are durable text, not disposable chat history.  The list shows
;; what exists and lets the person open one; it deliberately offers no
;; delete or rewrite operation.

;;; Code:

(require 'cl-lib)
(require 'yeah-i18n)
(require 'tabulated-list)
(require 'yeah-faces)
(require 'yeah-layout)
(require 'yeah-mode-line)
(require 'yeah-sessions)
(require 'yeah-touch)

(defgroup yeah-session-list nil
  "Browsing Yeah sessions."
  :group 'yeah)

(defvar-local yeah-session-list--root nil
  "The session data root shown in the current list.")

(defvar-local yeah-session-list--open nil
  "Function called with a selected session id.")

(defvar yeah-session-list--origin nil
  "The buffer the session list was opened over.")

(defun yeah-session-list--time (mtime)
  "Return a readable representation of MTIME.
MTIME is the modification time of a journal as `file-attributes'
reports it: an Emacs time value, not a number.  A number is still
accepted and names seconds since the epoch."
  (if (and mtime (or (numberp mtime) (consp mtime)))
      (format-time-string "%Y-%m-%d %H:%M" mtime t)
    ""))

(defun yeah-session-list--short-title (title)
  "Return the first line of TITLE, at most 40 columns.
A session's name is a line, not a whole prompt."
  (let* ((text (format "%s" (or title "")))
         (first (if (string-match "\\`\\([^\n]*\\)" text)
                    (match-string 1 text)
                  text)))
    (truncate-string-to-width (string-trim first) 40 nil nil "…")))

(defun yeah-session-list--status-face (state)
  "Return the semantic face of a session list STATE."
  (cond
   ((memq state '(running awaiting-approval)) 'yeah-faces-running)
   ((eq state 'completed) 'yeah-faces-success)
   ((memq state '(error unfinished cancelled)) 'yeah-faces-warning)
   (t 'yeah-faces-metadata)))

(defconst yeah-session-list--short-status
  '((running . "running")
    (awaiting-approval . "awaiting")
    (completed . "done")
    (cancelled . "stopped")
    (canceled . "stopped")
    (error . "error")
    (unfinished . "unfinished")
    (idle . "idle")
    (unknown . "unknown"))
  "The printed label of every session state the list knows by name.
The Status column is fourteen columns wide and the decoration icon
rides two of them, so a label longer than twelve columns is a label
the phone truncates (the complaint of 2026-12-28: `awaiting-approval'
read as `awaitin…').  A label is a shortening, never a loss: the
whole word of the state rides the `help-echo' of the cell, and a
state this map does not name prints its whole symbol.  `done' and
`stopped' are not ciphers: `yeah-faces--status-kinds' already reads
`done' as a success state beside `completed', and `stopped' names
the cancelled state in the plain word a phone reader expects; the
hyphenated `awaiting-approval' keeps its readable stem.")

(defun yeah-session-list--status-label (state)
  "Return the label the Status column prints for a session list STATE.
The map `yeah-session-list--short-status' is its one source; a state
the map does not name prints its whole symbol."
  (or (cdr (assq state yeah-session-list--short-status))
      (format "%s" state)))

(defun yeah-session-list--status-icon (state face)
  "Return the decoration icon of a session list STATE in FACE, or nil.
The one road of the sidebar, the same two tables the project already
owns: the pulse map of `yeah-mode-line--state-icons' names the run
states this list prints -- `awaiting-approval' among them -- and the
registry map of `yeah-faces--status-kinds' names the rest.  The list
copies no table and hard-codes no glyph (the request of 2026-12-28:
an icon where the project offers one, beside the word, never
instead of it); a state neither table names -- `unknown' among them
-- reads as text alone, and `yeah-faces-icon' answers nil until the
policy, the fonts and the display all agree."
  (when-let* ((kind (or (cdr (assq state yeah-mode-line--state-icons))
                        (cdr (assq state yeah-faces--status-kinds)))))
    (yeah-faces-icon kind face)))

(defun yeah-session-list--entry (session)
  "Return the tabulated-list entry for SESSION."
  (let* ((state (or (plist-get session :status) 'unknown))
         (state-face (yeah-session-list--status-face state))
         (state-icon (yeah-session-list--status-icon state state-face))
         (state-text (yeah-session-list--status-label state))
         (state-echo
          (concat
           (format "state: %s" state)
           (when (memq state '(running awaiting-approval))
             " -- the journal ends mid-run; the run may be dead - open the session to see"))))
    (list (plist-get session :id)
          (vector (propertize
                   (yeah-session-list--short-title
                    (or (plist-get session :title)
                        (plist-get session :id)))
                   'help-echo (format "%s" (or (plist-get session :title)
                                               (plist-get session :id))))
                   (yeah-session-list--time (plist-get session :mtime))
                   ;; The icon rides ahead of the word inside the
                   ;; cell, the way it rides the sidebar line, and
                   ;; keeps the face its provider gave it: a blanket
                   ;; propertize of the cell would take the
                   ;; decoration family off the glyph.  The column
                   ;; prints the short label of
                   ;; `yeah-session-list--short-status' and the whole
                   ;; word of the state rides the cell's help-echo,
                   ;; so a fourteen-column cell still answers what it
                   ;; means (the complaint of 2026-12-28:
                   ;; `awaitin…' stood for `awaiting-approval').
                   (concat
                    (when state-icon (concat state-icon " "))
                    (propertize
                     state-text
                     'face state-face
                     'help-echo state-echo))
                  ;; The Model and Placement columns are narrower than
                  ;; the identifiers they can hold, so both carry the
                  ;; whole value in their help-echo: a clipped column
                  ;; answers what it says when asked (the same law the
                  ;; Session column follows for its title).
                  (propertize (format "%s" (or (plist-get session :model) "-"))
                              'help-echo (format "%s"
                                                 (or (plist-get session :model) "-")))
                  (propertize (format "%s" (or (plist-get session :placement) "-"))
                              'help-echo (format "%s"
                                                 (or (plist-get session :placement) "-")))))))

(defun yeah-session-list-open-session ()
  "Open the selected session through the list's callback."
  (interactive)
  (unless (derived-mode-p 'yeah-session-list-mode)
    (user-error "Not in a Yeah session list"))
  (let ((id (tabulated-list-get-id)))
    (unless id
      (user-error "No session is selected"))
    (if (functionp yeah-session-list--open)
      (funcall yeah-session-list--open id)
      (user-error "No session opener is configured"))))

(defun yeah-session-list--tap (event)
  "Open the session of the row tapped in EVENT.
A tap answers finger and stylus alike; the list of sessions is a
touch screen, and RET is a key the phone does not carry (the walk
of 2026-12-22).  The tap sets point from the event and walks the
road of RET -- one implementation of the open, two roads in."
  (interactive "e")
  (mouse-set-point event)
  (yeah-session-list-open-session))

(defvar yeah-session-list-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "RET") #'yeah-session-list-open-session)
    (define-key map (kbd "g") #'yeah-session-list-refresh)
    ;; The tap road is shared with the sidebar and the composer: the
    ;; press is a no-op the touch road counts, the clean click answers
    ;; on release, and a drag that left the row runs nothing.
    (set-keymap-parent map
                       (yeah-touch--press-keymap
                        #'yeah-session-list--tap))
    map)
  "Keymap for `yeah-session-list-mode'.")

(defun yeah-session-list--format (sessions)
  "Return the tabulated-list format for SESSIONS.
The Model and Placement columns ride only when a journal of this
project carries them: a column that holds nothing but dashes is a
column that answers no question."
  (let ((base [("Session" 30 t) ("Updated" 18 nil) ("Status" 14 nil)])
        (model (seq-some (lambda (session)
                           (not (string-empty-p
                                 (format "%s" (or (plist-get session :model) "")))))
                         sessions))
        (placement (seq-some (lambda (session)
                               (not (string-empty-p
                                     (format "%s" (or (plist-get session :placement) "")))))
                               sessions)))
    (vconcat base
             (when model [("Model" 20 nil)])
             (when placement [("Placement" 12 nil)]))))

(define-derived-mode yeah-session-list-mode tabulated-list-mode "Yeah-Sessions"
  "List the sessions of one Yeah project."
  (setq-local mode-line-format (yeah-mode-line-plain "sessions"))
  (setq-local tabulated-list-padding 1)
  (yeah-faces-adopt))

(defun yeah-session-list--populate (sessions)
  "Fill the current list buffer with SESSIONS.
The list never keeps the stale shape of the last read: the columns
and the entries are rebuilt, and the empty state names the root it
searched when the project holds no sessions yet."
  (let ((inhibit-read-only t))
    (erase-buffer)
    (setq tabulated-list-format (yeah-session-list--format sessions)
          tabulated-list-entries (mapcar #'yeah-session-list--entry sessions))
    (tabulated-list-init-header)
    (tabulated-list-print t)
    ;; «Новая сессия» is a body button, not a header glyph: the owner
    ;; walk of 2026-12-29 found the plus in the header line out of
    ;; place.  It leads the list, so a person who came to start a
    ;; fresh session sees it before any old one.
    (save-excursion
      (goto-char (point-min))
      (yeah-touch--insert-button
       (yeah-tr "  New session  ")
       'face '(:inherit yeah-touch-button :height 1.2)
       'mouse-face 'highlight
       'action (lambda (_button) (yeah-session-list-new-session)))
      (insert "\n"))
    ;; The tabulated header carries the columns; the verbs ride beside
    ;; them because the phone has no `g' and no `q' (the complaint of
    ;; 2026-12-28 asked *Yeah Sessions* for the same verbs the sidebar
    ;; header already answers).  They re-attach here -- `init-header'
    ;; overwrote the line -- so a refresh does not lose the buttons it
    ;; just served.  The refresh rides its registry icon and the close
    ;; is the cross of every touch screen at the right border -- always
    ;; there, never the word Закрыть.  Creating a session moved to the
    ;; body button above (the owner walk of 2026-12-29).
    (let ((base (if (listp header-line-format)
                    header-line-format
                  (list header-line-format))))
      (setq header-line-format
            (append base
                    (list "  "
                          (yeah-touch--header-button
                           (concat (or (yeah-touch--verb-icon 'refresh) "")
                                   (yeah-tr "Refresh"))
                           #'yeah-session-list-refresh)
                          (yeah-touch--close-button
                           #'yeah-session-list-close nil 5)))))
    (when (null sessions)
      (goto-char (point-max))
      (insert (propertize
               (format "\nNo Yeah sessions under %s -- g refreshes when one exists.\n"
                       (file-truename yeah-session-list--root))
               'face 'yeah-faces-metadata)))))

(defun yeah-session-list-new-session ()
  "Open a new Yeah session in the project of this list.
The first button of the header (the request of 2026-12-29): the
list of old journals is one question, and «start a new one» is the
other.  The road is the sidebar's own — the profile question, then
the composer of the fresh session — taken over the list buffer so
a keyboard caller standing elsewhere still opens the project the
list shows."
  (interactive)
  (if-let* ((buffer (get-buffer "*Yeah Sessions*")))
      (with-current-buffer buffer
        (unless yeah-session-list--root
          (user-error "No Yeah project is under this session list"))
        (require 'yeah-product nil t)
        (if (fboundp 'yeah-product-open)
            (yeah-product-open
             yeah-session-list--root nil nil nil nil nil
             (and (fboundp 'yeah-product--choose-profile)
                  (yeah-product--choose-profile))
             nil t)
          (user-error "No session opener is available")))
    (user-error "No session list is open")))

(defun yeah-session-list-refresh ()
  "Re-read the session index of this list's project.
The empty state promises `g refreshes'; this command is the promise
kept."
  (interactive)
  ;; The tap on the header button reaches this command with the list
  ;; buffer current; a keyboard caller may stand in another buffer,
  ;; and the verb of the list refreshes the list, not the room.
  (when-let* ((buffer (get-buffer "*Yeah Sessions*")))
    (with-current-buffer buffer
      (yeah-session-list--populate
       (yeah-sessions-index yeah-session-list--root)))))

(defun yeah-session-list-close ()
  "Return from the session list to the screen that opened it.
The cross of the header runs this: the origin comes back when the
list was opened over a screen, the window goes away when the list
owns a closable window of its own, and the buffer is buried when
neither road leaves a screen — the cross always answers something
(the owner's law of 2026-12-29: every window's header carries the
cross, and the cross closes that window)."
  (interactive)
  (let ((origin yeah-session-list--origin)
        (self (current-buffer)))
    (if (and (buffer-live-p origin)
             (not (eq origin self)))
        (progn
          (yeah-layout-show origin t)
          (kill-buffer self))
      ;; No origin to return to: the list was the screen.  The cross
      ;; deletes the window when that leaves a screen behind, and
      ;; `bury' steps the buffer aside when the window must stay.
      (or (yeah-touch--close-window (get-buffer-window self))
          (bury-buffer)))))

;;;###autoload
(defun yeah-session-list-open (root &optional on-open)
  "Open the session list for ROOT.
ROOT is the project root: its sessions live under ROOT/sessions.
ON-OPEN is called with the id of a selected session."
  (unless (stringp root)
    (signal 'user-error (list "yeah-session-list-open: ROOT must be a string")))
  (let* ((buffer (get-buffer-create "*Yeah Sessions*"))
         (origin (unless (equal (buffer-name (current-buffer))
                                "*Yeah Sessions*")
                   (current-buffer)))
         (sessions (yeah-sessions-index root)))
    (when origin
      (setq yeah-session-list--origin origin))
    (with-current-buffer buffer
      (yeah-session-list-mode)
      (setq yeah-session-list--root (file-truename (directory-file-name root))
            yeah-session-list--open on-open)
      (yeah-session-list--populate sessions))
    (yeah-layout-show buffer t)
    buffer))

(provide 'yeah-session-list)
;;; yeah-session-list.el ends here
