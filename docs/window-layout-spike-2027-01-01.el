;;; window-layout-spike-2027-01-01.el --- the windows of the phone, measured -*- lexical-binding: t; -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.
;;
;; Yeah is free software: you can redistribute it and/or modify
;; it under the terms of the Apache License, Version 2.0.

;;; Commentary:

;; The measurements of docs/WINDOW-LAYOUT-2027-01-01.md in one file: the
;; roads of today (cases A to F, I and J) and the sheet policy of the
;; report (cases G and H).  A spike and not the implementation: nothing
;; loads it.  Run it from the dev shell of the parent repository, on the
;; Emacs the APK builds:
;;
;;   nix develop --command emacs --batch -Q -l <this file>
;;
;; Every case resets the frame to the size it names, shows the composer
;; by the call of the kernel, asks for the next window exactly as the
;; road asks, and prints the width and the height of every live window.
;; The root window is the measure: `frame-width' lags on a batch frame
;; after `set-frame-size'.
;;
;; Exit codes: 0 -- every case ran; 1 -- a case signaled.

;;; Code:

(require 'cl-lib)

(defvar spike-failures 0
  "The cases that signaled.")

(defun spike-row (window)
  "One line of WINDOW: its buffer, its side and its size."
  (format "    %-26S side=%-6S %dx%d"
          window (window-parameter window 'window-side)
          (window-total-width window) (window-total-height window)))

(defun spike-buffer (name text)
  "A buffer NAME that holds TEXT."
  (let ((buffer (get-buffer-create name)))
    (with-current-buffer buffer
      (erase-buffer)
      (insert text))
    buffer))

(defun spike-dock ()
  "Show the composer by the call of the kernel: slot 0, five lines."
  (display-buffer (spike-buffer "composer" "")
                  '(display-buffer-in-side-window
                    (side . bottom) (slot . 0) (window-height . 5))))

(defun spike-reset (columns lines)
  "Leave one plain window on a frame of COLUMNS by LINES."
  (dolist (window (window-list))
    (when (window-parameter window 'window-side)
      (ignore-errors (delete-window window))))
  (delete-other-windows)
  (set-frame-parameter (selected-frame) 'window-sides-slots nil)
  (setq window-sides-slots nil)
  (set-frame-size (selected-frame) columns lines t)
  (let ((page (selected-window)))
    (set-window-parameter page 'spike-sheet nil)
    (set-window-parameter page 'spike-sheet-origin nil)
    (set-window-dedicated-p page nil)
    (set-window-buffer page (spike-buffer "journal" ""))))

(defun spike-case (title columns lines body)
  "Run BODY on a fresh frame of COLUMNS by LINES and print its windows.
TITLE names the case the way the report does."
  (princ (format "\n## %s\n" title))
  (condition-case err
      (progn
        (spike-reset columns lines)
        (funcall body)
        (princ (format "    root %dx%d\n"
                       (window-total-width (frame-root-window))
                       (window-total-height (frame-root-window))))
        (dolist (window (window-list))
          (when (window-live-p window)
            (princ (concat (spike-row window) "\n")))))
    (error
     (setq spike-failures (1+ spike-failures))
     (princ (format "    SIGNAL %S\n" err)))))

(princ (format "Emacs %s\n" emacs-version))

;;;; the roads of today

(spike-case "A. the composer (slot 0, 5 lines) and the menu (slot 1, 12 lines)" 80 25
            (lambda ()
              (spike-dock)
              (display-buffer (spike-buffer "menu" "")
                              '(display-buffer-in-side-window
                                (side . bottom) (slot . 1) (window-height . 12)))))

(spike-case "A56. the same on the frame of the phone" 56 39
            (lambda ()
              (spike-dock)
              (display-buffer (spike-buffer "menu" "")
                              '(display-buffer-in-side-window
                                (side . bottom) (slot . 1) (window-height . 12)))))

(spike-case "A56'. the composer and the record page (slot 1, 45 %)" 56 39
            (lambda ()
              (spike-dock)
              (display-buffer (spike-buffer "record page" "")
                              '(display-buffer-in-side-window
                                (side . bottom) (slot . 1) (window-height . 0.45)))))

(spike-case "B. the composer, the menu, and the question (slot -1)" 80 25
            (lambda ()
              (spike-dock)
              (display-buffer (spike-buffer "menu" "")
                              '(display-buffer-in-side-window
                                (side . bottom) (slot . 1) (window-height . 12)))
              (display-buffer (spike-buffer "question" "")
                              '(display-buffer-in-side-window
                                (side . bottom) (slot . -1) (window-height . 8)))))

