;;; check-user-paths.el --- the main paths of the phone, tapped -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The walk of 2026-12-21 on the phone found three defects no unit
;; test saw: two «Открыть агента» buttons on one screen, a profile
;; question whose stale read-only view turned every second open of
;; the agent into «Buffer is read-only», and a wizard whose only way
;; home sat below the fold.  This check walks the main paths of the
;; app the way the person does -- by tapping the real buttons of the
;; real screens -- and holds the invariants of a reliable interface:
;; every button carries an action, no screen names two buttons with
;; one label, every screen has a visible road back and is
;; re-enterable, the agent picker opens the chosen journal, and a
;; typed prompt reaches the journal.

;; Exit codes: 0 -- every path walks; 1 -- something does not.

;;; Code:

(require 'cl-lib)
(require 'button)
(require 'winner)
(require 'yeah)
(require 'yeah-doctor-ui)
(require 'yeah-splash)
(require 'yeah-settings)
(require 'yeah-touch)
(require 'yeah-layout)
(require 'yeah-compose)

;; This walk exercises the Russian road of the interface: every tap
;; and label below is the ru catalog's answer.  The default-English
;; road and the switch itself are proven by the language-flow check
;; and the catalog audits; a walk that taps one language proves the
;; roads of that language end to end.
(setq yeah-language 'ru)

(defvar yeah-check--failures nil)

(defun yeah-check--note-true (what value)
  "Note a failure unless VALUE is non-nil."
  (unless value
    (push what yeah-check--failures)))

(defun yeah-check--note-equal (what actual expected)
  "Note a failure unless ACTUAL equals EXPECTED."
  (unless (equal actual expected)
    (push (format "%s: got %S, expected %S" what actual expected)
          yeah-check--failures)))

(defun yeah-check--note-nil (what value)
  "Note a failure unless VALUE is nil."
  (unless (null value)
    (push (format "%s: not nil: %S" what value) yeah-check--failures)))

(defun yeah-check--label-text (raw)
  "Return RAW as the person reads the label.
A body button pads its label and keeps its inner spaces no-break
(`yeah-touch--nobreak-label'), and `string-trim' does not trim
U+00A0 -- so the walk reads the text with the edges trimmed of
either space and the inner no-break spaces read as the plain
spaces the person sees."
  (string-replace
   "\u00A0" " "
   (string-trim raw "[ \t\n\r\u00A0]+" "[ \t\n\r\u00A0]+")))

(defun yeah-check--buttons (buffer)
  "Return ((LABEL . ACTION) ...) of every button in BUFFER.
The splash screens use `insert-button', whose buttons live in
overlays, not in text properties -- the scan reads the overlays."
  (let ((out nil))
    (with-current-buffer buffer
      (dolist (overlay (overlays-in (point-min) (point-max)))
        (when (overlay-get overlay 'button)
          (push (cons (string-trim
                       (yeah-check--label-text
                        (buffer-substring-no-properties
                         (overlay-start overlay) (overlay-end overlay))))
                      (overlay-get overlay 'action))
                out))))
    (nreverse out)))

(defun yeah-check--labels (buffer)
  "Return the button labels of BUFFER."
  (mapcar #'car (yeah-check--buttons buffer)))

(defun yeah-check--note-unique (buffer)
  "Note a failure when BUFFER names two buttons with one label."
  (let ((seen nil))
    (dolist (label (yeah-check--labels buffer))
      (when (member label seen)
        (push (format "%S names two buttons with one label: %S"
                      (buffer-name buffer) label)
              yeah-check--failures))
      (push label seen))))

(defun yeah-check--note-touchable (buffer)
  "Note a failure when a button of BUFFER carries no action."
  (dolist (pair (yeah-check--buttons buffer))
    (unless (functionp (cdr pair))
      (push (format "%S: the button %S has no action"
                    (buffer-name buffer) (car pair))
            yeah-check--failures))))

(defun yeah-check--tap (buffer label-contains)
  "Press the first button of BUFFER whose label contains LABEL-CONTAINS.
An empty pattern presses the first button of the buffer.
Return non-nil when the tap happened."
  (let ((pair (cl-find-if
               (lambda (pair)
                 (string-match-p (regexp-quote label-contains) (car pair)))
               (yeah-check--buttons buffer))))
    (if pair
        (progn (funcall (cdr pair) (get-buffer buffer)) t)
      (push (format "%S: no button matching %S"
                    (buffer-name buffer) label-contains)
            yeah-check--failures)
      nil)))

(defun yeah-check--counts (session type)
  "Return how many records of TYPE the SESSION carries."
  (cl-count-if
   (lambda (record)
     (equal (plist-get record :type) type))
   (yeah-session-records session)))

(defun yeah-check--splash ()
  "Show the dashboard and return the splash buffer."
  (yeah-splash-show)
  (get-buffer "*splash*"))

(defun yeah-check--opens-of (buffer)
  "Return how many «Открыть агента» buttons BUFFER carries."
  (cl-count-if
   (lambda (pair)
     (string-match-p "Открыть агента" (car pair)))
   (yeah-check--buttons buffer)))

(defun yeah-check--tap-second-profile-variant ()
  "Tap the second variant of the profile question."
  (let* ((buffer (get-buffer "*Yeah профиль*"))
         (buttons (and buffer
                       (with-current-buffer buffer
                         (cl-remove-if-not
                          (lambda (overlay)
                            (overlay-get overlay 'button))
                          (overlays-in (point-min) (point-max)))))))
    (when (cdr buttons)
      (funcall (overlay-get (cadr buttons) 'action) (cadr buttons)))))

;;;; the world of the walk: temp homes, then every path

(defvar yeah-mobile-home (make-temp-file "yeah-paths-home-" t))
(defvar yeah-mobile-settings
  (expand-file-name "settings.el" yeah-mobile-home))
(setq yeah-data-home (make-temp-file "yeah-paths-data-" t))
(defvar gptel-api-key nil)
(defvar gptel-backend nil)

;; The bootstrap of the phone defines the setup that «Открыть агента»
;; runs; the batch walk mirrors it, so the tap exercises the real road.
(unless (fboundp 'yeah-mobile--setup)
  (defun yeah-mobile--setup ()
    (unless (file-exists-p yeah-mobile-settings)
      (copy-file (expand-file-name "lib/settings-template.el" yeah-mobile-home)
                 yeah-mobile-settings t)
      (yeah-splash--first-run-settings-hint yeah-mobile-settings))
    (load yeah-mobile-settings nil t)
    (when (stringp gptel-api-key)
      (setq gptel-api-key (string-trim gptel-api-key)))
    (if (yeah-mobile--key-configured-p)
        (yeah-attached)
      (yeah-mobile--first-run-screen))))

;; P1: the fresh splash of a phone without a key.
(let ((splash (yeah-check--splash)))
  (yeah-check--note-unique splash)
  (yeah-check--note-touchable splash)
  (yeah-check--note-equal "fresh splash open buttons"
                          (yeah-check--opens-of splash) 1)
  (yeah-check--note-true "fresh splash has «Настроить ключ»"
                         (member "Настроить ключ" (yeah-check--labels splash))))

;; P2: tap «Настроить ключ» -- the wizard picker with the road home.
(yeah-check--tap (get-buffer "*splash*") "Настроить ключ")
(let ((wizard (get-buffer "*Yeah мастер*")))
  (yeah-check--note-true "the wizard picker did not open" wizard)
  (when wizard
    (yeah-check--note-unique wizard)
    (yeah-check--note-touchable wizard)
    (yeah-check--note-true "the wizard picker has no header road home" (buffer-local-value 'header-line-format wizard))
    (let ((keymap (get-text-property 0 'keymap
                                     (buffer-local-value 'header-line-format wizard))))
      (yeah-check--note-equal "the picker header road"
                              (and keymap (lookup-key keymap [header-line mouse-1]))
                              #'yeah-splash--wizard-return))))

;; P3: tap the first provider -- the form: «Сохранить», «Назад», road.
(yeah-check--tap (get-buffer "*Yeah мастер*") "")
(let ((form (get-buffer "*Yeah мастер*")))
  (yeah-check--note-true "the wizard form has no «Сохранить»"
                         (member "Сохранить" (yeah-check--labels form)))
  (yeah-check--note-nil "the wizard form carries a bottom «Назад» duplicate"
                        (cl-find-if
                         (lambda (pair) (string-match-p "Назад" (car pair)))
                         (yeah-check--buttons form)))
  (yeah-check--note-true "the wizard form has no header road home" (buffer-local-value 'header-line-format form))
  (with-current-buffer form
    (let ((fence (cdr (assoc :key yeah-splash--wizard-fields))))
      (goto-char (car fence))
      (delete-region (car fence) (cdr fence))
      (insert "test-key-123")))
  (yeah-check--tap form "Сохранить"))

;; P4: the wizard wrote and loaded the settings; the splash came back
;; with the key configured and ONE open button.
(yeah-check--note-true "the wizard wrote no settings.el" (file-exists-p yeah-mobile-settings))
(yeah-check--note-true "the wizard left the key unset" (and (stringp gptel-api-key)
                            (not (string-empty-p gptel-api-key))))
(let ((splash (yeah-check--splash)))
  (yeah-check--note-unique splash)
  (yeah-check--note-equal "configured splash open buttons"
                          (yeah-check--opens-of splash) 1))

;; P5-P7: tap «Открыть агента» -- the journal screen; a fresh session
;; starts in its composer, and a resumed session starts in its
;; journal.  Then wizard, back home, open again.
(cl-letf (((symbol-function 'y-or-n-p) (lambda (&rest _) t))
          ((symbol-function 'yeah-product--choose-profile)
           (lambda () "build"))
          ;; the phone shows the chosen journal first.  Batch suppresses
          ;; the ordinary fresh-session composer, so the fresh walk keeps
          ;; the always switch on only for these three opens.
          (yeah-product-sidebar-on-open nil)
          (yeah-product-compose-on-open-always t))
  ;; the strip is the default header line, as the activation sets it:
  ;; `yeah-mode' kills the journal's own local header on open, and the
  ;; default is what survives -- the phone sees the strip, not nothing
  (setq-default header-line-format
                '(:eval (yeah-touch--header-strip)))
  (yeah-check--tap (get-buffer "*splash*") "Открыть агента")
  (let ((composer (yeah-layout-composer-window))
        (main (yeah-layout--main-window))
        (sidebar (get-buffer-window "*Yeah Sidebar*")))
    (yeah-check--note-true "the open left no main window" (window-live-p main))
    (when main
      (yeah-check--note-true "the main window is not the transcript" (with-current-buffer (window-buffer main)
                               (derived-mode-p 'yeah-journal-mode))))
    (yeah-check--note-nil "the fresh open made a side navigation window"
                          sidebar)
    (let ((header (and main
                       (buffer-local-value
                        'header-line-format (window-buffer main)))))
      (yeah-check--note-true "the journal header lost the tool strip"
                             (eq header (default-value
                                          'header-line-format))))
    (yeah-check--note-true "the open left no composer window" (window-live-p composer))
    (yeah-check--note-true "the cursor is not in the input" (eq (selected-window) composer)))
  (yeah-check--tap (get-buffer "*splash*") "Открыть агента")
  (let ((composer (yeah-layout-composer-window)))
    (yeah-check--note-true "the second fresh open left no composer window"
                           (window-live-p composer))
    (yeah-check--note-true
     "the second fresh open left the cursor outside the input"
     (eq (selected-window) composer)))
  (yeah-check--tap (get-buffer "*splash*") "Провайдер и модели")
  (let ((wizard (get-buffer "*Yeah мастер*")))
    (yeah-check--note-true "the wizard did not open from the configured splash" wizard)
    (when wizard
      (let ((keymap (get-text-property 0 'keymap
                                       (buffer-local-value 'header-line-format wizard))))
        (yeah-check--note-equal "the wizard header road"
                                (and keymap
                                     (lookup-key keymap [header-line mouse-1]))
                                #'yeah-splash--wizard-return))))
  (yeah-splash-show)
  (yeah-check--tap (get-buffer "*splash*") "Открыть агента")
  (let ((composer (yeah-layout-composer-window)))
    (yeah-check--note-true "the third fresh open left no composer window"
                           (window-live-p composer))
    (yeah-check--note-true
     "the third fresh open left the cursor outside the input"
     (eq (selected-window) composer)))
  ;; P8: a typed prompt reaches the journal of the session.
  (let* ((project default-directory)
         (session-id (plist-get
                      (car (last (yeah-sessions-index
                                  (yeah-product-session-root project))))
                      :id))
         (session-buffer (yeah-product-open
                          project
                          (lambda (_prompt callback)
                            (funcall callback "the answer"))
                          #'yeah-approval-policy-decision
                          nil nil nil "build" session-id t))
         (session (with-current-buffer session-buffer
                    (yeah-control-session yeah-product--control)))
         (before (yeah-check--counts session "user-message")))
    ;; the resume already opened the input of this session: send now
    (let ((composer (yeah-layout-composer-window)))
      (yeah-check--note-true "the resumed open left no composer window" (window-live-p composer))
      (when (window-live-p composer)
        (with-current-buffer (window-buffer composer)
          (yeah-compose--replace-prompt "проверка пути отправки")
          (yeah-compose-send)))
      (sit-for 1.5)
      ;; the kernel may nudge a stray first answer and re-ask, so the
      ;; journal carries at least one user-message and an assistant
      ;; message by the end
      (yeah-check--note-true "the sent prompt never reached the journal" (>= (yeah-check--counts session "user-message") (1+ before)))
      (yeah-check--note-true "the provider answer never became an assistant message" (>= (yeah-check--counts session "assistant-message") 1)))))

;; P9: the settings screen and its road home.
(yeah-check--tap (get-buffer "*splash*") "Настройки")
(let ((settings (get-buffer "*Yeah настройки*")))
  (yeah-check--note-true "the settings screen did not open" settings)
  (when settings
    (yeah-check--note-unique settings)
    (yeah-check--note-touchable settings)
    (yeah-check--note-true "the settings screen has no header road home" (buffer-local-value 'header-line-format settings))
    (let* ((header (buffer-local-value 'header-line-format settings))
           (keymap (and (stringp header)
                        (get-text-property (1- (length header)) 'keymap header))))
      (yeah-check--note-true "the settings header road is not a command" (and keymap (commandp (lookup-key keymap [header-line mouse-1])))))
    (yeah-splash-show)
    (yeah-check--note-true "the settings road home landed nowhere" (get-buffer "*splash*"))))

;; P10: the profile question of the phone is re-enterable: exited
;; without an answer, it answers the default and never leaves a stale
;; read-only view behind.
(cl-letf (((symbol-function 'recursive-edit) (lambda (&optional _level) nil))
          ((symbol-function 'exit-recursive-edit) (lambda (&rest _) nil)))
  (let ((answer (yeah-touch--choose-profile)))
    (yeah-check--note-equal "the unanswered profile question" answer "build")
    (yeah-check--note-nil "the unanswered profile view"
                          (get-buffer "*Yeah профиль*"))))
(cl-letf (((symbol-function 'recursive-edit)
           (lambda (&optional _level)
             (yeah-check--tap-second-profile-variant)))
          ((symbol-function 'exit-recursive-edit) (lambda (&rest _) nil)))
  (let ((answer (yeah-touch--choose-profile)))
    (yeah-check--note-equal "the tapped profile variant" answer "plan")
    (yeah-check--note-nil "the answered profile view"
                          (get-buffer "*Yeah профиль*"))))
(let ((stale (get-buffer-create "*Yeah профиль*")))
  (with-current-buffer stale
    (erase-buffer)
    (insert "старый вопрос")
    (setq buffer-read-only t)))
(cl-letf (((symbol-function 'recursive-edit) (lambda (&optional _level) nil))
          ((symbol-function 'exit-recursive-edit) (lambda (&rest _) nil)))
  (let ((answer (yeah-touch--choose-profile)))
    (yeah-check--note-equal "the question after a stale view" answer "build")
    (yeah-check--note-nil "the stale view after the new question"
                          (get-buffer "*Yeah профиль*"))))

;; P11: the tool strip serves the window and the run: a journal has
;; its own verbs, Stop rides only with a live run, and a foreign
;; window carries none.  The session list is no longer duplicated
;; under the journal -- it already owns its toolbar button.
(let ((strip (cl-letf (((symbol-function 'yeah-touch--context-live-p)
                        (lambda () nil)))
               (with-temp-buffer
                 (setq major-mode 'yeah-journal-mode)
                 (yeah-touch--header-strip)))))
  (let ((commands nil) (pos 0) (limit (length strip)))
    (while (< pos limit)
      (if (get-text-property pos 'keymap strip)
          (let* ((end (or (next-single-property-change
                           pos 'keymap strip limit)
                          limit))
                 (map (get-text-property pos 'keymap strip))
                 (command (and map (lookup-key map [header-line mouse-1]))))
            (push (cons (string-trim
                         (substring-no-properties strip pos end))
                        command)
                  commands)
            (setq pos end))
        (setq pos (or (next-single-property-change
                       pos 'keymap strip limit)
                      limit))))
    (dolist (pair commands)
      (yeah-check--note-true (commandp (cdr pair))
                             (format "the strip %S: not a command" (car pair))))
    (dolist (label '("Написать" "Меню"))
      (yeah-check--note-true (cl-find-if
                              (lambda (pair) (string= (car pair) label))
                              commands)
                             (format "the idle strip has no %S" label)))
    (yeah-check--note-nil "the journal strip carried a fake close"
                          (string-match-p "[×✕]" strip))
    (dolist (label '("Сессии" "Стоп"))
      (yeah-check--note-nil (format "the idle strip carried %S" label)
                            (cl-find-if
                             (lambda (pair) (string= (car pair) label))
                             commands)))
    (let ((live-strip (cl-letf (((symbol-function 'yeah-touch--context-live-p)
                                 (lambda () t)))
                        (with-temp-buffer
                          (setq major-mode 'yeah-journal-mode)
                          (yeah-touch--header-strip)))))
      (yeah-check--note-true "the live strip has no Stop"
                             (string-match-p "Стоп" live-strip)))
    (let ((foreign (with-temp-buffer
                     (setq major-mode 'fundamental-mode)
                     (yeah-touch--header-strip))))
      (yeah-check--note-true "a foreign window rides the strip"
                             (string-empty-p foreign)))))

;; the «Меню» strip button opens the tappable menu of the journal.
;; The menu is a bottom scratch window, not a recursive edit: open it,
;; then tap «Написать» -- the one composer road, «Спросить» was its twin
;; (the owner walk of 2026-12-29).
(let ((menu-ran nil))
  (cl-letf (((symbol-function 'yeah-journal-open-composer-command)
             (lambda () (interactive) (setq menu-ran t))))
    (yeah-touch--journal-menu-open)
    (yeah-check--tap (get-buffer "*Yeah меню*") "Написать")
    (yeah-check--note-true "the menu «Написать» did not run the composer"
                           menu-ran)))

;; P11a: the toolbar's Stop follows the active turn, not every screen.
(let ((foreign (with-temp-buffer
                 (yeah-touch--build-tool-bar-map))))
  (dolist (key '([home] [agent] [sessions] [menu]))
    (yeah-check--note-true (lookup-key foreign key)
                           (format "the foreign toolbar lost %S" key)))
  (dolist (key '([input] [send] [stop]))
    (yeah-check--note-nil (format "the foreign toolbar carried %S" key)
                          (lookup-key foreign key)))
  (yeah-check--note-equal "the toolbar forgot which button is first"
                          (let ((keys nil))
                            (map-keymap (lambda (key _binding)
                                          (push key keys))
                                        foreign)
                            (car (last keys)))
                          'home)
  (yeah-check--note-equal "the toolbar menu left the mobile road"
                          (lookup-key foreign [menu])
                          #'yeah-mobile-menu-command))
(let ((journal (cl-letf (((symbol-function 'yeah-touch--context-live-p)
                          (lambda () nil)))
                 (with-temp-buffer
                   (setq major-mode 'yeah-journal-mode)
                   (yeah-touch--build-tool-bar-map)))))
  (dolist (key '([home] [agent] [sessions] [input] [menu]))
    (yeah-check--note-true (lookup-key journal key)
                           (format "the idle journal toolbar lost %S" key)))
  (yeah-check--note-nil "the idle journal toolbar carried Send"
                        (lookup-key journal [send]))
  (yeah-check--note-nil "the idle journal toolbar carried Stop"
                        (lookup-key journal [stop])))
(let ((live (cl-letf (((symbol-function 'yeah-touch--context-live-p)
                       (lambda () t)))
              (with-temp-buffer
                (setq major-mode 'yeah-journal-mode)
                (yeah-touch--build-tool-bar-map)))))
  (yeah-check--note-true "the live journal toolbar has no Stop"
                         (lookup-key live [stop])))
(let ((composer (with-temp-buffer
                  (setq major-mode 'yeah-compose-mode)
                  (yeah-touch--build-tool-bar-map))))
  (dolist (key '([input] [send]))
    (yeah-check--note-nil (format "the composer toolbar carried %S" key)
                          (lookup-key composer key)))
  (dolist (key '([home] [agent] [sessions] [menu]))
    (yeah-check--note-true (lookup-key composer key)
                           (format "the composer toolbar lost %S" key))))
(with-temp-buffer
  (setq major-mode 'yeah-journal-mode)
  (setq-local yeah-product--control
              (yeah-control--make
               :active-turn (yeah-turn--make :done nil)))
  (yeah-check--note-true
   "the active-turn helper missed a live run"
   (yeah-touch--context-live-p))
  (setq-local yeah-product--control
              (yeah-control--make
               :active-turn (yeah-turn--make :done t)))
  (yeah-check--note-nil
   "the finished turn kept Stop alive"
   (yeah-touch--context-live-p)))

;; P11b: «Агент» without a journal opens the session list, not a
;; keyboard question about a session the person cannot see.
(let ((picked nil))
  (cl-letf (((symbol-function 'yeah-mobile--journal-buffer)
             (lambda () nil))
            ((symbol-function 'yeah-sidebar-show)
             (lambda (&optional _root) (setq picked t))))
    (yeah-mobile-agent-command)
    (yeah-check--note-true "the agent with no journal did not open sessions"
                           picked)))
(let* ((called nil)
       (buffer (get-buffer-create "*Yeah sidebar picker*")))
  (with-current-buffer buffer
    (yeah-sidebar-mode)
    (setq yeah-sidebar--root default-directory))
  (cl-letf (((symbol-function 'yeah-product-open)
             (lambda (_root _transport _answerer _budget _nudges _frozen
                      _profile session-id compose)
               (setq called (list session-id compose)))))
    (yeah-sidebar--open-session-1 "picked-session")
    (yeah-check--note-equal "the session pick did not ask for its journal"
                            called '("picked-session" nil)))
  (kill-buffer buffer))
(let ((empty (get-buffer-create "*Yeah Sidebar empty*")))
  (with-current-buffer empty
    (yeah-sidebar-mode)
    (setq yeah-sidebar--root (make-temp-file "yeah-sidebar-empty-" t))
    (let ((inhibit-read-only t)) (yeah-sidebar--render empty)))
  (yeah-check--note-true "the empty session list had no new-session road"
                         (cl-find-if
                          (lambda (pair)
                            (string= (car pair) "Новая сессия"))
                          (yeah-check--buttons empty)))
  (kill-buffer empty))

;; P11c: the global toolbar menu is the phone menu, not the port's
;; keyboard-facing context menu.
(let ((toggled nil))
  (cl-letf (((symbol-function 'yeah-sidebar-toggle)
             (lambda (&optional _root)
               (interactive)
               (setq toggled t))))
    (with-temp-buffer
      (yeah-mobile-menu-command)
      (yeah-check--tap (get-buffer "*Yeah меню*") "Сессии")
      (yeah-check--note-true
       "the global menu did not run the session list" toggled))))

;; P11d: the layout advice follows the road it wraps.  The phone calls
;; `yeah-layout-show' with SELECT; a one-argument advice turns that
;; ordinary open into «Wrong number of arguments» before the settings
;; question or the journal ever appears.
(let ((buffer (get-buffer-create "*Yeah advice arity*"))
      (failure nil))
  (unwind-protect
      (progn
        (with-current-buffer buffer
          (insert "the advice must accept the wrapped arity"))
        (advice-add 'yeah-layout-show :after #'yeah-touch--ensure-composer)
        (condition-case err
            (cl-letf (((symbol-function 'yeah-layout--main-window)
                       (lambda () (selected-window)))
                      (yeah-touch-composer-always nil))
              (yeah-layout-show buffer t))
          (error (setq failure (error-message-string err)))))
    (advice-remove 'yeah-layout-show #'yeah-touch--ensure-composer)
    (kill-buffer buffer))
  (yeah-check--note-nil "the layout advice rejected the wrapped arity"
                        failure))

;; P12: the native tool bar -- the map carries every button, and a
;; style pass never re-derives the tool bar window (the v0.37
;; regression that made the port drop the bar).
(let ((map (cl-letf (((symbol-function 'yeah-touch--context-live-p)
                      (lambda () t)))
             (with-temp-buffer
               (setq major-mode 'yeah-journal-mode)
               (yeah-touch--build-tool-bar-map)))))
  (let ((items 0))
    (map-keymap (lambda (_key _binding) (setq items (1+ items))) map)
    (yeah-check--note-equal "the live journal toolbar lost a button" items 10)
    (dolist (key '([home] [agent] [sessions] [logs] [back] [forward]
                  [input] [stop] [menu] [new-session]))
      (yeah-check--note-true (lookup-key map key)
                             (format "the tool bar lost %S" key)))))
(let ((before (frame-parameter (selected-frame) 'tool-bar-position)))
  (yeah-touch--style-tool-bar)
  (yeah-check--note-equal "a style pass moved the tool bar"
                          (frame-parameter (selected-frame) 'tool-bar-position)
                          before))

;; P12b: the payload branch of the icon lookup must hand the native bar
;; a real image object.  The v0.50 phone showed an empty tool bar while
;; the check above stayed green: the payload PNGs resolved to a bare
;; `(:type png :file ...)' plist, which `imagep' rejects in the display
;; engine, so all items were skipped.  Stage the icons where the
;; phone keeps them and inspect the map the display engine receives.
(let* ((home (file-name-as-directory (make-temp-file "yeah-toolbar-" t)))
       (icons (expand-file-name "yeah-mobile/lib/yeah/icons/" home))
       (user-emacs-directory home)
       (names '("yeah-agent" "yeah-new-session" "yeah-sessions" "yeah-compose"
                "yeah-stop" "yeah-menu" "yeah-splash"
                "yeah-logs" "yeah-back" "yeah-forward")))
  (make-directory icons t)
  (dolist (name names)
    (copy-file (expand-file-name (concat "branding/icons/" name ".png")
                                 default-directory)
               (expand-file-name (concat name ".png") icons)
               t))
  (unwind-protect
      (let ((map (cl-letf (((symbol-function 'yeah-touch--context-live-p)
                            (lambda () t)))
                   (with-temp-buffer
                     (setq major-mode 'yeah-journal-mode)
                     (yeah-touch--build-tool-bar-map))))
            (seen 0))
        (map-keymap
         (lambda (key binding)
           (setq seen (1+ seen))
           (let ((image (plist-get (nthcdr 3 binding) :image)))
             (yeah-check--note-true
              (format "the tool bar %S handed a non-image to the renderer: %S"
                      key image)
              (imagep image))))
         map)
        (yeah-check--note-equal "the staged tool bar lost its image items"
                                seen (length names))
        ;; The tool bar is one brand stage (the owner's verdict of
        ;; 2026-12-24 with the screenshot: the pills of v0.61 were a
        ;; change nobody wanted): the style must paint the bar the
        ;; brand, the stage the white glyphs of the icons ride on.
        (yeah-touch--style-tool-bar)
        (yeah-check--note-equal
         "the styled tool bar lost the brand stage: the white glyphs would drown"
         (face-attribute 'tool-bar :background) yeah-touch--brand))
    (delete-directory home t)))

;; P12d: the activation itself wires the brand stage.  The style
;; function existed since the 2026-12-21 walk, but only this check
;; called it -- the v0.51 phone drew the bar with seven blank buttons.
;; The wiring lives in the source: the style call rides the same
;; step that turns the mode on, and a theme load re-asserts it.
(let* ((source (with-temp-buffer
                 (insert-file-contents
                  (expand-file-name
                   "yeah-touch.el"
                   (file-name-directory (locate-library "yeah-touch"))))
                 (buffer-string)))
       (mode-on (string-search "(tool-bar-mode 1)" source))
       (step-end (and mode-on
                      (string-search "(yeah-touch--safe" source mode-on)))
       (paint (and step-end
                   (string-search "(yeah-touch--style-tool-bar)"
                                  source mode-on)))
       (theme (string-search "enable-theme-functions" source)))
  (yeah-check--note-true
   "the activation turns the bar on without painting the brand stage"
   (and mode-on step-end paint (< paint step-end)))
  (yeah-check--note-true
   "a theme load never re-asserts the brand stage"
   theme))

;; P12e: the agent button is the bare project mark.  The owner took
;; the disc off the button on 2026-12-23 -- the round mark cropped the
;; square button on the phone -- so the source carries the white Y
;; only; the rendered PNG stays opaque, because the port turns alpha
;; into white.
(with-temp-buffer
  (insert-file-contents
   (expand-file-name "branding/icons/agent.svg" default-directory))
  (let ((text (buffer-string)))
    (yeah-check--note-nil "the agent icon kept the brand disc"
                          (string-search "cx=\"24\" cy=\"24\" r=\"24\"" text))
    (yeah-check--note-true "the agent icon lost the Y mark"
                           (string-search "M9.5 10.5 L24 26.5" text))
    (yeah-check--note-nil "the agent icon kept the glass arcs"
                          (string-search "a14 14" text))))
(let ((head
       (with-temp-buffer
         (set-buffer-multibyte nil)
         (insert-file-contents-literally
          (expand-file-name
           "payload/yeah-mobile/yeah/icons/yeah-agent.png"
           default-directory)
          nil 0 26)
         (buffer-substring-no-properties (point-min) (point-max)))))
  (yeah-check--note-equal "the agent PNG is not an opaque indexed image"
                          (aref head 25) 3))

;; P13: the splash reads the stamped versions from the phone layout.
;; The bootstrap puts the APK stamp at lib/yeah/version.el; the walk
;; of 2026-12-22 saw «Сборка dev · Агент неизвестно» on a v0.48 phone
;; because the splash looked beside lib/.  The check stages the file
;; where the phone keeps it and walks the real load, not a variable
;; defined by the test.
(let ((version-dir (expand-file-name "lib/yeah" yeah-mobile-home)))
  (make-directory version-dir t)
  (with-temp-file (expand-file-name "version.el" version-dir)
    (insert "(defconst yeah-mobile-version \"v0.48-check\")\n")
    (insert "(defconst yeah-agent-version \"0.16.0-check\")\n")
    (insert "(provide 'yeah-mobile-version)\n"))
  (let ((line (yeah-splash--version-line)))
    (yeah-check--note-true
     "the splash lost the mobile build version"
     (and (stringp line) (string-match-p "Сборка v0.48-check" line)))
    (yeah-check--note-true
     "the splash lost the agent version"
     (and (stringp line) (string-match-p "Агент 0.16.0-check" line)))))

;; P14: the doctor renders its whole report.  The walk of 2026-12-22
;; died inside the tool bar probe -- «Symbol's value as variable is
;; void: items» -- and every diagnostic after the probe was lost.
(let ((report (condition-case err
                  (yeah-doctor-ui--report)
                (error
                 (push (format "the doctor report died: %s"
                               (error-message-string err))
                       yeah-check--failures)
                 nil))))
  (let ((probe (and (listp report)
                    (cl-find-if (lambda (check)
                                  (equal (plist-get check :name)
                                         "Tool bar frame"))
                                report))))
    (yeah-check--note-true
     "the doctor lost the tool bar frame probe"
     (and probe (string-match-p "map items"
                                (plist-get probe :detail))))))

;; cleanup: the buffers of the walk, then the fake key
(dolist (buffer (buffer-list))
  (when (and (buffer-live-p buffer)
             (or (with-current-buffer buffer
                   (derived-mode-p 'yeah-journal-mode))
                 (with-current-buffer buffer
                   (derived-mode-p 'yeah-compose-mode))
                 (with-current-buffer buffer
                   (derived-mode-p 'yeah-sidebar-mode))
                 (string-match-p "\\`\\*Yeah" (buffer-name buffer))))
    (ignore-errors (kill-buffer buffer))))
(setq gptel-api-key nil
      gptel-backend nil)

(dolist (failure yeah-check--failures)
  (message "user-paths: %s" failure))
(if yeah-check--failures
    (kill-emacs 1)
  (message "user-paths: every main path walked green")
  (kill-emacs 0))

;;; check-user-paths.el ends here
