;;; check-chord-translation.el --- the chords survive the Russian layout -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; Wave i206: with the Russian layout of Samsung the Ctrl chord
;; arrives attached to the Cyrillic letter (C-с) and binds to
;; nothing -- every modifier combination of the phone dies.  This
;; check holds the translation of `yeah-touch': every ЙЦУКЕН key of
;; the table decodes to the Latin key of the same physical position
;; in `input-decode-map', for every prefix the layer covers; a plain
;; Cyrillic letter carries no translation, so text stays text; and
;; the control bites: with the C- prefix broken out of the subject,
;; the same assertion must fail -- a check that cannot fail is a
;; comment.
;;
;;   emacs -Q --batch -L payload/yeah-mobile/yeah \
;;     -l tests/check-chord-translation.el
;;
;; Exit 0 -- every chord decodes; 1 -- a FAIL names what broke.

;;; Code:

(require 'cl-lib)
(require 'yeah-touch)

;; The subject under test: the activation is gated on the Android
;; window system, which batch has none of -- install by hand, exactly
;; the function `yeah-touch-activate' calls on the phone.
(yeah-touch--install-chord-translation)

(defvar yeah-check--failures nil)

(defun yeah-check--fail (reason)
  (setq yeah-check--failures (cons reason yeah-check--failures))
  (message "FAIL %s" reason))

(defun yeah-check--chord-holds (map prefix cy lat)
  "In MAP the chord PREFIX+CY must decode to PREFIX+LAT."
  (let ((got (lookup-key map (kbd (concat prefix (string cy))))))
    (unless (equal got (kbd (concat prefix lat)))
      (yeah-check--fail (format "%s%s decodes to %S, expected %s%s"
                                prefix (string cy) got prefix lat)))))

;; 1. the letters: every chord of the table must decode positionally.
(dolist (pair yeah-touch--qwerty-cyrillic)
  (dolist (prefix yeah-touch--chord-prefixes)
    (yeah-check--chord-holds input-decode-map prefix (car pair) (cdr pair))))

;; 2. the text: a plain Cyrillic letter must stay untranslated.
(dolist (pair yeah-touch--qwerty-cyrillic)
  (let ((got (lookup-key input-decode-map (string (car pair)))))
    (unless (null got)
      (yeah-check--fail (format "plain %c is translated to %S -- text would break"
                                (car pair) got)))))

;; 3. the control bites: with the C- prefix broken out of the
;; subject, the same assertion must fail.
(let ((saved input-decode-map)
      (broken-prefixes (remove "C-" yeah-touch--chord-prefixes)))
  (unwind-protect
      (progn
        (setq input-decode-map (make-sparse-keymap))
        (let ((yeah-touch--chord-prefixes broken-prefixes))
          (yeah-touch--install-chord-translation))
        (let ((got (lookup-key input-decode-map (kbd "C-с"))))
          (when (equal got (kbd "C-c"))
            (yeah-check--fail
             "control: C-с decodes even without the C- prefix -- the check cannot fail, it is a comment"))))
    (setq input-decode-map saved)))

(if yeah-check--failures
    (progn
      (message "FAILED: %d failure(s)" (length yeah-check--failures))
      (kill-emacs 1))
  (message "OK: %d chords decode positionally, plain text stays text, the control bites"
           (* (length yeah-touch--qwerty-cyrillic)
              (length yeah-touch--chord-prefixes)))
  (kill-emacs 0))

;;; check-chord-translation.el ends here
