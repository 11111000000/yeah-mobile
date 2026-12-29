;;; probe-icons.el --- diagnose the icon gate on the real device -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The icon regression of 2026-12-30 was diagnosed in a batch child
;; Emacs, which has no graphic display and does not scan the font
;; directory the way the running app does: `font-family-list' there is
;; not the list the person's frame sees.  This probe runs in the LIVE
;; graphic session and names what the display actually carries, so the
;; true cause is measured, not guessed.
;;
;; Run it in the phone's Yeah session:
;;   (load "/data/data/org.yeah.mobile/files/src/yeah-mobile/scripts/probe-icons.el")
;; or evaluate its body.  It prints a report and returns it as a plist.

;;; Code:

(require 'yeah-faces)
(require 'yeah-look)

(defun yeah-probe-icons ()
  "Return and print the icon diagnostic of the current display."
  (let* ((families (and (display-graphic-p) (font-family-list)))
         (nerd (cl-remove-if-not
                (lambda (f) (string-match-p "Nerd\\|Symbols\\|NFM" f))
                families))
         (file (yeah-look--locate-icon-font))
         (report
          (list :window-system (window-system)
                :display-graphic-p (display-graphic-p)
                :android-build-p (yeah-faces--android-build-p)
                :icon-policy yeah-icons
                :icon-font-family yeah-faces--icon-font-family
                :family-in-list (and (member yeah-faces--icon-font-family
                                             families) t)
                :nerd-families nerd
                :font-file file
                :font-file-exists (and file (file-regular-p file))
                :font-ready-p (yeah-faces--android-font-ready-p)
                :icon-running (yeah-faces-icon 'running nil)
                :icon-success (yeah-faces-icon 'success nil)
                :char-displayable-e0b4
                (and (display-graphic-p)
                     (char-displayable-p #xe0b4)))))
    (message "yeah-probe-icons: %S" report)
    report))

(yeah-probe-icons)

;;; probe-icons.el ends here
