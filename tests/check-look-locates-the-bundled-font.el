;;; check-look-locates-the-bundled-font.el -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; Wave C of 2026-12-30: the registration must find the font the APK
;; actually ships.  The bundle ships NFM.ttf; the kernel also names
;; SymbolsNerdFontMono-Regular.ttf.  The locator walks the home fonts
;; directory the port scans and the ancestors of the library, so a
;; child whose `user-emacs-directory' differs still finds the file.
;; This check builds a fixture home with NFM.ttf and asserts the
;; locator finds it.  The real graphic-session evidence is the device
;; probe `scripts/probe-icons.el'; this is the batch-verifiable floor.
;;
;; Exit codes: 0 -- the bundled NFM.ttf is located; 1 -- it is not.

;;; Code:

(require 'yeah-look)

(let* ((home (make-temp-file "yeah-font-home-" t))
       (fonts (expand-file-name "fonts" home))
       (file (expand-file-name "NFM.ttf" fonts)))
  (make-directory fonts t)
  (write-region "" nil file)
  (unwind-protect
      (let ((process-environment (cons (concat "HOME=" home)
                                       process-environment)))
        (let ((found (yeah-look--locate-icon-font)))
          (if (and found (file-regular-p found))
              (kill-emacs 0)
            (message "locate-icon-font: did not find the bundled NFM.ttf")
            (kill-emacs 1))))
    (ignore-errors (delete-directory home t))))

;;; check-look-locates-the-bundled-font.el ends here
