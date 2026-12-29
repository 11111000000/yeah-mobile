;;; check-doctor-selftest.el --- the doctor carries tappable feature probes -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:
;;
;; The verifier of the claim `the-doctor-carries-tappable-feature-probes':
;; the doctor header carries «Тесты» and «Шрифт» buttons bound to the
;; self-test and the font diagnostic; the self-test runs its probes and
;; renders a copyable report; the copy button puts the report in the
;; kill ring; the font report names the icon gates.
;;
;; Exit codes: 0 -- every invariant holds; 1 -- something does not.

;;; Code:

(require 'cl-lib)
(require 'yeah-doctor-ui)
(require 'yeah-selftest)

(defvar check-selftest--failures nil)

(defun check-selftest--note (what ok)
  (unless ok (push what check-selftest--failures)))

(defun check-selftest--header-bound (format command)
  "Return non-nil when header FORMAT carries a button bound to COMMAND."
  (let* ((hs (if (listp format)
                 (apply #'concat
                        (mapcar (lambda (p) (if (stringp p) p "")) format))
               format))
         (found nil) (i 0))
    (while (< i (length hs))
      (let ((km (get-text-property i 'keymap hs)))
        (when (and km (keymapp km)
                   (eq (lookup-key km [header-line mouse-1]) command))
          (setq found t)))
      (setq i (1+ i)))
    found))

;; 1. The doctor header carries the two tappable probes.
(let ((doctor (yeah-doctor-ui-open)))
  (with-current-buffer doctor
    (check-selftest--note
     "the doctor header misses the «Тесты» button bound to the self-test"
     (check-selftest--header-bound header-line-format #'yeah-selftest-run))
    (check-selftest--note
     "the doctor header misses the «Шрифт» button bound to the font diagnostic"
     (check-selftest--header-bound header-line-format #'yeah-selftest-font)))
  (kill-buffer doctor))

;; 2. The self-test report runs the probes and is copyable.
(let ((report (yeah-selftest--report)))
  (check-selftest--note
   "the self-test report does not name the menu probe"
   (string-match-p (yeah-tr "Menu: bottom window, never replaces the screen") report))
  (check-selftest--note
   "the self-test report carries no verdict markers"
   (string-match-p "\\[OK\\|\\[FAIL\\|\\[?" report))
  (check-selftest--note
   "the self-test report does not invite the copy"
   (string-match-p (yeah-tr "Copy") report)))

;; 3. The self-test screen opens and the copy button fills the kill ring.
(let ((screen (yeah-selftest-run)))
  (check-selftest--note "the self-test screen did not open"
                        (buffer-live-p screen))
  (with-current-buffer screen
    (let ((kill-ring nil)
          (kill-ring-yank-pointer nil)
          (interprogram-cut-function nil))
      (yeah-selftest-copy)
      (check-selftest--note
       "the copy button did not put the report in the kill ring"
       (and (car kill-ring)
            (string-match-p "Yeah self-test" (car kill-ring))))))
  (kill-buffer screen))

;; 4. The font report names the icon gates.
(let ((font (yeah-selftest--font-report)))
  (check-selftest--note
   "the font report does not name the font-family-list gate"
   (string-match-p "family in font-family-list" font))
  (check-selftest--note
   "the font report does not name android-font-ready-p"
   (string-match-p "android-font-ready-p" font)))

(if check-selftest--failures
    (progn
      (dolist (f (nreverse check-selftest--failures))
        (message "doctor-selftest FAIL: %s" f))
      (kill-emacs 1))
  (message "doctor-selftest: the doctor carries tappable feature probes")
  (kill-emacs 0))

;;; check-doctor-selftest.el ends here
