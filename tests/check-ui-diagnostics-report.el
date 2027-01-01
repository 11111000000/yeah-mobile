;;; check-ui-diagnostics-report.el --- the live UI writes one compact report -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.
;;
;; Yeah is free software; you can redistribute it and/or modify
;; it under the terms of the Apache License, Version 2.0.

;;; Commentary:
;;
;; The service is headless; the UI owns the display, the fonts and the
;; icon gates.  The agent cannot evaluate in the UI through the disabled
;; emacsclient bridge, so the UI must leave one compact JSON report where
;; the service can read it.  The Save button of the self-test screen and
;; the global menu command write `ui-diagnostics.json' under the shared
;; Yeah data home.
;;
;; Checked here:
;;
;; 1. The live UI gates are serialized as one JSON object (source `ui',
;;    display/font/icon fields and the report path).
;; 2. The self-test screen carries a Save button bound to the writer.
;; 3. The report is written atomically and can be read by the service.
;;
;; The control changes the source marker from `ui' to `service'; the
;; verifier then fails by its own assertion.
;;
;; Exit codes: 0 -- the UI writes the report; 1 -- it does not.

;;; Code:

(require 'cl-lib)
(require 'json)
(require 'yeah-selftest)
(require 'yeah-look)
;; Load the product defcustoms before the dynamic test bindings below:
;; the selftest declares its variables without values so it does not
;; defeat the Android placement default.
(require 'yeah-product)

(defvar check-ui-report--failures nil
  "Failures recorded by this check.")

(defun check-ui-report--note (what ok)
  "Record WHAT unless OK."
  (unless ok
    (setq check-ui-report--failures
          (cons what check-ui-report--failures))))

(defun check-ui-report--header-bound (format command)
  "Return non-nil when header FORMAT carries a button bound to COMMAND."
  (let* ((text (if (listp format)
                   (apply #'concat
                          (mapcar (lambda (part)
                                    (if (stringp part) part ""))
                                  format))
                 format))
         (found nil)
         (index 0))
    (while (< index (length text))
      (let ((map (get-text-property index 'keymap text)))
        (when (and map (keymapp map)
                   (eq (lookup-key map [header-line mouse-1]) command))
          (setq found t)))
      (setq index (1+ index)))
    found))

(defun check-ui-report--menu-action (label)
  "Return the action of the menu button labelled LABEL, or nil."
  (let ((buffer (get-buffer "*Yeah меню*")))
    (and (buffer-live-p buffer)
         (with-current-buffer buffer
           (cl-some
            (lambda (overlay)
              (when (overlay-get overlay 'button)
                (let ((text (buffer-substring-no-properties
                             (overlay-start overlay)
                             (overlay-end overlay))))
                  ;; The button's air is no-break space (the walk of
                  ;; 2026-12-30), and the label itself reads the
                  ;; characters the button carries.
                  (and (string-match-p
                        (concat "\\`[ \u00A0]*"
                                (regexp-quote (yeah-touch--label-key label))
                                "[ \u00A0]*\\'")
                        text)
                       (overlay-get overlay 'action)))))
            (overlays-in (point-min) (point-max)))))))

(defun check-ui-report--menu-routes-p (opener)
  "Return non-nil when OPENER's UI-report button runs the report command."
  (let ((ran nil))
    (cl-letf (((symbol-function 'yeah-touch--menu-show)
               (lambda (buffer) buffer))
              ((symbol-function 'yeah-touch--menu-close)
               (lambda () nil))
              ((symbol-function 'yeah-touch--menu-run)
               (lambda (command _target) (setq ran command))))
      (funcall opener)
      (let ((action (check-ui-report--menu-action (yeah-tr "UI report"))))
        (when action
          (funcall action nil)
          (eq ran 'yeah-mobile-ui-report-command))))))

(let* ((data-home (make-temp-file "yeah-ui-report-" t))
       (external-root (make-temp-file "yeah-ui-report-external-" t))
       (font-file (expand-file-name "NFM.ttf" data-home))
       (written nil)
       (file nil)
       (external-file nil)
       (parsed nil)
       (external-parsed nil)
       (screen nil))
  (unwind-protect
      (progn
        (with-temp-file font-file
          (insert "font"))
        (cl-letf (((symbol-function 'display-graphic-p)
                   (lambda (&optional _) t))
                  ((symbol-function 'display-multi-font-p)
                   (lambda (&optional _) t))
                  ((symbol-function 'window-system)
                   (lambda (&optional _) 'android))
                  ((symbol-function 'font-family-list)
                   (lambda (&optional _)
                     '("Symbols Nerd Font Mono" "Fira Code")))
                  ((symbol-function 'yeah-faces--android-build-p)
                   (lambda () t))
                  ((symbol-function 'yeah-faces--android-font-ready-p)
                   (lambda () t))
                  ((symbol-function 'yeah-faces-icon)
                   (lambda (kind &optional _face)
                     (propertize (format "icon-%s" kind) 'face 'bold)))
                  ((symbol-function 'char-displayable-p)
                   (lambda (_char) 'unicode))
                  ((symbol-function 'yeah-look--locate-icon-font)
                   (lambda () font-file)))
          (let ((yeah-data-home data-home)
                (process-environment
                 (cons (concat "EXTERNAL_STORAGE=" external-root)
                       process-environment))
                (yeah-product-placement 'service)
                (yeah-journal-bookkeeping 'dim)
                (yeah-journal-default-view 'chat)
                (yeah-product-refresh-interval 0.5)
                (yeah-icons 'auto)
                (yeah-look--icon-font-file font-file))
            (setq written (yeah-selftest-write-ui-diagnostics)
                  file (expand-file-name "ui-diagnostics.json" data-home)
                  external-file
                  (expand-file-name
                   "Android/data/org.yeah.mobile/files/ui-diagnostics.json"
                   external-root)
                  parsed (json-parse-string
                          (with-temp-buffer
                            (insert-file-contents file)
                            (buffer-string))
                          :object-type 'alist
                          :false-object :false
                          :null-object :null)
                  external-parsed
                  (json-parse-string
                   (with-temp-buffer
                     (insert-file-contents external-file)
                     (buffer-string))
                   :object-type 'alist
                   :false-object :false
                   :null-object :null)))))
        (check-ui-report--note
         "the writer did not return the report path"
         (equal written file))
        (check-ui-report--note
         "the report is not marked as written by the UI"
         (equal (alist-get 'source parsed) "ui"))
        (check-ui-report--note
         "display-graphic-p did not survive the report"
         (eq (alist-get 'display_graphic_p parsed) t))
        (check-ui-report--note
         "display-multi-font-p did not survive the report"
         (eq (alist-get 'display_multi_font_p parsed) t))
        (check-ui-report--note
         "the icon policy is missing"
         (equal (alist-get 'icon_policy parsed) "auto"))
        (check-ui-report--note
         "the icon font family is missing"
         (equal (alist-get 'icon_font_family parsed)
                "Symbols Nerd Font Mono"))
        (check-ui-report--note
         "the family-in-list gate is false"
         (eq (alist-get 'font_family_in_list parsed) t))
        (check-ui-report--note
         "the located font file is missing"
         (equal (alist-get 'font_file parsed) font-file))
        (check-ui-report--note
         "the font-ready gate is false"
         (eq (alist-get 'font_ready_p parsed) t))
        (check-ui-report--note
         "the running icon is missing"
         (equal (alist-get 'icon_running parsed) "icon-running"))
        (check-ui-report--note
         "the success icon is missing"
         (equal (alist-get 'icon_success parsed) "icon-success"))
        (check-ui-report--note
         "the report path does not name the shared data home"
         (equal (alist-get 'report_path parsed) file))
        (check-ui-report--note
         "the report misses the ADB-readable external path"
         (equal (alist-get 'external_report_path parsed) external-file))
        (check-ui-report--note
         "the external mirror was not written"
         (and (file-regular-p external-file)
              (equal (alist-get 'source external-parsed) "ui")))
        ;; The geometry of stage 0 (2027-01-01): the report names the
        ;; frame's columns and lines and the size of every live window,
        ;; so the compact-layout thresholds are set from the device.
        (let* ((geometry (alist-get 'frame_geometry parsed))
               ;; a broken subject may name no list at all: the check
               ;; answers by its assertions and never by a crash
               (geometry (and (listp geometry) geometry)))
          (check-ui-report--note
           "the report misses the frame geometry"
           (and (listp geometry)
                (numberp (alist-get 'root_columns geometry))
                (numberp (alist-get 'root_lines geometry))))
          (check-ui-report--note
           "the frame geometry names no live window"
           (and (vectorp (alist-get 'windows geometry))
                (> (length (alist-get 'windows geometry)) 0)))
          (check-ui-report--note
           "a window row misses its buffer or its size"
           (cl-every
            (lambda (row)
              (and (alist-get 'buffer row)
                   (numberp (alist-get 'columns row))
                   (numberp (alist-get 'lines row))))
            (alist-get 'windows geometry))))
        ;; Both menus carry the writer: the app menu and the journal menu.
        (check-ui-report--note
         "the global menu misses UI report routed to the writer"
         (check-ui-report--menu-routes-p #'yeah-touch--global-menu-open))
        (let ((journal (generate-new-buffer " *yeah-ui-report-journal*")))
          (unwind-protect
              (with-current-buffer journal
                (setq major-mode 'yeah-journal-mode)
                (check-ui-report--note
                 "the journal menu misses UI report routed to the writer"
                 (check-ui-report--menu-routes-p
                  (lambda () (yeah-touch--journal-menu-open)))))
            (when (buffer-live-p journal)
              (kill-buffer journal))))
        ;; The self-test screen carries the Save button for the writer.
        (setq screen (yeah-selftest-run))
        (with-current-buffer screen
          (check-ui-report--note
           "the self-test header misses Save bound to the UI report"
           (check-ui-report--header-bound
            header-line-format
            #'yeah-selftest-write-ui-diagnostics))))
    (when (buffer-live-p screen)
      (kill-buffer screen))
    (when (get-buffer "*Yeah меню*")
      (kill-buffer "*Yeah меню*"))
    (when (get-buffer "*Yeah тесты*")
      (kill-buffer "*Yeah тесты*"))
    (delete-directory data-home t)
    (delete-directory external-root t))
  (dolist (failure check-ui-report--failures)
    (message "ui-report: %s" failure))
  (if check-ui-report--failures
      (kill-emacs 1)
    (kill-emacs 0)))

;;; check-ui-diagnostics-report.el ends here
