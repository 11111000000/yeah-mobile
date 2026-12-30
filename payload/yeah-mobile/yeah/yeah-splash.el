;;; yeah-splash.el --- the dashboard of Yeah Mobile -*- lexical-binding: t; -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.
;;
;; Yeah is free software: you can redistribute it and/or modify
;; it under the terms of the Apache License, Version 2.0.

;;; Commentary:
;;
;; The first screen of the app is a dashboard, not a passing picture:
;; the logo, the version and large touch buttons for everything a
;; person does before the agent talks -- open the agent, fill the key,
;; inspect the diagnostics.  Nothing happens on a timer: the person
;; taps, the app moves (the auto-jump to the settings annoyed the live
;; run of 2026-12-19).  Pure Elisp on top of the Android port; the
;; launcher icon already covers the system-level splash.

;;; Code:

(require 'cl-lib)
(require 'json)
(require 'yeah-i18n)
(require 'yeah-update)
(require 'yeah-settings)
(require 'yeah-touch)

(declare-function yeah-look-enable "yeah-look" ())

(defvar yeah-splash--done nil)
(defvar yeah-mobile-provider-keys nil
  "Alist of provider id to API key, written by the wizard block.")
(defvar yeah-mobile-provider-auth nil
  "Authentication kind of the active provider: token or none.")
(defvar yeah-mobile-provider-id nil
  "Active provider id written by the wizard block.")

(defconst yeah-splash--brand "#3D3D6B"
  "The brand colour of Yeah Mobile: the disc of the logo.")

(defconst yeah-splash--brand-dark "#2B2B4D"
  "The pressed and edge variant of the brand colour.")

(defvar yeah-splash--button-primary-face
  `(:height 1.6 :weight bold
            :foreground "white"
            :background ,yeah-splash--brand)
  "The face of the main action: a filled brand button.
The splash sets an explicit face on every button, and an explicit
face replaces the `button' face a text button would otherwise
inherit -- so the button look lives here, not in the theme.  The
outline box is gone: the port drew the one-pixel box displaced
from its text, and the person read the stray rectangles as unclear
marks beside the buttons (the walk of 2026-12-23).  A filled stage
has no thin lines that can detach.")

(defvar yeah-splash--button-face
  `(:height 1.4 :foreground "white" :background ,yeah-splash--brand)
  "The face of a secondary action: a filled brand button.
The outlined box rode the same detached-rectangle defect as the
strip buttons (the walk of 2026-12-23); the fill is the shape the
port draws where the text is.")

(defvar yeah-splash--button-hover-face
  `(:height 1.4 :foreground "white" :background ,yeah-splash--brand)
  "The face of a secondary action under the finger.")

(defvar yeah-splash--button-pressed-face
  `(:height 1.6 :weight bold
            :foreground "white"
            :background ,yeah-splash--brand-dark)
  "The face of the main action while pressed.")

(defface yeah-splash--field-face
  '((t :box (:line-width 2 :style flat-button :color "#3D3D6B")
       :height 1.35))
  "The boxed editable stage of a wizard input field.
The box and the padded empty value make the field a finger-sized
target; the old two brackets looked like dead text and missed taps.")

(defun yeah-splash--decorate-label (label action)
  "Return LABEL decorated with the semantic icon of ACTION.
The outer air of the splash button label is preserved: it is the
tap target of the filled stage, not a style of the word alone."
  (if (and action (stringp label))
      (let ((leading (and (string-match-p "\\`[ \t]+" label) "  "))
            (trailing (and (string-match-p "[ \t]+\\'" label) "  ")))
        (concat (or leading "")
                (yeah-actions-label action (string-trim label)
                                    'yeah-actions-icon nil)
                (or trailing "")))
    label))

(defun yeah-splash--insert-button (label action &optional primary-p action-id)
  "Insert LABEL as a touch button that runs ACTION.
PRIMARY-P selects the filled brand style; the default is the
outlined one.  ACTION-ID, when given, names the action in
`yeah-actions' and adds its semantic icon where the display can draw
it.  The mouse face mirrors the style so a press is visible."
  (yeah-touch--insert-button
   (yeah-splash--decorate-label label action-id)
   'face (if primary-p
             yeah-splash--button-primary-face
           yeah-splash--button-face)
   'mouse-face (if primary-p
                   yeah-splash--button-pressed-face
                 yeah-splash--button-hover-face)
   'action (lambda (_) (funcall action))))

(defun yeah-splash--button-row (label1 action1 label2 action2
                                      &optional action-id1 action-id2)
  "Insert two touch buttons side by side: LABEL1/ACTION1, LABEL2/ACTION2.
Two buttons on one line double the buttons a splash screen holds;
the splash is the launch board, and vertical space is the phone's
scarcest good (the walk of 2026-12-21).  ACTION-ID1 and ACTION-ID2
name the semantic icons of the two buttons."
  (yeah-splash--insert-button label1 action1 nil action-id1)
  (insert " ")
  (yeah-splash--insert-button label2 action2 nil action-id2)
  (insert "\n\n"))

(defun yeah-splash--settings-cookie (content)
  "Return CONTENT stamped with the lexical-binding cookie.
The cookie rides on the first line: Emacs 31 warns about its
absence on every load of settings.el, and the file is ours to
stamp."
  (let ((first-line (car (split-string content "\n" t))))
    (if (and (stringp first-line)
             (string-match-p "lexical-binding" first-line))
        content
      (concat ";;; settings.el --- Yeah Mobile settings -*- lexical-binding: t; -*-\n"
              content))))

(defun yeah-mobile--key-configured-p ()
  "Return non-nil when the settings carry a key the agent can use.
An empty key is not configured; the legacy placeholder of the
pre-i18n template is not configured either -- a phone that upgrades
keeps its old settings.el, and the sentinel check retires with the
last such phone.  One implementation answers for the bootstrap, the
splash and the walk test."
  (or (and (boundp 'yeah-mobile-provider-auth)
           (equal yeah-mobile-provider-auth "none"))
      (and (boundp 'gptel-api-key)
           (stringp gptel-api-key)
           (not (string-empty-p gptel-api-key))
           (not (string-match-p "ВСТАВЬТЕ" gptel-api-key)))))

(defun yeah-splash--key-present-p ()
  "Non-nil when a non-empty API key is already configured."
  (yeah-mobile--key-configured-p))

(defun yeah-splash--load-settings ()
  "Load settings.el safely and apply the mobile key policy.
The app starts the UI with -Q and the generated init does not read
the person's settings file unless the splash does.  Without this the
first splash after a restart sees no `gptel-api-key' and says «not
configured» even though settings.el holds the key.  A broken file is
named, never fatal; the wizard remains its repair road."
  (let* ((home (if (and (boundp 'yeah-mobile-home)
                        (stringp yeah-mobile-home))
                   yeah-mobile-home
                 (expand-file-name "yeah-mobile" user-emacs-directory)))
         (settings (expand-file-name "settings.el" home)))
    (when (file-readable-p settings)
      (condition-case err
          (load settings nil t)
        (error
         (message (yeah-tr "settings.el: %s" (error-message-string err))))))
    (when (fboundp 'yeah-touch--cspc-default)
      (yeah-touch--cspc-default))))

(defun yeah-splash--first-run-settings-hint (settings)
  "Append the first-run hint and its save button to the SETTINGS file.
The bootstrap creates settings.el from the template and opens it;
this hint is the one road a fresh phone needs: paste the key, press
the button, the agent opens.  The strings live here, in the catalog,
not in the Java that generates the init."
  (with-current-buffer (find-file-noselect settings)
    (goto-char (point-max))
    (insert (yeah-tr "\n;; Paste the key and press the button:\n"))
    (insert-button (yeah-tr "[Save and open the agent]")
                   'action
                   (lambda (_)
                     (save-buffer)
                     (if (condition-case nil
                             (progn (load settings nil t) t)
                           (error nil))
                         (yeah-attached)
                       (message (yeah-tr "settings.el: fix the syntax first")))))
    (insert "\n")))

(defun yeah-mobile--first-run-screen ()
  "Show the first-run screen of a phone without a configured key.
The two roads: open the settings, or open the agent anyway.  The
strings live in the catalog; the Java bootstrap only calls this."
  (with-current-buffer (get-buffer-create "*Yeah Mobile*")
    (erase-buffer)
    (insert "Yeah Mobile\n\n")
    (insert (yeah-tr "Fill in the settings (settings.el) and press:\n"))
    (yeah-splash--insert-button
     (yeah-tr "[Open settings]")
     (lambda () (find-file yeah-mobile-settings))
     nil 'settings)
    (insert "  ")
    (yeah-splash--insert-button
     (yeah-tr "[Open the agent]")
     (lambda () (yeah-attached))
     nil 'agent)
    (insert "\n")
    (switch-to-buffer-other-window (current-buffer))))

(defun yeah-splash--version-line ()
  "One line of reference: the build, the agent, its date, Emacs and the machine."
  ;; version.el rides stamped in the payload layout the bootstrap
  ;; writes (lib/yeah/version.el): a splash that says «Сборка dev ·
  ;; Агент неизвестно» on a release phone named no build at all -- the
  ;; walk of 2026-12-22 looked beside lib/ and every v0.41+ phone read
  ;; the fallback.  The line names the Agent too: the person sees
  ;; which kernel the payload carries without opening the doctor.
  (load (expand-file-name "lib/yeah/version.el" yeah-mobile-home) t)
  (yeah-tr "Build %s%s · Agent %s · Emacs %s · %s%s"
          (if (boundp 'yeah-mobile-version)
              yeah-mobile-version
            "dev")
          (if (boundp 'yeah-mobile-built)
              (yeah-tr " of %s" yeah-mobile-built)
            "")
          (if (boundp 'yeah-agent-version)
              yeah-agent-version
            (yeah-tr "unknown"))
          emacs-version
          (nth 0 (split-string system-configuration "-"))
          (let* ((id (and (fboundp 'yeah-update--installed-id)
                          (ignore-errors
                            (yeah-update--installed-id))))
                 (parts (and id (split-string id))))
            (if (and parts (>= (length (car parts)) 7))
                (yeah-tr " · payload %s of %s"
                        (substring (car parts) 0 7)
                        (mapconcat #'identity (cdr parts) " "))
              ""))))

(defconst yeah-splash--project-url "https://github.com/11111000000/yeah"
  "Where the project lives; the splash button opens it.")

(defun yeah-splash--open-project ()
  "Open the project page in the system browser.
The Android port routes `browse-url' to the browser through
`android-browse-url'; a desktop runs the usual fallbacks."
  (interactive)
  (browse-url yeah-splash--project-url))

(defun yeah-splash--ensure-directories ()
  "Create Yeah's data directories so the doctor reports them ready.
The session and input directories arise on demand; the artifacts one
does not, and the doctor of the live run of 2026-12-19 named it as
missing."
  (dolist (dir (list (bound-and-true-p yeah-data-home)
                     (bound-and-true-p yeah-input-directory)
                     (bound-and-true-p yeah-result-artifact-directory)))
    (when (stringp dir)
      (make-directory dir t))))

(defun yeah-splash--continue ()
  "Run the agent setup and leave the splash screen on the error road.
The splash buffer survives the agent: it is the base screen of the
app, the person returns to it through the buffer list or the menu,
and an error of the setup lands back on the splash with its reason --
a person stranded where the splash used to be has nowhere to tap
(the walk of 2026-12-20)."
  (interactive)
  (setq yeah-splash--done t)
  (condition-case err
      (yeah-mobile--setup)
    (error
     (message (yeah-tr "Yeah: setup failed (%s)" (error-message-string err)))
     (let ((buffer (get-buffer "*splash*")))
       (if buffer
           (progn
             (with-current-buffer buffer
               (yeah-splash-show (error-message-string err)))
             (switch-to-buffer buffer))
         (yeah-splash-show (error-message-string err)))))))

(defun yeah-splash--settings ()
  "Open the settings file, copying the template when it is absent."
  (interactive)
  (unless (file-exists-p
           (expand-file-name "settings.el" yeah-mobile-home))
    (copy-file
     (expand-file-name "lib/settings-template.el" yeah-mobile-home)
     (expand-file-name "settings.el" yeah-mobile-home) t))
  (find-file (expand-file-name "settings.el" yeah-mobile-home))
  (goto-char (point-max)))

(defun yeah-mobile--settings-replace-line (pattern new-line)
  "Ensure NEW-LINE is in settings.el, replacing lines matching PATTERN.
When the file is absent it is created with just NEW-LINE."
  (let ((settings (expand-file-name "settings.el" yeah-mobile-home)))
    (if (file-exists-p settings)
        (let* ((content (with-temp-buffer
                          (insert-file-contents settings)
                          (buffer-string)))
               (updated (if (string-match-p pattern content)
                            (replace-regexp-in-string
                             pattern new-line content t t)
                          (concat content "\n" new-line "\n"))))
          (yeah-splash--settings-write updated))
      (with-temp-file settings (insert new-line "\n")))))

(defun yeah-splash--settings-write (content)
  "Write CONTENT to settings.el atomically: temp file, then rename.
A truncated settings.el is a broken start -- the direct write can
lose the file when the process dies mid-write, which is exactly the
Invalid read syntax the splash of 2026-12-21 answered with."
  (let* ((settings (expand-file-name "settings.el" yeah-mobile-home))
         (tmp (concat settings ".tmp")))
    (with-temp-file tmp (insert (yeah-splash--settings-cookie content)))
    (rename-file tmp settings t)))

(defun yeah-splash--settings-reset ()
  "Create fresh settings.el from the template and open the wizard.
The current file, when present, is kept as settings.el.broken-TIME:
a broken settings file is still the person's data -- the wizard
rewrites its block, but the key line lives only in the old file."
  (interactive)
  (let ((settings (expand-file-name "settings.el" yeah-mobile-home))
        (template (expand-file-name
                   "lib/settings-template.el" yeah-mobile-home)))
    (when (file-exists-p settings)
      (let ((bak (concat settings ".broken-"
                         (format-time-string "%Y%m%d-%H%M%S"))))
        (rename-file settings bak t)
        (message (yeah-tr "The old settings were saved to %s"
                          (file-name-nondirectory bak)))))
    (copy-file template settings t)
    (yeah-splash--wizard-open)))

(defun yeah-mobile--key-form-open ()
  "Open the key form: a plain input field instead of a lisp file."
  (interactive)
  (switch-to-buffer (get-buffer-create "*Yeah ключ*"))
  (let ((inhibit-read-only t)
        (key (and (boundp 'gptel-api-key)
                  (stringp gptel-api-key)
                  gptel-api-key)))
    (erase-buffer)
    (setq-local text-conversion-style t)
    (setq-local touch-screen-display-keyboard t)
    (insert (propertize (yeah-tr "z.ai API key\n\nPaste the key into the line below and press the button:\n\n")
                        'read-only t 'front-sticky t 'rear-sticky t))
    (setq yeah-splash--key-start (point-marker))
    (insert (or key ""))
    (setq yeah-splash--key-end (point-marker))
    (insert "\n\n")
    (yeah-splash--insert-button
     (yeah-tr "  Save and open the agent  ")
     #'yeah-splash--key-form-save
     t 'save)
    (insert "\n\n")
    (yeah-touch--insert-button
     (yeah-splash--decorate-label
      (yeah-tr "  Settings file…  ") 'settings)
     'face yeah-splash--button-face
     'action (lambda (_) (yeah-splash--settings)))
    (setq buffer-read-only nil)))

(defun yeah-splash--key-form-save ()
  "Read the key field, write settings.el and open the agent."
  (interactive)
  (let ((key (string-trim
              (buffer-substring-no-properties
               yeah-splash--key-start yeah-splash--key-end)
              "[ \t\n\r]+\"'`" "[ \t\n\r]+\"'`")))
    (if (string-empty-p key)
        (message (yeah-tr "The key is empty"))
      (yeah-mobile--settings-replace-line
       "^(setq gptel-api-key .*)$"
       (format "(setq gptel-api-key %S)" key))
      (yeah-splash--continue))))

(defun yeah-mobile--theme-toggle ()
  "Switch between the built-in Modus dark and light themes."
  (interactive)
  (if (member 'modus-vivendi custom-enabled-themes)
      (progn
	(mapc #'disable-theme custom-enabled-themes)
	(load-theme 'modus-operandi t)
	(yeah-mobile--settings-replace-line
	 "^(load-theme .*)$" "(load-theme 'modus-operandi t)")
	(message (yeah-tr "Light theme (Modus Operandi)")))
    (mapc #'disable-theme custom-enabled-themes)
    (load-theme 'modus-vivendi t)
    (yeah-mobile--settings-replace-line
     "^(load-theme .*)$" "(load-theme 'modus-vivendi t)")
    (message (yeah-tr "Dark theme (Modus Vivendi)"))))

(defun yeah-splash--doctor ()
  "Open the diagnostics of the local Yeah runtime."
  (interactive)
  (if (fboundp 'yeah-doctor-ui-open)
      (yeah-doctor-ui-open)
    (message (yeah-tr "Doctor is unavailable in this build"))))

(defun yeah-splash--backup-dir ()
  "Return the person's granted backup directory, or nil.
The directory is the one chosen through the system dialog
\\[android-request-directory-access]; the port of Emacs mounts it
under /content/storage."
  (when (file-directory-p "/content/storage")
    (cl-find-if
     (lambda (f)
       (and (file-directory-p f)
            (not (string-match-p "/\\.\\.?\\'" f))))
     (directory-files "/content/storage" t))))

(defun yeah-splash--backup-request ()
  "Ask the person for the backup directory."
  (interactive)
  (android-request-directory-access))

(defun yeah-splash--backup-save ()
  "Copy settings.el into the granted backup directory."
  (interactive)
  (let ((dir (yeah-splash--backup-dir))
        (settings (expand-file-name "settings.el" yeah-mobile-home)))
    (cond
     ((null dir)
      (message (yeah-tr "Choose the backup folder first")))
     ((not (file-exists-p settings))
      (message (yeah-tr "settings.el does not exist yet")))
     (t
      (copy-file settings
                 (expand-file-name "yeah-mobile-settings-backup.el" dir)
                 t)
      (message (yeah-tr "The copy was saved to the chosen folder"))))))

(defun yeah-splash--backup-restore ()
  "Restore settings.el from the granted backup directory."
  (interactive)
  (let ((dir (yeah-splash--backup-dir))
        (settings (expand-file-name "settings.el" yeah-mobile-home))
        (backup (expand-file-name
                 "yeah-mobile-settings-backup.el"
                 (if (file-directory-p "/content/storage")
                     (or (cl-find-if
                          (lambda (f)
                            (and (file-directory-p f)
                                 (file-exists-p
                                  (expand-file-name
                                   "yeah-mobile-settings-backup.el" f))))
                          (directory-files "/content/storage" t))
                         "/content/storage/none")
                   "/content/storage/none"))))
    (cond
     ((null dir)
      (message (yeah-tr "Choose the backup folder first")))
     ((not (file-exists-p backup))
      (message (yeah-tr "The folder holds no yeah-mobile-settings-backup.el")))
     (t
      (copy-file backup settings t)
      (when (condition-case nil
                (progn (load settings nil t) t)
              (error nil))
        (when (stringp gptel-api-key)
          (setq gptel-api-key (string-trim gptel-api-key)))
        (when (and gptel-backend (fboundp 'gptel-backend-key))
          (setf (gptel-backend-key gptel-backend) gptel-api-key))
        (message (yeah-tr "The settings were restored and loaded")))))))

(defun yeah-splash--backup-open ()
  "Open the backup dashboard."
  (interactive)
  (switch-to-buffer (get-buffer-create "*Backup*"))
  (let ((inhibit-read-only t))
    (erase-buffer)
    (insert (yeah-tr "Backup of the key and the settings\n\n"))
    (insert (yeah-tr "settings.el moves with the app across\n"))
    (insert (yeah-tr "updates, but uninstall removes it. The\n"))
    (insert (yeah-tr "backup folder survives everything.\n\n"))
    (yeah-splash--insert-button (yeah-tr "  1. Choose a folder  ")
                                #'yeah-splash--backup-request
                                nil 'backup)
    (insert "\n\n")
    (yeah-splash--insert-button (yeah-tr "  2. Save a copy  ")
                                #'yeah-splash--backup-save
                                nil 'save)
    (insert "\n\n")
    (yeah-splash--insert-button (yeah-tr "  3. Restore from the folder  ")
                                #'yeah-splash--backup-restore
                                nil 'restore)
    (insert "\n\n")
    (insert (yeah-tr "The chosen folder appears in /content/storage.\n"))
    (insert (yeah-tr "Choose one folder for the whole life of the\n"))
    (insert (yeah-tr "device — for example, Downloads/YeahMobile.\n")))
  (setq buffer-read-only t))

;;; The wizard: provider, models and key from the splash.
;;
;; The wizard is the splash idiom, not the desktop one: fields the
;; finger edits in place, big buttons, and one save that writes
;; settings.el -- code a person can read afterwards.  The key lives in
;; settings.el on mobile, exactly where the splash already says it
;; lives; no second storage, no second truth.

(defconst yeah-splash--wizard-begin ";; >>> yeah wizard (перезаписывается мастером)"
  "The opening marker of the wizard block in settings.el.
The block is the wizard's output: the person edits around it, and
the wizard replaces it whole.")

(defconst yeah-splash--wizard-end ";; <<< yeah wizard"
  "The closing marker of the wizard block in settings.el.")

(defconst yeah-splash--wizard-presets
  '((zai-chat
     :label "Z.ai — chat completions"
     :feature gptel-openai
     :constructor gptel-make-openai
     :host "api.z.ai"
     :endpoint "/api/paas/v4/chat/completions"
     :models "glm-5.3-flash,glm-5.3")
    (zai-responses
     :label "Z.ai — Responses API"
     :feature gptel-openai-responses
     :constructor gptel-make-openai-responses
     :host "api.z.ai"
     :endpoint "/api/v1/responses"
     :models "glm-5.3-flash,glm-5.3")
    (openai
     :label "OpenAI"
     :feature gptel-openai
     :constructor gptel-make-openai
     :host "api.openai.com"
     :endpoint "/v1/chat/completions"
     :models "gpt-6.2,gpt-6")
    (anthropic
     :label "Anthropic"
     :feature gptel-anthropic
     :constructor gptel-make-anthropic
     :host "api.anthropic.com"
     :endpoint "/v1/messages"
     :models "claude-sonnet-5-5,claude-opus-5-5,claude-haiku-5-5")
    (gemini
     :label "Google Gemini"
     :feature gptel-gemini
     :constructor gptel-make-gemini
     :host "generativelanguage.googleapis.com"
     :endpoint "/v1beta/models"
     :models "gemini-4-flash,gemini-4-argon")
    (deepseek
     :label "DeepSeek"
     :feature gptel-openai
     :constructor gptel-make-openai
     :host "api.deepseek.com"
     :endpoint "/chat/completions"
     :models "deepseek-chat,deepseek-reasoner")
    (qwen
     :label "Qwen — Token Plan"
     :feature gptel-openai
     :constructor gptel-make-openai
     :host "token-plan.ap-southeast-1.maas.aliyuncs.com"
     :endpoint "/compatible-mode/v1/chat/completions"
     :models "qwen4-max,qwen3.8-max,qwen3.8-flash,qwen3.7-max,qwen3.7-plus,qwen3.6-flash")
    (minimax
     :label "MiniMax"
     :feature gptel-openai
     :constructor gptel-make-openai
     :host "api.minimax.io"
     :endpoint "/v1/chat/completions"
     :models "MiniMax-M2.5,MiniMax-M2")
    (ollama
     :label "Ollama (local)"
     :feature gptel-ollama
     :constructor gptel-make-ollama
     :host "localhost:11434"
     :endpoint "/api/chat"
     :models "llama3.2,qwen2.5"
     :access "local"
     :auth "none"
     :tier "free"
     :key-required nil))
  "The dialects the wizard offers, with their defaults.
The kinds are the ones the pinned gptel constructs; the defaults are
the host, endpoint and models of the account the app ships for.")

(defun yeah-splash--free-ai-methods ()
  "Return the generated legal free-method presets for the wizard.
The snapshot is supplied by yeah-free-ai; a phone without the snapshot
falls back to the paid presets and the local Ollama preset above."
  (let ((file (expand-file-name "lib/yeah/free-ai-methods.json"
                                yeah-mobile-home)))
    (when (file-readable-p file)
      (condition-case nil
          (let* ((data (json-parse-string
                        (with-temp-buffer
                          (insert-file-contents file)
                          (buffer-string))
                        :object-type 'plist
                        :array-type 'list
                        :null-object nil
                        :false-object nil))
                 (methods (plist-get data :methods)))
            (mapcar
             (lambda (entry)
               (let ((auth (plist-get entry :auth)))
                 (list (intern (plist-get entry :id))
                       :id (plist-get entry :id)
                       :label (plist-get entry :name)
                       :feature (intern (plist-get entry :feature))
                       :constructor (intern (plist-get entry :constructor))
                       :host (plist-get entry :host)
                       :endpoint (plist-get entry :endpoint)
                       :models (plist-get entry :models)
                       :key-required (not (equal auth "none"))
                       :free-ai t
                       :access (plist-get entry :access)
                       :auth auth
                       :tier (plist-get entry :tier)
                       :setup (plist-get entry :setup))))
             methods))
        (error nil)))))

(defun yeah-splash--wizard-free-preset-p (preset)
  "Return non-nil when PRESET came from the bundled method snapshot."
  (plist-get (cdr preset) :free-ai))

(defun yeah-splash--wizard-all-presets ()
  "Return free presets first, then static presets not already present."
  (let* ((free (yeah-splash--free-ai-methods))
         (kinds (mapcar #'car free)))
    (append free
            (cl-remove-if
             (lambda (preset) (member (car preset) kinds))
             yeah-splash--wizard-presets))))

(defvar yeah-splash--wizard-fields nil
  "The fields of the wizard buffer, as (NAME . (BEGIN . END)).
The markers fence the editable text of every field; the save reads
between them.")

(defvar yeah-splash--wizard-kind nil
  "The kind the person chose on the first screen of the wizard.")

(defvar yeah-splash--wizard-origin nil
  "The buffer the wizard was opened over.
The save hands the screen back to it: the person who finished
configuring the provider is going back to what they read, not to a
form whose work is over (the walk of 2026-12-23 -- the master stayed
on the screen after its Save, and the road home was a hunt).  A
dead origin falls back to the splash.")

(defun yeah-splash--wizard-preset ()
  "Return the preset plist of the chosen kind, or the first one."
  (or (cl-find yeah-splash--wizard-kind (yeah-splash--wizard-all-presets)
               :key #'car)
    (car (yeah-splash--wizard-all-presets))))

(defun yeah-splash--preset-id (preset)
  "Return the provider id of PRESET as a string.
The static presets carry a symbol, the bundled free-method snapshot
carries a string; both name the same entry of the key map."
  (format "%s" (or (plist-get preset :id)
                   (plist-get preset :name)
                   yeah-splash--wizard-kind
                   "provider")))

(defun yeah-splash--provider-keys ()
  "Return the durable provider-id -> key alist from settings.el."
  (if (and (boundp 'yeah-mobile-provider-keys)
           (listp yeah-mobile-provider-keys))
      yeah-mobile-provider-keys
    nil))

(defun yeah-splash--provider-key (provider-id)
  "Return the saved key for PROVIDER-ID, or the active key as fallback."
  (let* ((id (format "%s" provider-id))
         (entry (cl-find-if
                 (lambda (pair)
                   (equal (format "%s" (car pair)) id))
                 (yeah-splash--provider-keys))))
    (or (and entry (cdr entry))
        (and (boundp 'yeah-mobile-provider-id)
             (equal (format "%s" yeah-mobile-provider-id) id)
             (boundp 'gptel-api-key)
             (stringp gptel-api-key)
             gptel-api-key)
        "")))

(defun yeah-splash--remember-provider-key (provider-id key)
  "Return the key map after recording KEY for PROVIDER-ID.
An empty KEY removes the provider's entry; every other provider's
key stays untouched."
  (let* ((id (format "%s" provider-id))
         (map (copy-alist (yeah-splash--provider-keys)))
         (entry (cl-find-if
                 (lambda (pair)
                   (equal (format "%s" (car pair)) id))
                 map)))
    (cond
     ((string-empty-p key)
      (cl-remove-if
       (lambda (pair) (equal (format "%s" (car pair)) id))
       map))
     (entry
      (setcdr entry key)
      map)
     (t
      (append map (list (cons id key)))))))

(defun yeah-splash--key-required-p (preset)
  "Return non-nil when PRESET requires an API key.
The wizard form and the save use this one predicate; the older code
read :auth in the form and :key-required in the save, so a paid
preset could slip an empty key past the refusal."
  (if (plist-member preset :key-required)
      (plist-get preset :key-required)
    (not (equal "none" (plist-get preset :auth)))))

(defun yeah-splash--wizard-tier-label (preset)
  "Return the translated tier label of PRESET, or nil."
  (pcase (plist-get preset :tier)
    ("free" (yeah-tr "free"))
    ("trial" (yeah-tr "trial"))
    ("experimental" (yeah-tr "experimental"))
    (_ nil)))

(defun yeah-splash--wizard-provider-label (preset)
  "Return the visible label of one provider PRESET."
  (let ((label (plist-get preset :label))
        (tier (yeah-splash--wizard-tier-label preset)))
    (if (and (stringp tier) (not (string-empty-p tier)))
        (concat label " — " tier)
      label)))

(defun yeah-splash--wizard-return ()
  "Hand the screen back to the buffer the wizard was opened over.
A successful save ends the wizard; an error on the form keeps it
for the fix.  The origin buffer the person read before the wizard
opened is the road home; a dead origin falls back to the splash.
The dashboard is re-rendered, not merely revisited: its key line
and its buttons are a snapshot of the moment it was drawn, and a
save inside the wizard changes exactly what it shows -- a splash
that kept the old picture said «не настроен» in the same minute
the echo area said «провайдер записан» (the walk of 2026-12-27)."
  (let ((wizard (current-buffer))
        (origin yeah-splash--wizard-origin))
    (if (and (buffer-live-p origin)
             (not (equal (buffer-name origin) "*splash*")))
        (switch-to-buffer origin)
      (yeah-splash-show))
    (kill-buffer wizard)))

(defun yeah-splash--wizard-header ()
  "Return the wizard header with a close road only when one exists."
  (let ((closeable (and (buffer-live-p yeah-splash--wizard-origin)
                        (not (eq yeah-splash--wizard-origin (current-buffer))))))
    (concat
     (when closeable
       (concat (yeah-touch--header-action-button
                'back (yeah-tr "Back") #'yeah-splash--wizard-return)
               " "))
     (yeah-touch--header-strip)
     (when closeable
       (yeah-touch--close-button #'yeah-splash--wizard-return nil 5)))))

(defun yeah-splash--wizard-open ()
  "Open the wizard: the choice of the API dialect first."
  (interactive)
  (setq yeah-splash--wizard-origin (current-buffer))
  (switch-to-buffer (get-buffer-create "*Yeah мастер*"))
  ;; The road home in the header line: the preset picker had no way
  ;; back to the dashboard but the tool bar (the walk of 2026-12-21,
  ;; v0.41).
  (setq-local header-line-format (yeah-splash--wizard-header))
  (let ((inhibit-read-only t))
    (erase-buffer)
    (setq-local text-conversion-style t)
    (setq-local touch-screen-display-keyboard t)
    (insert (propertize (yeah-tr "Provider wizard\n\n")
                        'face '(:height 1.6 :weight bold)
                        'read-only t 'front-sticky t))
    (insert (yeah-tr "Choose the API provider:\n\n"))
    (let* ((presets (yeah-splash--wizard-all-presets))
           (free (cl-remove-if-not
                  (lambda (preset)
                    (yeah-splash--wizard-free-preset-p preset))
                  presets))
           (paid (cl-remove-if
                  (lambda (preset)
                    (yeah-splash--wizard-free-preset-p preset))
                  presets)))
      (when free
        (insert (propertize (yeah-tr "Legal free and trial methods\n\n")
                            'face '(:weight bold)
                            'read-only t 'front-sticky t))
        (dolist (preset free)
          (yeah-splash--insert-button
           (format "  %s  "
                   (yeah-splash--wizard-provider-label (cdr preset)))
           (lambda () (yeah-splash--wizard-form (car preset)))
           t 'provider)
          (insert "\n\n")))
      (when paid
        (when free
          (insert (propertize (yeah-tr "Paid providers\n\n")
                              'face '(:weight bold)
                              'read-only t 'front-sticky t)))
        (dolist (preset paid)
          (yeah-splash--insert-button
           (format "  %s  "
                   (yeah-splash--wizard-provider-label (cdr preset)))
           (lambda () (yeah-splash--wizard-form (car preset)))
           t 'provider)
          (insert "\n\n"))))
    (insert (yeah-tr "The wizard writes the choice into settings.el: host, endpoint,\n"))
    (insert (yeah-tr "models and key -- code you can read.\n")))
  (setq buffer-read-only t))

(defun yeah-splash--wizard-field (label value)
  "Insert one wizard field: LABEL and its editable VALUE.
The label is read-only; the value is a boxed padded stage that a
finger can hit.  The markers are the fences of the editable text, so
the save reads exactly what the person edited; the padding is
trimmed by `yeah-splash--wizard-read'.  The fence answers as
(BEGIN . END)."
  ;; front-sticky only: a rear-sticky read-only label would spread
  ;; the property onto the very text the person is supposed to edit.
  (insert (propertize (concat label "\n")
                      'read-only t 'front-sticky t 'rear-nonsticky t))
  (let (begin end)
    (setq begin (point-marker))
    (insert (propertize (concat "      " (or value "") "      ")
                        'face 'yeah-splash--field-face
                        'help-echo (yeah-tr "Tap to edit")))
    (setq end (point-marker))
    (insert "\n\n")
    ;; The newlines land after the fence; switching to advance only
    ;; now makes every character typed at the field end extend the
    ;; fence instead of falling behind it.
    (set-marker-insertion-type end t)
    (cons begin end)))

(defun yeah-splash--wizard-form (kind)
  "Render the wizard form for the chosen KIND."
  (interactive)
  (setq yeah-splash--wizard-kind kind
        yeah-splash--wizard-fields nil)
  (let* ((preset (cdr (yeah-splash--wizard-preset)))
         (key-required (yeah-splash--key-required-p preset))
         (key (yeah-splash--provider-key
               (yeah-splash--preset-id preset))))
    (switch-to-buffer (get-buffer-create "*Yeah мастер*"))
    ;; The road home lives in the header line: the form is long, a
    ;; back button at the bottom sat below the fold, and a person who
    ;; came by accident had no visible way out (the walk of
    ;; 2026-12-21, v0.41).
    (setq-local header-line-format (yeah-splash--wizard-header))
    (let ((inhibit-read-only t))
      (erase-buffer)
      (setq-local text-conversion-style t)
      (setq-local touch-screen-display-keyboard t)
      (insert (propertize (yeah-tr "Provider wizard\n\n")
                          'face '(:height 1.6 :weight bold)
                          'read-only t 'front-sticky t))
      (insert (propertize (yeah-tr "Provider: %s\n\n" (plist-get preset :label))
                          'read-only t))
      (push (cons :host (yeah-splash--wizard-field
                         (yeah-tr "Host") (plist-get preset :host)))
            yeah-splash--wizard-fields)
      (push (cons :endpoint (yeah-splash--wizard-field
                             (yeah-tr "Endpoint") (plist-get preset :endpoint)))
            yeah-splash--wizard-fields)
      (push (cons :models (yeah-splash--wizard-field
                           (yeah-tr "Models (comma-separated)")
                           (plist-get preset :models)))
            yeah-splash--wizard-fields)
      (if key-required
          (push (cons :key (yeah-splash--wizard-field (yeah-tr "Key") key))
                yeah-splash--wizard-fields)
        (insert (propertize (yeah-tr "No API key is required.\n\n")
                            'face '(:height 0.9)
                            'read-only t)))
      (yeah-splash--insert-button (yeah-tr "  Save  ")
                                  #'yeah-splash--wizard-save t 'save)
      (insert "\n\n")
      (insert (propertize (yeah-tr "The wizard rewrites its own block in settings.el;\n")
                          'face '(:height 0.9) 'read-only t))
      (insert (propertize (yeah-tr "outside the block the file stays yours.\n")
                          'face '(:height 0.9) 'read-only t))
      ;; the form stays writable: the fields are the point of the
      ;; screen, and a read-only buffer answered every tap with
      ;; "Buffer is read-only" (the walk of 2026-12-21); everything
      ;; static above carries its own read-only text property
      (setq buffer-read-only nil))))

(defun yeah-splash--wizard-read (name)
  "Return the trimmed text of the wizard field NAME."
  (let ((fence (cdr (assq name yeah-splash--wizard-fields))))
    (if fence
        (string-trim
         (buffer-substring-no-properties (car fence) (cdr fence))
         "[ \t\n\r\"'`]+" "[ \t\n\r\"'`]+")
      "")))

(defun yeah-splash--wizard-block (preset host endpoint models
                                         &optional provider-keys)
  "Return the settings.el block the wizard writes.
HOST, ENDPOINT and MODELS are the person's values; the key travels
as the variable `gptel-api-key', which the wizard writes before the
block.  PROVIDER-KEYS is the durable provider-id -> key map, and the
block carries the active provider's auth kind so a keyless local
provider is not reported as unconfigured.  The block is code a person
reads, and the wizard replaces it whole on the next run."
  (let* ((local (equal "local" (plist-get preset :access)))
         (auth-none (equal "none" (plist-get preset :auth)))
         (protocol (if local "http" "https"))
         (key-form (if auth-none
                       "nil"
                     "(if (boundp 'gptel-api-key) gptel-api-key \"\")"))
         (provider-id (format "%s"
                              (or (plist-get preset :id)
                                  yeah-splash--wizard-kind)))
         (model-list (mapconcat #'identity
                                (split-string models "," t "[ \t]+") " "))
         (first-model (car (split-string models "," t "[ \t]+"))))
    (format "%s\n(setq yeah-mobile-provider-keys '%S)\n(setq yeah-mobile-provider-auth %S)\n(require '%s)\n(setq yeah-mobile-provider-id %S)\n(setq gptel-backend\n      (%s \"yeah-mobile\"\n        :host %S\n        :endpoint %S\n        :protocol %S\n        :key %s\n        :models '(%s)\n        :stream t))\n(setq gptel-model '%s)\n%s\n"
          yeah-splash--wizard-begin
          provider-keys
          (or (plist-get preset :auth) "token")
          (plist-get preset :feature)
          provider-id
          (plist-get preset :constructor)
          host endpoint protocol key-form model-list first-model
          yeah-splash--wizard-end)))

(defun yeah-splash--settings-replace-block (content block)
  "Return CONTENT with the wizard block replaced by BLOCK.
A content without the block gains it at the end; the rest of the
file is the person's and the wizard never touches it."
  (if (string-match-p (regexp-quote yeah-splash--wizard-begin) content)
      (replace-regexp-in-string
       (concat (regexp-quote yeah-splash--wizard-begin)
               "\\(?:.\\|\n\\)*"
               (regexp-quote yeah-splash--wizard-end))
       block content t t)
    (concat content "\n" block "\n")))

(defun yeah-splash--wizard-save ()
  "Read the wizard fields, write settings.el and confirm.
The key goes into its own line before the block, the block carries
the backend and the model, and the file must read back as valid
Elisp before the wizard calls it done -- a settings file that does
not load is an error named, never a pretend success."
  (interactive)
  (let* ((preset (cdr (yeah-splash--wizard-preset)))
         (provider-id (yeah-splash--preset-id preset))
         (key-required (yeah-splash--key-required-p preset))
         (auth-none (equal "none" (plist-get preset :auth)))
         (key (yeah-splash--wizard-read :key))
         (host (yeah-splash--wizard-read :host))
         (endpoint (yeah-splash--wizard-read :endpoint))
         (models (yeah-splash--wizard-read :models)))
    (cond
     ((and key-required (string-empty-p key))
      (message (yeah-tr "The key is empty")))
     ((or (string-empty-p host) (string-empty-p endpoint))
      (message (yeah-tr "Host and endpoint are required")))
     ((string-empty-p models)
      (message (yeah-tr "Name at least one model")))
     (t
      (let* ((settings (expand-file-name "settings.el" yeah-mobile-home))
             (content (if (file-exists-p settings)
                          (with-temp-buffer
                            (insert-file-contents settings)
                            (buffer-string))
                        (if (file-exists-p
                             (expand-file-name
                              "lib/settings-template.el" yeah-mobile-home))
                            (with-temp-buffer
                              (insert-file-contents
                               (expand-file-name
                                "lib/settings-template.el" yeah-mobile-home))
                              (buffer-string))
                          "")))
             (provider-keys
              (yeah-splash--remember-provider-key
               provider-id
               (if auth-none "" key)))
             (active-key (if auth-none "" key))
             (with-key
              (if (string-match-p "^(setq gptel-api-key .*)$" content)
                  (replace-regexp-in-string
                   "^(setq gptel-api-key .*)$"
                   (format "(setq gptel-api-key %S)" active-key)
                   content t t)
                (concat content
                        (format "(setq gptel-api-key %S)\n" active-key))))
             (updated (yeah-splash--settings-replace-block
                       with-key
                       (yeah-splash--wizard-block
                        preset host endpoint models provider-keys)))
             (updated (yeah-splash--settings-cookie updated))
             (tmp (concat settings ".tmp")))
        ;; the candidate is validated before it replaces the file: a
        ;; settings file that does not load never reaches the disk --
        ;; the broken file of the 2026-12-21 walk came out of a write
        ;; that trusted its own content
        (with-temp-file tmp (insert updated))
        (if (condition-case nil
                (progn (load tmp nil t) t)
              (error nil))
            (progn
              (when (stringp gptel-api-key)
                (setq gptel-api-key (string-trim gptel-api-key)))
              (when (file-exists-p settings)
                (copy-file settings (concat settings ".bak") t))
              (rename-file tmp settings t)
              (load settings nil t)
              (message (yeah-tr "Wizard: the provider was written and loaded"))
              (yeah-splash--wizard-return))
          ;; The candidate does not read.  When the base itself is
          ;; broken, the wizard is the repair road, not a dead end: a
          ;; fresh candidate is built from the template, the broken
          ;; file is kept as .broken-TIME, and the typed key lands in
          ;; the new file.  The walk of 2026-12-21 met exactly this
          ;; wall: an unbalanced settings.el answered «Открыть
          ;; агента» with a bracket error, and the wizard answered
          ;; «файл не менялся» -- forever.
          (let* ((template-path (expand-file-name
                                 "lib/settings-template.el"
                                 yeah-mobile-home))
                 (template-content
                  (if (file-exists-p template-path)
                      (with-temp-buffer
                        (insert-file-contents template-path)
                        (buffer-string))
                    ""))
                 (template-key
                  (if auth-none
                      template-content
                    (concat template-content
                            (format "(setq gptel-api-key %S)\n"
                                    key))))
                 (fresh (yeah-splash--settings-cookie
                         (yeah-splash--settings-replace-block
                         template-key
                         (yeah-splash--wizard-block
                          preset host endpoint models provider-keys)))))
            (with-temp-file tmp (insert fresh))
            (if (condition-case nil
                    (progn (load tmp nil t) t)
                  (error nil))
                (progn
                  (when (file-exists-p settings)
                    (let ((broken (concat settings ".broken-"
                                          (format-time-string
                                           "%Y%m%d-%H%M%S"))))
                      (rename-file settings broken t)
                      (message
                       (yeah-tr "Wizard: the old file was broken -- saved as %s"
                                (file-name-nondirectory broken)))))
                  (rename-file tmp settings t)
                  (load settings nil t)
                  (when (stringp gptel-api-key)
                    (setq gptel-api-key (string-trim gptel-api-key)))
                  (message (yeah-tr "Wizard: the key was written into a new file and loaded")))
              (ignore-errors (delete-file tmp))
              (message
               (yeah-tr "Wizard: the content does not read -- the file was not changed"))))))))))

(defun yeah-splash-show (&optional error-text)
  "Display the Yeah Mobile dashboard in the selected window.
ERROR-TEXT, when non-nil, rides under the version line: the reason
the agent setup failed, on the screen the person returns to."
  (interactive)
  (switch-to-buffer (get-buffer-create "*splash*"))
  ;; The dashboard is the launch board and the root of the phone:
  ;; there is no window behind it to close, so it carries no ✕.
  (setq-local header-line-format nil)
  (let ((inhibit-read-only t)
        (key (yeah-splash--key-present-p)))
    (erase-buffer)
    (condition-case nil
	(progn
	  (insert-image (create-image
			 (expand-file-name "lib/yeah/logo.png" yeah-mobile-home)
			 'png nil :width 280))
	  (insert "\n\n"))
      (error (insert "\n")))
    (insert (propertize "Yeah Mobile"
			'face '(:height 2.2 :weight bold
				:family "Fira Sans"))
	    "\n")
    (insert (yeah-tr "Yeah — an event-journaled LLM-agent runtime: a Lisp machine with an oracle, a Unix environment and a setup guide in one app.\n\n"))
    (insert (yeah-splash--version-line) "\n")
    (when error-text
      (insert (propertize (yeah-tr "Setup failed: %s" error-text)
                          'face 'warning)
              "\n"))
    (when (and error-text (string-match-p "stringp" error-text))
      ;; a settings.el key line holding a symbol (an auth-source name
      ;; copied from the gptel manual) breaks the startup load: name
      ;; the road out instead of the bare lisp error
      (insert (propertize (yeah-tr "The key must be a string. Press \"Set up the key\"\nand enter it again.\n\n")
                          'face 'warning)))
    (insert (if key
                (yeah-tr "API key: configured")
              (propertize (yeah-tr "API key: not configured — paste it in the settings")
                          'face 'warning))
            "\n\n")
    (if key
        (yeah-splash--insert-button (yeah-tr "  Open the agent  ")
                                    #'yeah-splash--continue t 'agent)
      (yeah-splash--insert-button (yeah-tr "  Set up the key  ")
                                  #'yeah-splash--wizard-open t 'key))
    (insert "\n\n")
    ;; Every label on the screen names a different action: a row that
    ;; repeated the primary button drew two «Открыть агента», and the
    ;; dead twin ate the taps (the walk of 2026-12-21, v0.41).
    (if key
        (yeah-splash--button-row
         (yeah-tr "  Settings  ") #'yeah-settings-open
         (yeah-tr "  Provider and models  ") #'yeah-splash--wizard-open
         'settings 'provider)
      (yeah-splash--button-row
       (yeah-tr "  Open the agent  ") #'yeah-splash--continue
       (yeah-tr "  Settings  ") #'yeah-settings-open
       'agent 'settings))
    (insert "\n\n")
    (yeah-splash--button-row
     (yeah-tr "  Theme  ") #'yeah-mobile--theme-toggle
     (yeah-tr "  Update the agent  ") #'yeah-update-run
     'theme 'update)
    (insert "\n\n")
    (yeah-splash--button-row
     (yeah-tr "  Diagnostics  ") #'yeah-splash--doctor
     (yeah-tr "  Backup  ") #'yeah-splash--backup-open
     'diagnostics 'backup)
    (insert "\n\n")
    (yeah-splash--insert-button (yeah-tr "  Project  ")
                                #'yeah-splash--open-project
                                nil 'project)
    (insert "\n\n")
    (insert (propertize (yeah-tr "The key lives in settings.el and is sent nowhere.")
			'face '(:height 0.9)) "\n")
    (insert (propertize (yeah-tr "© 2026 Petr Kosov · Yeah · Apache 2.0")
			'face '(:height 0.9))))
  ;; The dashboard opens at its top: the logo is the first thing
  ;; the person names, and a small screen that starts at the bottom
  ;; of the render answers with a screen the person cannot
  ;; recognize (the walk of 2026-12-22 -- the start showed the key
  ;; note, not the logo).
  (goto-char (point-min))
  (when (window-live-p (selected-window))
    (set-window-start (selected-window) (point-min)))
  (setq buffer-read-only t))

(defun yeah-splash-run ()
  "Show the Yeah Mobile dashboard."
  (yeah-splash--ensure-directories)
  ;; The UI is a clean -Q Emacs.  The generated init does not load
  ;; settings.el; the splash owns that first read, so the key line and
  ;; the C-SPC ownership answer for the settings that are really there.
  (when (fboundp 'yeah-look-enable)
    (condition-case nil
        (yeah-look-enable)
      (error nil)))
  (yeah-splash--load-settings)
  (if (display-graphic-p)
      (yeah-splash-show)
    (yeah-mobile--setup)))

(provide 'yeah-splash)
;;; yeah-splash.el ends here
