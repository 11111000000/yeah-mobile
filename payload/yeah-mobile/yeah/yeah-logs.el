;;; yeah-logs.el --- message, error and warning views -*- lexical-binding: t; -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.
;;
;; Yeah is free software: you can redistribute it and/or modify
;; it under the terms of the Apache License, Version 2.0.

;;; Commentary:
;;
;; The phone has no C-h m and no *Messages* hunt: the person who is
;; told "the error is in the messages" needs a tap that lands there.
;; One toolbar button opens a short list -- Сообщения, Ошибки,
;; Предупреждения -- and each answer is a screen: the whole journal,
;; or the error lines and the warning lines read out of it.  The
;; views are copies, never the live *Messages*: the journal stays
;; append-only, and a screen a finger can close is the phone's shape.
;;
;; The classification is the one Emacs itself keeps: the `severity'
;; text property of a message names `error' and `warning' when the
;; display attached one, and the plain words of the line answer when
;; the property is absent -- the timer bell of 2026-12-29 wrote
;; «Error running timer: (wrong-type-argument windowp ...)» with no
;; property at all, and the person deserves to find it by the word.

;;; Code:

(require 'cl-lib)
(require 'subr-x)
(require 'yeah-i18n)
(require 'yeah-faces)
(require 'yeah-layout)

(declare-function yeah-touch--close-button "yeah-touch"
                  (&optional command label columns))
(declare-function yeah-touch--close-window "yeah-touch" (window))
(declare-function yeah-touch--header-button "yeah-touch"
                  (label command &optional face))
(declare-function yeah-touch--header-action-button "yeah-touch"
                  (action label command &optional face))
(declare-function yeah-touch--verb-icon "yeah-touch" (kind))
(declare-function yeah-touch--command-menu-open "yeah-touch"
                  (title groups &optional target))

(defgroup yeah-logs nil
  "Message, error and warning views of the phone."
  :group 'yeah)

(defun yeah-logs--kinds ()
  "Return the three views the logs button opens: plist per kind.
The titles and intros are literal keys of the catalog, translated
at render time, never at load."
  (list (list 'messages :title (yeah-tr "Messages") :buffer "*Yeah: messages*"
              :intro (yeah-tr "The Emacs message log — the latest *Messages* entries."))
        (list 'errors :title (yeah-tr "Errors") :buffer "*Yeah: errors*"
              :intro (yeah-tr "Journal lines marked as an error or the word Error."))
        (list 'warnings :title (yeah-tr "Warnings") :buffer "*Yeah: warnings*"
              :intro (yeah-tr "Journal lines marked as a warning or the word Warning."))))

(defconst yeah-logs--error-patterns
  '("^Error\\b" "\\berror:" "Wrong type argument" "Wrong value type"
    "Wrong number of arguments" "Args out of range" "void-function"
    "void-variable" "invalid-function" "end-of-file" "file-missing"
    "No such file or directory" "Stack overflow" "Info loss"
    "Lisp nesting exceeds" "unibyte")
  "Words that name an error in a line the severity property did not mark.")

(defconst yeah-logs--warning-patterns
  '("^Warning\\b" "\\bwarning:" "obsolete" "free variable"
    "not known to be defined" "Unused lexical" "reversed arguments"
    "is deprecated")
  "Words that name a warning in a line the severity property did not mark.")

(defun yeah-logs--entries ()
  "Return the entries of *Messages* as (TEXT . SEVERITY) pairs, oldest first.
An entry begins at a line that starts at column zero; the indented
lines of a backtrace or a wrapped message join their entry.  The
truncation separators of the messages buffer name no entry.  The
severity is the `severity' text property of the entry's first
character, nil when the display attached none."
  (when-let* ((buffer (get-buffer "*Messages*")))
    (with-current-buffer buffer
      (let (entries)
        (save-excursion
          (goto-char (point-min))
          (while (not (eobp))
            (let ((start (point))
                  (separator (looking-at-p "^---")))
              (forward-line 1)
              (while (and (not (eobp))
                          (looking-at-p "^[ \t]"))
                (forward-line 1))
              (unless separator
                (let ((text (string-trim-right
                             (buffer-substring-no-properties start (point)))))
                  (unless (string-empty-p text)
                    (push (cons text (get-text-property start 'severity))
                          entries)))))))
        (nreverse entries)))))

(defun yeah-logs--entry-severities (severity)
  "Return SEVERITY as a list of symbols, nil for no property."
  (cond ((null severity) nil)
        ((listp severity) severity)
        (t (list severity))))

(defun yeah-logs--entry-kind (text severity)
  "Return `error', `warning' or nil for an entry of TEXT and SEVERITY.
The property answers first -- it is what Emacs itself knows; the
words answer when the property is absent, and an error word outranks
a warning word: «Error running timer» is an error whatever else the
line names."
  (let ((severities (yeah-logs--entry-severities severity)))
    (cond
     ((memq 'error severities) 'error)
     ((memq 'warning severities) 'warning)
     ((seq-some (lambda (p) (string-match-p p text))
                yeah-logs--error-patterns)
      'error)
     ((seq-some (lambda (p) (string-match-p p text))
                yeah-logs--warning-patterns)
      'warning))))

(defun yeah-logs--collect (kind)
  "Return the entry texts of *Messages* that answer to KIND.
KIND is `messages' for every entry, `errors' or `warnings' for the
entries the classifier names so."
  (let ((entries (yeah-logs--entries)))
    (cond
     ((eq kind 'messages) (mapcar #'car entries))
     (t
      (let ((wanted (if (eq kind 'errors) 'error 'warning)))
        (cl-loop for (text . severity) in entries
                 when (eq (yeah-logs--entry-kind text severity) wanted)
                 collect text))))))

(define-derived-mode yeah-logs-mode special-mode "Yeah-Logs"
  "A read-only view of the messages, the errors or the warnings."
  (setq-local mode-line-format (list "%b" " " mode-line-position))
  (yeah-faces-adopt))

(defun yeah-logs--render (kind)
  "Fill the buffer of KIND with its entries and return the buffer."
  (let* ((spec (cdr (assq kind (yeah-logs--kinds))))
         (title (plist-get spec :title))
         (buffer-name (plist-get spec :buffer))
         (intro (plist-get spec :intro))
         (entries (yeah-logs--collect kind))
         (buffer (get-buffer-create buffer-name)))
    (with-current-buffer buffer
      (yeah-logs-mode)
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert (format "%s · %d\n" title (length entries)))
        (insert (propertize (format "%s\n\n" intro)
                            'face 'yeah-faces-metadata))
        (if entries
            (dolist (entry entries)
              (insert (propertize entry 'face
                                  (cond ((eq kind 'errors) 'yeah-faces-error)
                                        ((eq kind 'warnings) 'yeah-faces-warning)
                                        (t 'default)))
                      "\n\n"))
          (insert (propertize
                   (format (yeah-tr "Empty: no %s found in the journal.\n")
                           (downcase title))
                   'face 'yeah-faces-metadata)))
        (goto-char (point-min))
        (setq header-line-format
              (list (propertize title 'face 'mode-line-emphasis)
                    "  "
                    (when (fboundp 'yeah-touch--header-action-button)
                      (yeah-touch--header-action-button
                       'refresh (yeah-tr "Refresh")
                       (lambda () (interactive) (yeah-logs-show kind))))
                    (when (fboundp 'yeah-touch--close-button)
                      (yeah-touch--close-button #'yeah-logs-close)))))
      buffer)))

;;;###autoload
(defun yeah-logs-show (kind)
  "Show the logs view of KIND (`messages', `errors' or `warnings')."
  (interactive
   (list (intern (completing-read "Logs view: " '("messages" "errors" "warnings")
                                  nil t))))
  (unless (assq kind (yeah-logs--kinds))
    (user-error "yeah-logs: unknown view %S" kind))
  (let ((buffer (yeah-logs--render kind)))
    (yeah-layout-show buffer t)
    buffer))

;;;###autoload
(defun yeah-logs-messages ()
  "Show the whole message journal."
  (interactive)
  (yeah-logs-show 'messages))

;;;###autoload
(defun yeah-logs-errors ()
  "Show the error lines of the message journal."
  (interactive)
  (yeah-logs-show 'errors))

;;;###autoload
(defun yeah-logs-warnings ()
  "Show the warning lines of the message journal."
  (interactive)
  (yeah-logs-show 'warnings))

;;;###autoload
(defun yeah-logs-close ()
  "Leave the logs view: the window goes when it is closable, the
buffer is buried when it must stay."
  (interactive)
  (let ((self (current-buffer)))
    (or (and (fboundp 'yeah-touch--close-window)
             (yeah-touch--close-window (get-buffer-window self)))
        (bury-buffer))))

;;;###autoload
(defun yeah-logs-menu ()
  "Open the logs list of the toolbar button.
The one button the owner asked for on 2026-12-29: messages, errors
and warnings are three answers of one question, not three buttons."
  (interactive)
  (unless (fboundp 'yeah-touch--command-menu-open)
    (require 'yeah-touch nil t))
  (if (fboundp 'yeah-touch--command-menu-open)
      (yeah-touch--command-menu-open
       (yeah-tr "Logs")
       (list (cons (yeah-tr "Journal")
                   (list (list (yeah-tr "Messages")
                               'yeah-logs-messages 'logs)
                         (list (yeah-tr "Errors")
                               'yeah-logs-errors 'diagnostics)
                         (list (yeah-tr "Warnings")
                               'yeah-logs-warnings 'warning))))
       nil)
    (yeah-logs-messages)))

(provide 'yeah-logs)
;;; yeah-logs.el ends here