(spike-case "B56. the same on the frame of the phone" 56 39
            (lambda ()
              (spike-dock)
              (display-buffer (spike-buffer "menu" "")
                              '(display-buffer-in-side-window
                                (side . bottom) (slot . 1) (window-height . 12)))
              (display-buffer (spike-buffer "question" "")
                              '(display-buffer-in-side-window
                                (side . bottom) (slot . -1) (window-height . 8)))))

(spike-case "B56'. the composer and the question (slot -1)" 56 39
            (lambda ()
              (spike-dock)
              (display-buffer (spike-buffer "question" "")
                              '(display-buffer-in-side-window
                                (side . bottom) (slot . -1) (window-height . 8)))))

(spike-case "C. the composer and two bands by display-buffer-at-bottom" 80 25
            (lambda ()
              (spike-dock)
              (display-buffer (spike-buffer "sheet" "")
                              '(display-buffer-at-bottom (window-height . 12) (dedicated . t)))
              (display-buffer (spike-buffer "sheet2" "")
                              '(display-buffer-at-bottom (window-height . 8) (dedicated . t)))))

(spike-case "D. the sidebar (left, 34 columns) and the composer, frame of 56" 56 25
            (lambda ()
              (display-buffer (spike-buffer "sidebar" "")
                              '(display-buffer-in-side-window
                                (side . left) (slot . 0) (window-width . 34)))
              (spike-dock)))

;; `display-buffer-in-side-window' reads the VARIABLE
;; `window-sides-slots' (window.el of the port's tree, the binding of
;; MAX-SLOTS); the frame parameter of the same name is not read there.

(spike-case "E. window-sides-slots (1 1 1 1), the variable: the second bottom slot" 56 25
            (lambda ()
              (setq window-sides-slots '(1 1 1 1))
              (spike-dock)
              (display-buffer (spike-buffer "menu" "")
                              '(display-buffer-in-side-window
                                (side . bottom) (slot . 1) (window-height . 12)))))

(spike-case "E'. the same value as the frame parameter: no limit holds" 56 25
            (lambda ()
              (set-frame-parameter (selected-frame) 'window-sides-slots '(1 1 1 1))
              (spike-dock)
              (display-buffer (spike-buffer "menu" "")
                              '(display-buffer-in-side-window
                                (side . bottom) (slot . 1) (window-height . 12)))))

(spike-case "F. transient's default action beside the composer" 56 40
            (lambda ()
              (spike-dock)
              (display-buffer (spike-buffer "transient" "")
                              '(display-buffer-in-side-window
                                (side . bottom) (dedicated . t) (inhibit-same-window . t)))))

(spike-case "I. the sidebar (left, 34 columns) and the composer, frame of 56" 56 40
            (lambda ()
              (display-buffer (spike-buffer "sidebar" "")
                              '(display-buffer-in-side-window
                                (side . left) (slot . 0) (window-width . 34)))
              (spike-dock)))

(spike-case "J. a foreign buffer with no action beside the composer" 56 40
            (lambda ()
              (spike-dock)
              (display-buffer (spike-buffer "*Help*" ""))))

;;;; the policy of the report (its appendix B)

(defvar spike-sheet-min 4   "The least height of a sheet, in lines (total).")
(defvar spike-page-min 8    "The least height the page keeps under a sheet.")
(defvar spike-sheet-share 0.5 "The greatest share of the page's height a sheet takes.")

