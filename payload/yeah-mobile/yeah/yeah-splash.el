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
(require 'yeah-update)

(defvar yeah-splash--done nil)

(defconst yeah-splash--brand "#3D3D6B"
  "The brand colour of Yeah Mobile: the disc of the logo.")

(defconst yeah-splash--brand-dark "#2B2B4D"
  "The pressed and edge variant of the brand colour.")

(defvar yeah-splash--button-primary-face
  `(:height 1.6 :weight bold
            :foreground "white"
            :background ,yeah-splash--brand
            :box (:line-width 2 :color ,yeah-splash--brand-dark
                              :style released-button))
  "The face of the main action: a filled brand button.
The splash sets an explicit face on every button, and an explicit
face replaces the `button' face a text button would otherwise
inherit -- so the button look lives here, not in the theme.")

(defvar yeah-splash--button-face
  `(:height 1.4
            :box (:line-width 1 :color ,yeah-splash--brand))
  "The face of a secondary action: an outlined brand button.")

(defvar yeah-splash--button-hover-face
  `(:height 1.4 :foreground "white" :background ,yeah-splash--brand)
  "The face of a secondary action under the finger.")

(defvar yeah-splash--button-pressed-face
  `(:height 1.6 :weight bold
            :foreground "white"
            :background ,yeah-splash--brand-dark
            :box (:line-width 2 :color ,yeah-splash--brand-dark
                              :style pressed-button))
  "The face of the main action while pressed.")

(defun yeah-splash--insert-button (label action &optional primary-p)
  "Insert LABEL as a touch button that runs ACTION.
PRIMARY-P selects the filled brand style; the default is the
outlined one.  The mouse face mirrors the style so a press is
visible."
  (insert-button label
                 'face (if primary-p
                           yeah-splash--button-primary-face
                         yeah-splash--button-face)
                 'mouse-face (if primary-p
                                 yeah-splash--button-pressed-face
                               yeah-splash--button-hover-face)
                 'action (lambda (_) (funcall action))))

(defun yeah-splash--key-present-p ()
  "Non-nil when a non-empty API key is already configured."
  (and (boundp 'gptel-api-key)
       (stringp gptel-api-key)
       (not (string-empty-p gptel-api-key))))

(defun yeah-splash--version-line ()
  "One line of reference: the build, its date, Emacs and the machine."
  (format "Сборка %s%s · Emacs %s · %s%s"
          (if (boundp 'yeah-mobile-version)
              yeah-mobile-version
            "dev")
          (if (boundp 'yeah-mobile-built)
              (format " от %s" yeah-mobile-built)
            "")
          emacs-version
          (nth 0 (split-string system-configuration "-"))
          (let* ((id (and (fboundp 'yeah-update--installed-id)
                          (ignore-errors
                            (yeah-update--installed-id))))
                 (parts (and id (split-string id))))
            (if (and parts (>= (length (car parts)) 7))
                (format " · payload %s от %s"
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
  "Leave the splash screen and run the agent setup."
  (interactive)
  (unless yeah-splash--done
    (setq yeah-splash--done t)
    (let ((buffer (get-buffer "*splash*")))
      (when buffer
	(kill-buffer buffer)))
    (yeah-mobile--setup)))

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
          (with-temp-file settings (insert updated)))
      (with-temp-file settings (insert new-line "\n")))))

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
    (insert (propertize "Ключ API z.ai\n\nВставьте ключ в строку ниже и нажмите кнопку:\n\n"
                        'read-only t 'front-sticky t 'rear-sticky t))
    (setq yeah-splash--key-start (point-marker))
    (insert (or key ""))
    (setq yeah-splash--key-end (point-marker))
    (insert "\n\n")
    (yeah-splash--insert-button
     "  Сохранить и открыть агента  "
     #'yeah-splash--key-form-save
     t)
    (insert "\n\n")
    (insert-button "  Файл настроек…  "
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
        (message "Ключ пустой")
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
	 "^(load-theme " "(load-theme 'modus-operandi t)")
	(message "Светлая тема (Modus Operandi)"))
    (mapc #'disable-theme custom-enabled-themes)
    (load-theme 'modus-vivendi t)
    (yeah-mobile--settings-replace-line
     "^(load-theme " "(load-theme 'modus-vivendi t)")
    (message "Тёмная тема (Modus Vivendi)")))

(defun yeah-splash--doctor ()
  "Open the diagnostics of the local Yeah runtime."
  (interactive)
  (if (fboundp 'yeah-doctor-ui-open)
      (yeah-doctor-ui-open)
    (message "Doctor недоступен в этой сборке")))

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
      (message "Сначала выберите папку резервных копий"))
     ((not (file-exists-p settings))
      (message "settings.el ещё не создан"))
     (t
      (copy-file settings
                 (expand-file-name "yeah-mobile-settings-backup.el" dir)
                 t)
      (message "Копия сохранена в выбранную папку")))))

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
      (message "Сначала выберите папку резервных копий"))
     ((not (file-exists-p backup))
      (message "В папке нет yeah-mobile-settings-backup.el"))
     (t
      (copy-file backup settings t)
      (when (condition-case nil
                (progn (load settings nil t) t)
              (error nil))
        (when (stringp gptel-api-key)
          (setq gptel-api-key (string-trim gptel-api-key)))
        (when (and gptel-backend (fboundp 'gptel-backend-key))
          (setf (gptel-backend-key gptel-backend) gptel-api-key))
        (message "Настройки восстановлены и загружены"))))))

(defun yeah-splash--backup-open ()
  "Open the backup dashboard."
  (interactive)
  (switch-to-buffer (get-buffer-create "*Backup*"))
  (let ((inhibit-read-only t))
    (erase-buffer)
    (insert "Резервная копия ключа и настроек\n\n")
    (insert "settings.el переезжает вместе с приложением при\n")
    (insert "обновлениях, но удаляется при uninstall. Папка\n")
    (insert "резервных копий переживает всё.\n\n")
    (yeah-splash--insert-button "  1. Выбрать папку  "
                                #'yeah-splash--backup-request)
    (insert "\n\n")
    (yeah-splash--insert-button "  2. Сохранить копию  "
                                #'yeah-splash--backup-save)
    (insert "\n\n")
    (yeah-splash--insert-button "  3. Восстановить из папки  "
                                #'yeah-splash--backup-restore)
    (insert "\n\n")
    (insert "Выбранная папка появится в /content/storage.\n")
    (insert "Папку стоит выбрать одну и ту же на всю жизнь\n")
    (insert "устройства — например, Downloads/YeahMobile.\n"))
  (setq buffer-read-only t))

(defun yeah-splash-show ()
  "Display the Yeah Mobile dashboard in the selected window."
  (switch-to-buffer (get-buffer-create "*splash*"))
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
    (insert "Emacs для Android: агент Yeah и TLS в одном приложении.\n\n")
    (insert (yeah-splash--version-line) "\n")
    (insert (if key
                "Ключ API: настроен"
              (propertize "Ключ API: не настроен — вставьте его в настройках"
                          'face 'warning))
            "\n\n")
    (if key
        (progn
          (yeah-splash--insert-button "  Открыть агента  "
                                      #'yeah-splash--continue t)
          (insert "\n\n")
          (yeah-splash--insert-button "  Настройки ключа  "
                                      #'yeah-splash--settings))
      (progn
        (yeah-splash--insert-button "  Настройки ключа  "
                                    #'yeah-splash--settings t)
        (insert "\n\n")
        (yeah-splash--insert-button "  Открыть агента  "
                                    #'yeah-splash--continue)))
    (insert "\n\n")
    (yeah-splash--insert-button "  Диагностика  " #'yeah-splash--doctor)
    (insert "\n\n")
    (yeah-splash--insert-button "  Резервная копия  "
                                #'yeah-splash--backup-open)
    (insert "\n\n")
    (yeah-splash--insert-button "  Тема  "
                                #'yeah-mobile--theme-toggle)
    (insert "\n\n")
    (yeah-splash--insert-button "  Проект  "
                                #'yeah-splash--open-project)
    (insert "\n\n")
    (yeah-splash--insert-button "  Обновить  "
                                #'yeah-update-run)
    (insert "\n\n")
    (insert (propertize "Ключ хранится в settings.el и никуда не отправляется."
			'face '(:height 0.9)) "\n")
    (insert (propertize "© 2026 Пётр Косов · Yeah · Apache 2.0"
			'face '(:height 0.9))))
  (setq buffer-read-only t))

(defun yeah-splash-run ()
  "Show the Yeah Mobile dashboard."
  (yeah-splash--ensure-directories)
  (if (display-graphic-p)
      (yeah-splash-show)
    (yeah-mobile--setup)))

(provide 'yeah-splash)
;;; yeah-splash.el ends here
