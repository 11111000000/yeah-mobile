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
(require 'yeah-i18n)
(require 'yeah-touch)

(declare-function yeah-mobile--settings-replace-line "yeah-splash" (pattern new-line))
(declare-function yeah-splash--wizard-open "yeah-splash" ())
(declare-function yeah-splash--settings "yeah-splash" ())
(declare-function yeah-splash--settings-reset "yeah-splash" ())
(declare-function yeah-splash--open-project "yeah-splash" ())

(defun yeah-settings--rows ()
  "Return the rows of the settings screen: label, value reader, cycler.
The labels are literal keys of the catalog, translated at render
time, never at load; the value readers answer translated labels of
their own."
  (list (list (yeah-tr "Theme") 'yeah-settings--theme-value
              'yeah-mobile--theme-toggle 'theme)
        (list (yeah-tr "Long-press (s)") 'yeah-settings--delay-value
              'yeah-settings--delay-cycle 'long-press)
        (list (yeah-tr "Progress notifications") 'yeah-settings--notify-value
              'yeah-settings--notify-cycle 'notifications)
        (list (yeah-tr "Journal") 'yeah-settings--journal-value
              'yeah-settings--journal-cycle 'logs)
        (list (yeah-tr "Language") 'yeah-settings--language-value
              'yeah-settings--language-cycle 'language)))

(defvar yeah-settings--origin nil
  "The buffer the settings screen was opened over.")

(defun yeah-settings--theme-value ()
  "Return the label of the active theme."
  (if (member 'modus-vivendi custom-enabled-themes)
      (yeah-tr "dark") (yeah-tr "light")))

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
      (yeah-tr "on") (yeah-tr "off")))

(defun yeah-settings--notify-cycle ()
  "Toggle the turn-end notification and persist the choice."
  (setq yeah-mobile--notify-turn-end-enabled
        (not yeah-mobile--notify-turn-end-enabled))
  (yeah-mobile--settings-replace-line
   "^(setq yeah-mobile--notify-turn-end-enabled .*)$"
   (format "(setq yeah-mobile--notify-turn-end-enabled %S)"
           yeah-mobile--notify-turn-end-enabled)))

(defun yeah-settings--journal-value ()
  "Return the label of the active journal preset."
  (pcase (if (boundp 'yeah-journal-preset)
             yeah-journal-preset
           'minimal)
    ('conversation (yeah-tr "conversation"))
    ('audit (yeah-tr "audit"))
    (_ (yeah-tr "minimal"))))

(defun yeah-settings--journal-cycle ()
  "Cycle the journal preset and persist the choice."
  (require 'yeah-journal nil t)
  (let* ((current (if (boundp 'yeah-journal-preset)
                      yeah-journal-preset
                    'minimal))
         (next (pcase current
                 ('minimal 'conversation)
                 ('conversation 'audit)
                 (_ 'minimal))))
    (setq yeah-journal-preset next)
    (when (fboundp 'yeah-journal-set-preset)
      (yeah-journal-set-preset next))
    (yeah-mobile--settings-replace-line
     "^(setq yeah-journal-preset .*)$"
     (format "(setq yeah-journal-preset '%S)" next))))

(defun yeah-settings--language-value ()
  "Return the label of the active interface language."
  (if (eq (yeah-i18n-language) 'ru) (yeah-tr "Russian") (yeah-tr "English")))

(defun yeah-settings--language-cycle ()
  "Hand the interface to the other language and persist the choice.
The surfaces read the setting at render time: the row's own action
redraws the settings screen, the tool bar rebuilds by the one proven
order, and the other screens pick the language up at their next
open.  The agent's answer language follows the same setting from the
next run."
  (let ((next (if (eq (yeah-i18n-language) 'ru) 'en 'ru)))
    (setq yeah-language next)
    (yeah-mobile--settings-replace-line
     "^(setq yeah-language .*)$"
     (format "(setq yeah-language '%S)" next))
    (yeah-touch--refresh-tool-bar)))

(defun yeah-settings--row (label value action action-id)
  "Insert one settings row: LABEL, a VALUE button running ACTION."
  (insert (propertize label 'read-only t))
  (insert "  ")
  (yeah-touch--insert-button
   (format "  %s  "
           (yeah-actions-label action-id value 'yeah-actions-icon nil))
   'face '(:inherit yeah-touch-button :height 1.2)
   'action (lambda (_)
             (funcall action)
             (yeah-settings-open)))
  (insert "\n\n"))

(defun yeah-settings-close ()
  "Return from settings to the buffer that opened it."
  (interactive)
  (let ((origin yeah-settings--origin)
        (self (current-buffer)))
    (if (and (buffer-live-p origin)
             (not (eq origin self)))
        (progn
          (switch-to-buffer origin)
          (kill-buffer self))
      (message (yeah-tr "Settings opened without a previous screen")))))

(defun yeah-settings-open ()
  "Open the visual settings screen of Yeah Mobile."
  (interactive)
  (let ((buffer (get-buffer-create "*Yeah настройки*")))
    (unless (equal (buffer-name (current-buffer)) "*Yeah настройки*")
      (setq yeah-settings--origin (current-buffer)))
    (with-current-buffer buffer
      ;; Close means return to the screen that opened settings.  The
      ;; button is shown only when that screen still exists; the last
      ;; window never carries a fake close.
      (let ((closeable (and (buffer-live-p yeah-settings--origin)
                            (not (eq yeah-settings--origin buffer)))))
        (setq-local header-line-format
                    (concat
                     (propertize (yeah-tr "Settings") 'face 'mode-line-emphasis)
                     (yeah-touch--header-strip)
                     (when closeable
                       (yeah-touch--close-button
                        #'yeah-settings-close nil 5)))))
      (let ((inhibit-read-only t))
        (erase-buffer)
        (setq-local text-conversion-style t)
        (setq-local touch-screen-display-keyboard t)
        (insert (propertize (yeah-tr "Settings\n\n")
                            'face '(:height 1.6 :weight bold)
                            'read-only t 'front-sticky t))
        (pcase-dolist (`(,label ,value ,action ,action-id)
                       (yeah-settings--rows))
          (yeah-settings--row
           label
           (condition-case nil (funcall value) (error "?"))
           action action-id))
        (insert (yeah-tr "More:\n\n"))
        (yeah-touch--insert-button
         (format "  %s  "
                  (yeah-actions-label
                  'key (string-trim
                        (yeah-tr "  Wizard (key, host, models)  "))
                  'yeah-actions-icon nil))
         'face '(:inherit yeah-touch-button :height 1.2)
         'action (lambda (_) (yeah-splash--wizard-open)))
        (insert "\n\n")
        (yeah-touch--insert-button
         (format "  %s  "
                  (yeah-actions-label
                  'write (string-trim
                         (yeah-tr "  Settings file (elisp)  "))
                  'yeah-actions-icon nil))
         'face '(:inherit yeah-touch-button :height 1.2)
         'action (lambda (_) (yeah-splash--settings)))
        (insert "  ")
        (yeah-touch--insert-button
         (format "  %s  "
                  (yeah-actions-label
                  'refresh (string-trim (yeah-tr "  Fresh settings  "))
                  'yeah-actions-icon nil))
         'face '(:inherit yeah-touch-button :height 1.2)
         'action (lambda (_) (yeah-splash--settings-reset)))
        (insert "\n\n")
        (yeah-touch--insert-button
         (format "  %s  "
                  (yeah-actions-label
                  'project (string-trim (yeah-tr "  Project  "))
                  'yeah-actions-icon nil))
         'face '(:inherit yeah-touch-button :height 1.2)
         'action (lambda (_) (yeah-splash--open-project)))
        (insert "\n\n")
        (insert (propertize (yeah-tr "Every choice applies at once and is written\nto settings.el.\n")
                            'face '(:height 0.9) 'read-only t)))
      (setq buffer-read-only t)
      (goto-char (point-min)))
    (switch-to-buffer buffer)
    buffer))

;;; The keyboard policy of the phone ----------------------------------
;;
;; The two sections below carry the defects of the v0.69 journal:
;; the layout switch (C-\) and the answer of a read-only surface to
;; a keystroke.  Both are mobile-only by nature, so they ride this
;; module -- which init loads on every start -- and reach an
;; installed phone with a payload update, without the APK.

(defgroup yeah-settings nil
  "The keyboard and screen policy of the phone."
  :group 'yeah)

;;; The layout switch, preloaded --------------------------------------
;;
;; The journal of v0.69 (lines 17-18): «toggle-input-method:
;; Recursive use of `toggle-input-method'» and «Loading
;; quail/cyrillic...done», with the first Russian letters answering
;; «undefined».
;;
;; The mechanism, read on the port's own lisp (build/emacs):
;; `toggle-input-method' (international/mule-cmds.el:1551) sets the
;; guard `toggle-input-method-active' and then, when no default names
;; the layout, READS INPUT inside its own dynamic extent:
;; `read-input-method-name' (mule-cmds.el:1579-1586) opens a
;; completing prompt with `enable-recursive-minibuffers' bound to t
;; (mule-cmds.el:1466-1476, the comment there names the minibuffer
;; change of input method on purpose).  A second press of C-\ while
;; that prompt waits -- the hardware auto-repeat of the phone, or a
;; thumb that pressed again because nothing visibly happened --
;; re-enters the command through the global "\C-\\"
;; (mule-cmds.el:164), and the guard answers «Recursive use».  The
;; activation never completed, so the layout stayed dead and the
;; next Russian keys echoed «undefined»; a later press walked the
;; cold road again and printed «Loading quail/cyrillic...done» after
;; the error -- the order of the journal lines.
;;
;; The repair closes both roads the toggle walks cold: the Cyrillic
;; package rides loaded from the start of the app, and
;; `default-input-method' names the layout, so C-\ is a two-state
;; flip -- activate, deactivate -- with no prompt and no load inside
;; the guarded extent.  A flip cannot recurse through a road it no
;; longer walks.  What the phone sends for the letters of the SYSTEM
;; layout and why a special buffer echoes them as «undefined» is the
;; roadmap's question, not this defect:
;; docs/KEYBOARD-ROADMAP-2026-12-28.md names it.

(defcustom yeah-settings-layout-method 'russian-computer
  "The input method C-\\ switches to on the phone, or nil for the prompt.
The value names a quail package of `input-method-alist'; the
Cyrillic packs ride `leim/leim-list.el' of the port, and
`russian-computer' is the ЙЦУКЕН computer layout."
  :type '(choice (const :tag "no default (Emacs prompts)" nil)
                 (symbol :tag "quail package"))
  :group 'yeah-settings)

(defun yeah-settings-prepare-layout ()
  "Load the quail road of the layout switch before the first press.
Idempotent: a `default-input-method' the person set in settings.el
or by hand wins over the phone's default, and a second call loads
nothing new.  On a system without the Cyrillic package (the checks
run on the host too) the loads answer nil and the function says no
more than that."
  (let ((inhibit-message t))
    (require 'quail nil t)
    (when yeah-settings-layout-method
      ;; the pack libraries the leim entry names for the method: the
      ;; activation loads them anyway; loading them here is the whole
      ;; of the difference between a cold first press and a warm
      ;; flip.  When the leim list has not registered the method, the
      ;; Cyrillic pack of the phone's default is the road it names.
      (let ((slot (assoc (format "%s" yeah-settings-layout-method)
                         input-method-alist)))
        (if slot
            (dolist (lib (nthcdr 5 slot))
              (when (stringp lib)
                (load lib t t)))
          (load "quail/cyrillic" t t)))
      (when (and (boundp 'default-input-method)
                 (null default-input-method)
                 (symbolp yeah-settings-layout-method)
                 ;; only a method the leim list really registered: an
                 ;; unregistered name would turn the flip into a
                 ;; "Can't activate input method" error instead of a
                 ;; prompt.
                 (assoc (format "%s" yeah-settings-layout-method)
                        input-method-alist))
        (setq default-input-method yeah-settings-layout-method)))))

(yeah-settings-prepare-layout)

;;; The answer of a read-only surface ---------------------------------
;;
;; The journal of v0.69 named «byte-code: Buffer is read-only:
;; #<buffer *Yeah Approval*>»: a tap on the field of the question
;; raised the keyboard, the letter reached the read-only view, and
;; the insert barfed (`self-insert-command' calls
;; `barf-if-buffer-read-only', src/cmds.c and src/buffer.c:4160; the
;; «byte-code:» prefix is a compiled function on the road -- on the
;; phone, quail's `quail-self-insert-command' of
;; lisp/international/quail.el:1613 inserting through
;; `quail-update-translation' at :1597).  Each echo killed the press
;; the person made.
;;
;; The surfaces answer with buttons; a letter that names no button
;; must say so in words and touch nothing.  `[remap
;; self-insert-command]' catches both roads at once: the command
;; Emacs auto-binds for an ordinary key (keyboard.c remaps through
;; `command-remapping' at :11863-11868) and the quail road that runs
;; the same command through the compiled function.
;; `delete-backward-char' joins for the roads that reach it at all:
;; special surfaces bind DEL to the scroll, and the remap is the
;; cheap insurance.  The answer keys of the view -- o, s, p, a, r,
;; d, l -- ride the same maps as direct bindings and stay untouched:
;; the keyboard keeps the buttons of the screen.

(defcustom yeah-settings-quiet-keystroke-message
  "Answer with the buttons below"
  "What a read-only surface of Yeah Mobile answers a stray keystroke with."
  :type 'string
  :group 'yeah-settings)

(defun yeah-settings-quiet-keystroke ()
  "Answer the pressed key with words, touching nothing.
The command runs instead of `self-insert-command' in a read-only
surface, so a letter aimed at no button reads as a refusal with a
sentence, never as an error."
  (interactive)
  (message "%s" yeah-settings-quiet-keystroke-message))

(defun yeah-settings-install-quiet-keys ()
  "Make the read-only surfaces of the phone answer letters with words.
Idempotent; every named map takes the two remap bindings.  The
hooks below call it when the views of the kernel arrive, and the
call at the end covers the start of the phone, where `yeah' loads
before this module."
  (dolist (map-name '(yeah-approval-mode-map
                      yeah-approvals-list-mode-map
                      yeah-grants-mode-map))
    (when (boundp map-name)
      (let ((map (symbol-value map-name)))
        (when (keymapp map)
          (define-key map [remap self-insert-command]
            #'yeah-settings-quiet-keystroke)
          (define-key map [remap delete-backward-char]
            #'yeah-settings-quiet-keystroke))))))

(with-eval-after-load 'yeah-approval-ui
  (yeah-settings-install-quiet-keys))

(with-eval-after-load 'yeah-grants-ui
  (yeah-settings-install-quiet-keys))

(yeah-settings-install-quiet-keys)

(provide 'yeah-settings)
;;; yeah-settings.el ends here
