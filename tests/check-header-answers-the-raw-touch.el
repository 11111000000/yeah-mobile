;;; check-header-answers-the-raw-touch.el -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; Wave E of 2026-12-30: a header button must answer a finger tap the
;; port delivers as a raw touchscreen pair, not only the synthesized
;; mouse road.  The close keymap binds the guarded release on
;; `header-line touchscreen-up' beside the mouse bindings; when the
;; port translates the tap the mouse road answers and these never
;; fire, so the two roads never double-fire.  This check asserts the
;; touchscreen binding is present.  The device probe
;; `scripts/probe-buttons.el' separates a dead tap from a dead command
;; on the real screen.
;;
;; Exit codes: 0 -- the raw touch road is bound; 1 -- it is not.

;;; Code:

(require 'yeah-touch)

(let ((map (yeah-touch--close-keymap #'ignore)))
  (if (lookup-key map [header-line touchscreen-up])
      (kill-emacs 0)
    (message "close-keymap: no header-line touchscreen-up binding")
    (kill-emacs 1)))

;;; check-header-answers-the-raw-touch.el ends here
