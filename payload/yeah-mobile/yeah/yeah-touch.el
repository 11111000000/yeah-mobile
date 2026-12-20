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
;; Tool bar icons are placeholders from etc/images; the button set is
;; an owner decision and may grow into per-mode compositions.

;;; Code:

(require 'cl-lib)
(require 'easymenu)
(require 'subr-x)

(declare-function yeah-journal-cancel-command "yeah-journal" ())

(defun yeah-mobile--journal-buffer ()
  "Return a live Yeah journal buffer, the selected one first."
  (or (and (derived-mode-p 'yeah-journal-mode) (current-buffer))
      (cl-find-if (lambda (buffer)
                    (and (buffer-live-p buffer)
                         (with-current-buffer buffer
                           (derived-mode-p 'yeah-journal-mode))))
                  (buffer-list))))

(defun yeah-mobile-agent-command ()
  "Return to the agent: the current session fills the screen.
The session the person was reading -- or the last one of the
project, when this Emacs holds none yet -- shows in the main
window of the layout, from any buffer the phone happens to open."
  (interactive)
  (if-let* ((buffer (yeah-mobile--journal-buffer)))
      (yeah-layout-show buffer t)
    (yeah-attached)))

(defun yeah-mobile-input-command ()
  "Toggle the composer of the current session.
The input follows the session: from a foreign buffer the agent
comes back first, and the toggle lands on its composer."
  (interactive)
  (if (derived-mode-p 'yeah-journal-mode)
      (yeah-journal-toggle-composer-command)
    (if-let* ((buffer (yeah-mobile--journal-buffer)))
        (with-current-buffer buffer
          (yeah-journal-toggle-composer-command))
      (yeah-mobile-agent-command))))

(defun yeah-mobile--send-enabled-p ()
  "Return non-nil when the toolbar's Send has a draft to send."
  (and (derived-mode-p 'yeah-compose-mode)
       (boundp 'yeah-compose--sent)
       (not yeah-compose--sent)))

(defun yeah-mobile-context-menu (menu menu-prefix)
  "Append the Yeah section to the touch context MENU.
The tools the toolbar gave up -- the zoom, the theme, the doctor,
the backup -- live here, one section among the editing verbs."
  (define-key-after menu [yeah-sep] menu-separator menu-prefix)
  (define-key-after menu [yeah-zoom-in]
    '(menu-item "Крупнее" text-scale-increase) 'yeah-sep)
  (define-key-after menu [yeah-zoom-out]
    '(menu-item "Мельче" text-scale-decrease) 'yeah-zoom-in)
  (define-key-after menu [yeah-theme]
    '(menu-item "Тема" yeah-mobile--theme-toggle) 'yeah-zoom-out)
  (define-key-after menu [yeah-doctor]
    '(menu-item "Диагностика" yeah-doctor-ui-open) 'yeah-theme)
  (define-key-after menu [yeah-backup]
    '(menu-item "Резервная копия" yeah-splash--backup-open) 'yeah-doctor)
  menu)

(defvar yeah-touch--tool-bar-map
  (let ((map (make-sparse-keymap)))
    ;; Icons are the Yeah Mobile set shipped in assets/etc/images/yeah:
    ;; drawn for the phone instead of the stock desktop placeholders.
    ;; The set is global since i199 -- the agent is reachable from the
    ;; splash, from the settings, from anywhere, not only from the
    ;; journal the old buffer-local map served.
    (tool-bar-local-item "yeah/yeah-agent" #'yeah-mobile-agent-command
                         'agent map)
    (tool-bar-local-item "yeah/yeah-sessions" #'yeah-sidebar-toggle
                         'sessions map)
    (tool-bar-local-item "yeah/yeah-compose" #'yeah-mobile-input-command
                         'input map)
    (tool-bar-local-item "yeah/yeah-send" #'yeah-compose-send 'send map
                         :enable '(yeah-mobile--send-enabled-p))
    (tool-bar-local-item "yeah/yeah-stop" #'yeah-journal-cancel-command
                         'stop map)
    ;; Long-press is reserved for drag selection, so the context menu
    ;; gets its own button.
    (tool-bar-local-item "yeah/yeah-menu" #'context-menu-open 'menu map)
    map))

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
     :body "Ответ готов — ход завершён."
     :urgency 'normal)))

(when (eq window-system 'android)
  ;; A phone screen reads better without the desktop mode-line
  ;; furniture (the walk of 2026-12-19).
  (setopt mode-line-compact t)

  ;; The observer lives with the touch layer: it is the mobile
  ;; integration point of the events kernel.
  (add-hook 'yeah-events-write-functions #'yeah-mobile--notify-turn-end)

  ;; Tool bar under the thumb plus on-screen Ctrl/Shift/Meta keys.
  (tool-bar-mode 1)
  (modifier-bar-mode 1)
  (when (boundp 'tool-bar-position)
    (setopt tool-bar-position 'bottom))

  ;; Pixel scrolling for touch gestures.
  (pixel-scroll-precision-mode 1)
  (setq touch-screen-precision-scroll t)

  ;; The context menu without a right mouse button.
  (context-menu-mode 1)

  ;; Typing replaces the selection, like Android text fields.
  (delete-selection-mode 1)

  ;; Key hints for chords assembled through the modifier bar.
  (which-key-mode 1)

  ;; Finger selection: whole words, resumable, with an echo-area
  ;; preview of the line around point.
  (setq touch-screen-word-select t
        touch-screen-extend-selection t
        touch-screen-preview-select t
        touch-screen-delay 0.5)

  ;; The port intercepts C-SPC before the input method, so set-mark
  ;; works out of the box; C-; is the fallback for keyboards and
  ;; input methods that hide the chord.
  (define-key key-translation-map (kbd "C-;") (kbd "C-SPC"))

  ;; The agent tool bar everywhere: one global set, the same six
  ;; buttons in the journal, in the settings, on the splash.
  (setq-default tool-bar-map yeah-touch--tool-bar-map)
  (add-hook 'context-menu-functions #'yeah-mobile-context-menu)

  ;; Prompt composer: the system input method (swipe, voice,
  ;; prediction) and the keyboard raised at once.  The default
  ;; `text-conversion-style' is nil, which disables the input method
  ;; entirely, so composition buffers opt in explicitly.
  (add-hook 'yeah-compose-mode-hook
            (lambda ()
              (setq-local text-conversion-style t)
              (setq-local touch-screen-display-keyboard t))))

(provide 'yeah-touch)
;;; yeah-touch.el ends here