(defun spike-side-p (window)
  (and (window-live-p window) (window-parameter window 'window-side)))

(defun spike-sheet-window ()
  "The live window that shows the sheet, or nil."
  (cl-find-if (lambda (w) (and (window-live-p w) (window-parameter w 'spike-sheet)))
              (window-list)))

(defun spike-page-window ()
  "The plain window that is neither a side window nor the sheet."
  (or (cl-find-if (lambda (w)
                    (and (window-live-p w) (not (spike-side-p w))
                         (not (window-parameter w 'spike-sheet))
                         (not (eq w (minibuffer-window)))))
                  (window-list))
      (user-error "spike: the frame has no page window")))

(defun spike-sheet-height (buffer page)
  "Fit the BUFFER in the PAGE's room: its own lines, at most the share."
  (let* ((need (+ 2 (with-current-buffer buffer
                        (count-screen-lines (point-min) (point-max) nil page))))
         (most (max spike-sheet-min
                    (floor (* spike-sheet-share (window-total-height page))))))
    (min need most)))

(defun spike--at-bottom (buffer alist)
  "display-buffer-at-bottom under the spike's own name, for the report."
  (display-buffer-at-bottom buffer alist))

(defun spike-show-sheet (buffer &optional select)
  "Show BUFFER as the one sheet of the frame; return its window.
A live sheet is retargeted.  A new sheet is a full-width band above
the dock when the page keeps its minimum; otherwise it takes the
page's place and remembers the buffer to bring back."
  (unless (buffer-live-p buffer) (user-error "spike: BUFFER is not live"))
  (let ((live (spike-sheet-window)))
    (if (window-live-p live)
        (progn (set-window-dedicated-p live nil)
               (set-window-buffer live buffer)
               (set-window-dedicated-p live t)
               (when select (select-window live))
               live)
      (let* ((page (spike-page-window))
             (height (spike-sheet-height buffer page))
             (left (- (window-total-height page) height)))
        (if (>= left spike-page-min)
            (let ((window (display-buffer buffer
                             `(spike--at-bottom (window-height . ,height)
                                                (dedicated . t)))))
              (set-window-parameter window 'spike-sheet t)
              (when select (select-window window))
              window)
          (set-window-parameter page 'spike-sheet-origin (window-buffer page))
          (set-window-parameter page 'spike-sheet t)
          (set-window-buffer page buffer)
          (when select (select-window page))
          page)))))

(defun spike-hide-sheet ()
  "Close the sheet: delete its band, or bring the page back.  Return non-nil."
  (when-let* ((window (spike-sheet-window)))
    (if (window-parameter window 'spike-sheet-origin)
        (progn
          (set-window-buffer window (window-parameter window 'spike-sheet-origin))
          (set-window-parameter window 'spike-sheet-origin nil)
          (set-window-parameter window 'spike-sheet nil)
          t)
      (delete-window window)
      t)))

;;;; the spike

(defvar spike-menu nil
  "A menu of six rows.")

(spike-case "G1. the menu sheet, fit to its text" 56 40
            (lambda ()
              (spike-dock)
              (setq spike-menu (spike-buffer "menu"
                                             (mapconcat #'identity
                                                        (make-list 6 (make-string 20 ?m))
                                                        "\n")))
              (spike-show-sheet spike-menu)))

(spike-case "G2. a question while the menu is open: the sheet is retargeted" 56 40
            (lambda ()
              (spike-dock)
              (spike-show-sheet spike-menu)
              (let ((before (length (window-list)))
                    (first (spike-sheet-window)))
                (spike-show-sheet (spike-buffer "question" "Allow bash ls?"))
                (princ (format "    windows before %S, after %S; the same window: %S\n"
                               before (length (window-list))
                               (eq first (spike-sheet-window)))))))

(spike-case "G3. the sheet closed" 56 40
            (lambda ()
              (spike-dock)
              (spike-show-sheet spike-menu)
              (spike-hide-sheet)))

(spike-case "H1. 56x17: the page cannot keep its lines under the sheet" 56 18
            (lambda ()
              (spike-dock)
              (spike-show-sheet spike-menu)
              (princ (format "    the page's buffer kept: %S\n"
                             (buffer-name (window-parameter (spike-sheet-window)
                                                             'spike-sheet-origin))))))

(spike-case "H2. 56x17: the sheet closed, the page is back" 56 18
            (lambda ()
              (spike-dock)
              (spike-show-sheet spike-menu)
              (spike-hide-sheet)))

(when (> spike-failures 0)
  (princ (format "\n%d case(s) signaled\n" spike-failures))
  (kill-emacs 1))
(kill-emacs 0)

;;; window-layout-spike-2027-01-01.el ends here
