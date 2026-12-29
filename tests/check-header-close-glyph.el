;;; check-header-close-glyph.el --- the close button survives the phone -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The walk of 2026-12-24 on the phone found the close button of the
;; splash drawing as «27/15»: the label was the literal ✕ (U+2715),
;; no font the Android build ships covers the Dingbats block, and the
;; port rendered the glyphless box with the hex code.  The bare
;; one-column glyph highlighted under the finger and refused the tap:
;; a release that drifted a hair landed on the unpropertized space
;; beside it.  This check holds the two invariants of the fix: the
;; label the Android build draws never carries U+2715 (the build
;; predicate is stubbed -- the same road `yeah-faces--android-build-p'
;; opened for the icons policy), and the tap target is the whole
;; padded button, not the glyph alone.

;; Exit codes: 0 -- every invariant holds; 1 -- something does not.

;;; Code:

(require 'cl-lib)
(require 'yeah-faces)
(require 'yeah-touch)

(defvar yeah-check-glyph--failures nil)

(defun yeah-check-glyph--note (what ok)
  "Note a failure unless OK is non-nil."
  (unless ok
    (push what yeah-check-glyph--failures)))

;; The label: the Android build never draws U+2715, and the desktop
;; keeps the wider glyph.
(cl-letf (((symbol-function 'yeah-faces--android-build-p) (lambda () t)))
  (let ((label (yeah-touch--close-label)))
    (yeah-check-glyph--note
     "the android close label carries U+2715"
     (not (string-search "✕" label)))
    (yeah-check-glyph--note
     "the android close label is not U+00D7"
     (string-search "×" label))))
(cl-letf (((symbol-function 'yeah-faces--android-build-p) (lambda () nil)))
  (yeah-check-glyph--note
   "the desktop close label lost ✕"
   (string-search "✕" (yeah-touch--close-label))))

;; The tap target: the whole padded stage carries the keymap.
(let* ((button (yeah-touch--button "×" #'ignore "проба"))
       (end (1- (length button))))
  (yeah-check-glyph--note "the button label lost its padding"
                          (>= (length button) 3))
  (yeah-check-glyph--note "the leading space is untappable"
                          (get-text-property 0 'keymap button))
  (yeah-check-glyph--note "the glyph itself is untappable"
                          (get-text-property 1 'keymap button))
  (yeah-check-glyph--note "the trailing space is untappable"
                          (get-text-property end 'keymap button)))

;; The close segment of a real screen: guarded label inside a padded
;; button, and the help that names what the button does.
(let ((segment (yeah-touch--close-button #'ignore nil 5))
      (button (substring (yeah-touch--close-button #'ignore nil 5) 1)))
  (yeah-check-glyph--note "the close segment lost its room from the border"
                          (= (length segment) 4))
  (yeah-check-glyph--note "the close button is not padded"
                          (and (>= (length button) 3)
                               (string-prefix-p " " button)
                               (string-suffix-p " " button)))
  (yeah-check-glyph--note "the close button lost its help"
                          (string-search (yeah-tr "Close the screen")
                                         (or (get-text-property
                                              0 'help-echo button)
                                             ""))))

(if yeah-check-glyph--failures
    (progn
      (dolist (failure (nreverse yeah-check-glyph--failures))
        (princ (format "FAIL: %s\n" failure)))
      (kill-emacs 1))
  (princ "header close glyph: the label draws on the phone, and the whole button is the tap target\n")
  (kill-emacs 0))

;;; check-header-close-glyph.el ends here
