;;; check-splash-wizard.el --- the splash survives, the wizard writes -*- lexical-binding: t; -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The layer check of the splash wizard (the walk of 2026-12-20):
;; an error of the agent setup must land the person back on the
;; splash -- the buffer survives, the reason rides on it -- and the
;; wizard must write settings.el as code that loads: the key line,
;; one wizard block, the backend and the model of the choice.  Run:
;;
;;   emacs -Q --batch -L payload/yeah-mobile/yeah \
;;     -l scripts/check-splash-wizard.el
;;
;; Exit 0 -- the road holds; 1 -- a FAIL names what broke.

;;; Code:

(require 'cl-lib)
(require 'yeah-touch)

(defvar yeah-mobile-home (make-temp-file "yeah-mobile-check" t))
(defvar yeah-mobile-version "check")

(defvar yeah-check--failures nil)

(defun yeah-check--fail (reason)
  (setq yeah-check--failures (cons reason yeah-check--failures))
  (message "FAIL %s" reason))

(defun yeah-check--assert (name value expected)
  (unless (equal value expected)
    (yeah-check--fail (format "%s: got %S, expected %S" name value expected))))

(defun yeah-check--count (needle text)
  "Count the occurrences of NEEDLE in TEXT."
  (let ((n 0) (p 0))
    (while (string-match needle text p)
      (setq n (1+ n) p (match-end 0)))
    n))

(defun yeah-check--file-text (file)
  (with-temp-buffer
    (insert-file-contents file)
    (buffer-string)))

(defun yeah-check--set-field (name value)
  "Overwrite the wizard field NAME with VALUE."
  (let ((fence (cdr (assq name yeah-splash--wizard-fields))))
    (with-current-buffer "*Yeah мастер*"
      (let ((inhibit-read-only t))
        (goto-char (car fence))
        (delete-region (car fence) (cdr fence))
        (insert value)
        (set-marker (cdr fence) (point))))))

;; The settings template the wizard falls back to.
(make-directory (expand-file-name "lib" yeah-mobile-home) t)
(with-temp-file (expand-file-name "lib/settings-template.el" yeah-mobile-home)
  (insert ";; Yeah Mobile settings template\n"))

(require 'yeah-splash)

;;; The splash survives the error of the setup.
(with-current-buffer (get-buffer-create "*splash*")
  (yeah-splash-show))
(cl-letf (((symbol-function 'yeah-mobile--setup)
           (lambda () (user-error "ключ не читается"))))
  (yeah-splash--continue))
(unless (buffer-live-p (get-buffer "*splash*"))
  (yeah-check--fail "the splash buffer died with the setup error"))
(with-current-buffer "*splash*"
  (unless (string-match-p
           (regexp-quote (yeah-tr "Setup failed: %s" "ключ не читается"))
                          (buffer-string))
    (yeah-check--fail "the error reason never reached the splash")))
(message "check: the splash survives the error of the setup")

;;; The wizard writes settings.el that loads.
(provide 'gptel-openai)
(provide 'gptel-openai-responses)
(defvar gptel-api-key nil)
(defvar gptel-backend nil)
(defvar gptel-model nil)
(fset 'gptel-make-openai
      (lambda (name &rest slots) (list 'backend 'openai name slots)))
(fset 'gptel-make-openai-responses
      (lambda (name &rest slots) (list 'backend 'responses name slots)))

(yeah-splash--wizard-form 'openai)
(yeah-check--set-field :key "kk-wizard-secret")
(yeah-splash--wizard-save)

(let* ((settings (expand-file-name "settings.el" yeah-mobile-home))
       (text (and (file-exists-p settings)
                  (yeah-check--file-text settings))))
  (unless text
    (yeah-check--fail "the wizard wrote no settings.el"))
  (when text
    (unless (= 1 (yeah-check--count (regexp-quote yeah-splash--wizard-begin) text))
      (yeah-check--fail "settings.el holds more than one wizard block"))
    (unless (string-match-p "(setq gptel-api-key \"kk-wizard-secret\")" text)
      (yeah-check--fail "the key line is missing or wrong"))
    ;; The form above explicitly opens the OpenAI preset; the older
    ;; expectations still carried the first picker preset's values.
    (unless (string-match-p ":host \"api\\.openai\\.com\"" text)
      (yeah-check--fail "the host of the choice did not reach the block"))
    (unless (string-match-p "(gptel-make-openai \"yeah-mobile\"" text)
      (yeah-check--fail "the backend form is missing"))
    (unless (string-match-p ":models '(gpt-6\\.2 gpt-6)" text)
      (yeah-check--fail "the models line is missing"))
    (unless (string-match-p "(setq gptel-model 'gpt-6\\.2)" text)
      (yeah-check--fail "the default model is missing")))
  ;; The load inside the save configured gptel through the block.
  (yeah-check--assert "backend after save" (car gptel-backend) 'backend)
  (yeah-check--assert "model after save" gptel-model 'gpt-6.2)
  ;; The second run replaces the block and the host, and keeps one key.
  (yeah-splash--wizard-form 'openai)
  (yeah-check--set-field :host "api.other.example")
  (yeah-check--set-field :key "kk-wizard-secret")
  (yeah-splash--wizard-save)
  (let ((text (yeah-check--file-text settings)))
    (unless (= 1 (yeah-check--count (regexp-quote yeah-splash--wizard-begin) text))
      (yeah-check--fail "the second save duplicated the wizard block"))
    (unless (string-match-p ":host \"api\\.other\\.example\"" text)
      (yeah-check--fail "the second save lost the new host"))
    (= 1 (yeah-check--count "^(setq gptel-api-key .*)$" text))))

(message "check: the wizard writes settings.el that loads")

(if yeah-check--failures
    (progn
      (message "check-splash-wizard: %d failure(s)" (length yeah-check--failures))
      (kill-emacs 1))
  (message "PASS splash-wizard")
  (kill-emacs 0))

;;; check-splash-wizard.el ends here
