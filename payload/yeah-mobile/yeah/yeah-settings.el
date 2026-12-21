;;; yeah-settings.el --- visual settings screen of Yeah Mobile -*- lexical-binding: t; -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.
;;
;; Yeah is free software: you can redistribute it and/or modify
;; it under the terms of the Apache License, Version 2.0.

;;; Commentary:
;;
;; The settings of the phone as buttons, not as a lisp file: one row
;; per setting, the current value on the button, a tap cycles the
;; value, applies it at once and writes settings.el with the same
;; atomic write the wizard uses.  The raw file stays one tap away for
;; the person who wants lisp; the walk of 2026-12-21 asked for a
;; screen a thumb can drive.

;;; Code:

(require 'cl-lib)

(declare-function yeah-mobile--settings-replace-line "yeah-splash" (pattern new-line))
(declare-function yeah-splash--wizard-open "yeah-splash" ())
(declare-function yeah-splash--settings "yeah-splash" ())
(declare-function yeah-splash--settings-reset "yeah-splash" ())
(declare-function yeah-splash--open-project "yeah-splash" ())

(defvar yeah-settings--rows
  '(("Тема" yeah-settings--theme-value yeah-mobile--theme-toggle)
    ("Клавиши C-SPC" yeah-settings--cspc-value yeah-settings--cspc-cycle)
    ("Long-press (с)" yeah-settings--delay-value yeah-settings--delay-cycle)
    ("Уведомления о ходе" yeah-settings--notify-value yeah-settings--notify-cycle))
  "The rows of the settings screen: label, value reader, cycler.")

(defun yeah-settings--theme-value ()
  "Return the label of the active theme."
  (if (member 'modus-vivendi custom-enabled-themes)
      "тёмная" "светлая"))

(defun yeah-settings--cspc-value ()
  "Return the label of the C-SPC owner."
  (if (and (boundp 'android-intercept-control-space)
           (eq android-intercept-control-space nil))
      "система: язык" "Emacs: set-mark"))

(defun yeah-settings--cspc-cycle ()
  "Hand C-SPC to the other side and persist the choice."
  (let ((next (if (and (boundp 'android-intercept-control-space)
                       (eq android-intercept-control-space nil))
                  t nil)))
    (setq android-intercept-control-space next)
    (yeah-mobile--settings-replace-line
     "^(setq android-intercept-control-space .*)$"
     (format "(setq android-intercept-control-space %S)" next))))

(defun yeah-settings--delay-value ()
  "Return the label of the long-press delay."
  (format "%.1f" (or (bound-and-true-p touch-screen-delay) 0.5)))

(defun yeah-settings--delay-cycle ()
  "Cycle the long-press delay and persist the choice."
  (let* ((current (or (bound-and-true-p touch-screen-delay) 0.5))
         (next (cond ((< current 0.35) 0.4)
                     ((< current 0.45) 0.5)
                     (t 0.3))))
    (setq touch-screen-delay next)
    (yeah-mobile--settings-replace-line
     "^(setq touch-screen-delay .*)$"
     (format "(setq touch-screen-delay %s)" next))))

(defun yeah-settings--notify-value ()
  "Return the label of the turn-end notification state."
  (if (and (boundp 'yeah-mobile--notify-turn-end-enabled)
           yeah-mobile--notify-turn-end-enabled)
      "включены" "выключены"))

(defun yeah-settings--notify-cycle ()
  "Toggle the turn-end notification and persist the choice."
  (setq yeah-mobile--notify-turn-end-enabled
        (not yeah-mobile--notify-turn-end-enabled))
  (yeah-mobile--settings-replace-line
   "^(setq yeah-mobile--notify-turn-end-enabled .*)$"
   (format "(setq yeah-mobile--notify-turn-end-enabled %S)"
           yeah-mobile--notify-turn-end-enabled)))

(defun yeah-settings--row (label value action)
  "Insert one settings row: LABEL, a VALUE button running ACTION."
  (insert (propertize label 'read-only t))
  (insert "  ")
  (insert-button (format "  %s  " value)
                 'face '(:height 1.2
                         :box (:line-width 1 :color "#3D3D6B"))
                 'action (lambda (_)
                           (funcall action)
                           (yeah-settings-open)))
  (insert "\n\n"))

(defun yeah-settings-open ()
  "Open the visual settings screen of Yeah Mobile."
  (interactive)
  (let ((buffer (get-buffer-create "*Yeah настройки*")))
    (with-current-buffer buffer
      ;; The road home in the header line: the screen had no visible
      ;; way out but the tool bar, and the person who taps looks at
      ;; the buffer, not the bar (the walk of 2026-12-21, v0.41).
      (setq-local header-line-format
                  (propertize " ← Назад на главную "
                              'face 'link
                              'mouse-face 'highlight
                              'keymap (let ((map (make-sparse-keymap)))
                                        (define-key map [header-line mouse-1]
                                                    (lambda ()
                                                      (interactive)
                                                      (require 'yeah-splash)
                                                      (yeah-splash-show)))
                                        map)))
      (let ((inhibit-read-only t))
        (erase-buffer)
        (setq-local text-conversion-style t)
        (setq-local touch-screen-display-keyboard t)
        (insert (propertize "Настройки\n\n"
                            'face '(:height 1.6 :weight bold)
                            'read-only t 'front-sticky t))
        (pcase-dolist (`(,label ,value ,action) yeah-settings--rows)
          (yeah-settings--row
           label
           (condition-case nil (funcall value) (error "?"))
           action))
        (insert "Ещё:\n\n")
        (insert-button "  Мастер (ключ, хост, модели)  "
                       'face '(:height 1.2
                               :box (:line-width 1 :color "#3D3D6B"))
                       'action (lambda (_) (yeah-splash--wizard-open)))
        (insert "\n\n")
        (insert-button "  Файл настроек (elisp)  "
                       'face '(:height 1.2
                               :box (:line-width 1 :color "#3D3D6B"))
                       'action (lambda (_) (yeah-splash--settings)))
        (insert "  ")
        (insert-button "  Новые настройки  "
                       'face '(:height 1.2
                               :box (:line-width 1 :color "#3D3D6B"))
                       'action (lambda (_) (yeah-splash--settings-reset)))
        (insert "\n\n")
        (insert-button "  Проект  "
                       'face '(:height 1.2
                               :box (:line-width 1 :color "#3D3D6B"))
                       'action (lambda (_) (yeah-splash--open-project)))
        (insert "\n\n")
        (insert (propertize "Каждый выбор сразу применяется и пишется\nв settings.el.\n"
                            'face '(:height 0.9) 'read-only t)))
      (setq buffer-read-only t)
      (goto-char (point-min)))
    (switch-to-buffer buffer)
    buffer))

(provide 'yeah-settings)
;;; yeah-settings.el ends here
