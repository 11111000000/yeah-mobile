;;; check-menu-bottom-window.el --- the menu is a bottom scratch window -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:
;;
;; The verifier of the claim `the-menu-is-a-bottom-scratch-window':
;; on the compact layout the journal/app menu opens as the one sheet
;; of the frame -- a band as wide as the frame, above the dock, never
;; a column beside the composer -- and never replaces the screen that
;; opened it; its header carries a single cross (no word Закрыть)
;; bound to the sheet's close; the cross closes the menu and leaves
;; the origin intact; the journal menu carries one «Написать» (not
;; the twin «Спросить») and a «Новая сессия»; the session list
;; creates a session from a body button, not a plus in the header
;; line.
;;
;; The owner walk of 2026-12-29 found the recursive menu replaced the
;; whole screen and its two close buttons (Закрыть and the cross)
;; answered nothing.  The menu is now a side window, not a recursive
;; edit, so the close is the composer-cross road the phone already
;; answers.
;;
;; Honest limit: a batch frame proves the window placement and the
;; keymap roads, not the finger on glass; the device smoke proves the
;; tap.
;;
;; Exit codes: 0 -- every invariant holds; 1 -- something does not.

;;; Code:

(require 'cl-lib)
(require 'yeah-touch)
(require 'yeah-session-list)

(defun check-menu--header-text (format)
  "Return the plain text of a header-line FORMAT."
  (mapconcat (lambda (part) (if (stringp part) part ""))
             (if (listp format) format (list format))
             ""))

(condition-case err
    (progn
      ;; 1. The menu opens as the one sheet of the compact layout: a
      ;; band as wide as the frame, above the dock -- never a column
      ;; beside the composer -- and the origin keeps its buffer.
      (let* ((origin (get-buffer-create "*check-menu-origin*"))
             (origin-window (selected-window))
             (origin-lines (window-total-height origin-window)))
        (set-window-buffer origin-window origin)
        (yeah-touch--command-menu-open
         (yeah-tr "Menu")
         '(("Ход" . (("Проба" . ignore))))
         origin)
        (let ((menu (get-buffer "*Yeah меню*")))
          (unless (buffer-live-p menu)
            (error "the menu buffer was not created"))
          ;; the origin window keeps its buffer: no replacement
          (unless (eq (window-buffer origin-window) origin)
            (error "the menu replaced the origin window's buffer"))
          ;; a live window of the compact sheet shows the menu
          (let ((menu-window (get-buffer-window menu)))
            (unless (window-live-p menu-window)
              (error "the menu has no live window"))
            (unless (window-parameter menu-window 'yeah-layout-sheet)
              (error "the menu window is not the compact sheet"))
            (unless (= (window-total-width menu-window)
                       (window-total-width (frame-root-window)))
              (error "the menu window is not as wide as the frame"))
            (when (eq menu-window origin-window)
              (error "the menu rides the origin window itself"))
            (dolist (window (window-list))
              (unless (= (window-total-width window)
                         (window-total-width (frame-root-window)))
                (error "a column stands on the frame: %S" window)))
            (unless (>= (window-total-height origin-window)
                        yeah-layout-page-min-height)
              (error "the page fell under its minimum"))
            ;; 2. a single cross, no word, bound to the window delete
            (let ((header (with-current-buffer menu
                            (check-menu--header-text header-line-format))))
              (when (string-match-p (yeah-tr "Close") header)
                (error "the menu header carries the word Close: %S" header))
              (unless (or (string-match-p "×" header)
                          (string-match-p "✕" header))
                (error "the menu header misses its cross: %S" header)))
            ;; the cross segment carries the close keymap; find it by
            ;; scanning the header string for a keymap property bound
            ;; to the menu close.
            (let* ((hs (with-current-buffer menu
                         (if (listp header-line-format)
                             (apply #'concat
                                    (mapcar (lambda (p) (if (stringp p) p ""))
                                            header-line-format))
                           header-line-format)))
                   (bound nil) (i 0))
              (while (< i (length hs))
                (let ((km (get-text-property i 'keymap hs)))
                  (when (and km (keymapp km)
                             (eq (lookup-key km [header-line mouse-1])
                                 #'yeah-touch--menu-close))
                    (setq bound t)))
                (setq i (1+ i)))
              (unless bound
                (error "the menu cross is not bound to yeah-touch--menu-close")))
            ;; 3. the cross closes the menu and leaves the origin
            (yeah-touch--menu-close)
            (when (get-buffer-window menu)
              (error "the cross did not close the menu window"))
            (unless (eq (window-buffer origin-window) origin)
              (error "closing the menu disturbed the origin window"))
            (unless (= (window-total-height origin-window) origin-lines)
              (error "closing the menu did not give the page its lines back"))))
        (when (buffer-live-p origin) (kill-buffer origin))
        (when (get-buffer "*Yeah меню*") (kill-buffer "*Yeah меню*")))

      ;; 4. the journal menu: one «Написать», a «Новая сессия», no twin.
      (with-temp-buffer
        (setq major-mode 'yeah-journal-mode)
        (yeah-touch--journal-menu-open)
        (let ((text (with-current-buffer (get-buffer "*Yeah меню*")
                      (buffer-substring-no-properties (point-min) (point-max)))))
          (unless (string-match-p (yeah-touch--label-key (yeah-tr "New session")) text)
            (error "the journal menu misses New session"))
          (unless (string-match-p (yeah-tr "Write") text)
            (error "the journal menu misses Write"))
          (when (string-match-p "Спросить" text)
            (error "the journal menu still carries the twin Спросить")))
        (yeah-touch--menu-close)
        (when (get-buffer "*Yeah меню*") (kill-buffer "*Yeah меню*")))

      ;; 5. the session list: a body button, no plus in the header.
      (let ((buffer (get-buffer-create "*check-menu-sessions*")))
        (with-current-buffer buffer
          (yeah-session-list-mode)
          (setq yeah-session-list--root "/tmp")
          (yeah-session-list--populate
           (list (list :id "s1" :title "One" :status 'completed :mtime nil)))
          (let ((body (buffer-substring-no-properties (point-min) (point-max)))
                (header (check-menu--header-text header-line-format)))
            (unless (string-match-p (yeah-touch--label-key (yeah-tr "New session")) body)
              (error "the session list body misses the New session button"))
            (when (string-match-p "Новая" header)
              (error "the session list header still carries the new button: %S"
                     header))
            (unless (string-match-p (yeah-tr "Refresh") header)
              (error "the session list header lost Refresh"))))
        (kill-buffer buffer))

      (message "check-menu-bottom-window: the menu is a bottom scratch window"))
  (error
   (message "check-menu-bottom-window: FAIL %S" (error-message-string err))
   (kill-emacs 1)))

;;; check-menu-bottom-window.el ends here
