;;; check-wizard-qwen.el --- the Qwen preset of the wizard speaks Token Plan -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The verifier of the claim `the-qwen-preset-speaks-token-plan': the
;; provider wizard offers Qwen on Alibaba Cloud Token Plan and the
;; form prefills the plan's host, endpoint and models; the save
;; writes them into settings.el, the file loads and the backend
;; listens on the plan's host.  The walk of 2026-12-29: the preset
;; carried dashscope-intl.aliyuncs.com, and the server's Token Plan
;; key was answered 401 invalid_api_key there.
;;
;; Exit codes: 0 -- the Qwen preset speaks Token Plan; 1 -- it does not.

;;; Code:

(require 'cl-lib)
(require 'yeah-i18n)
(require 'yeah-splash)
(require 'yeah-touch)

(defvar yeah-mobile-home
  "The mobile home the wizard writes its settings.el into.")

(defconst yeah-qwen-check--host
  "token-plan.ap-southeast-1.maas.aliyuncs.com"
  "The host of Alibaba Cloud Token Plan in ap-southeast-1.")

(defconst yeah-qwen-check--endpoint
  "/compatible-mode/v1/chat/completions"
  "The chat completions endpoint of the Token Plan host.")

(defconst yeah-qwen-check--models
  "qwen4-max,qwen3.8-max,qwen3.8-flash,qwen3.7-max,qwen3.7-plus,qwen3.6-flash"
  "The Token Plan models the Qwen preset names.")

(defvar yeah-qwen-check--failures nil
  "The failures this check found.")

(defun yeah-qwen-check--note (ok what)
  "Record a failure named WHAT unless OK holds."
  (unless ok
    (push what yeah-qwen-check--failures)))

(let* ((home (make-temp-file "yeah-wizard-qwen" t))
       (origin (get-buffer-create "*wizard-qwen-origin*"))
       (yeah-mobile-home home))
  ;; 1. The picker offers Qwen — Token Plan, not DashScope.
  (switch-to-buffer origin)
  (yeah-splash--wizard-open)
  (let ((picker (buffer-string)))
    (yeah-qwen-check--note
     ;; The preset is a body button: its label is one atomic tap
     ;; target with no-break spaces (the walk of 2026-12-30), so the
     ;; search reads the characters the button carries.
     (string-match-p (regexp-quote (yeah-touch--label-key "Qwen — Token Plan")) picker)
     "the picker does not offer Qwen — Token Plan")
    (yeah-qwen-check--note
     (not (string-match-p "DashScope" picker))
     "the picker still offers Qwen — DashScope"))
  ;; 2. The form prefills the Token Plan host, endpoint and models.
  (yeah-splash--wizard-form 'qwen)
  (let ((host (yeah-splash--wizard-read :host))
        (endpoint (yeah-splash--wizard-read :endpoint))
        (models (yeah-splash--wizard-read :models)))
    (yeah-qwen-check--note
     (string= host yeah-qwen-check--host)
     (format "the Qwen form prefills the host %S, not %S"
             host yeah-qwen-check--host))
    (yeah-qwen-check--note
     (string= endpoint yeah-qwen-check--endpoint)
     (format "the Qwen form prefills the endpoint %S, not %S"
             endpoint yeah-qwen-check--endpoint))
    (yeah-qwen-check--note
     (string= models yeah-qwen-check--models)
     (format "the Qwen form prefills the models %S, not %S"
             models yeah-qwen-check--models)))
  ;; 3. The save carries the same values into settings.el and loads.
  (let ((fence (cdr (assq :key yeah-splash--wizard-fields))))
    (goto-char (car fence))
    (insert "qwen-check-key"))
  (yeah-splash--wizard-save)
  (let ((settings (expand-file-name "settings.el" home)))
    (yeah-qwen-check--note
     (file-exists-p settings)
     "the Qwen save wrote no settings.el")
    (when (file-exists-p settings)
      (let ((text (with-temp-buffer
                    (insert-file-contents settings)
                    (buffer-string))))
        (yeah-qwen-check--note
         (not (string-match-p "dashscope" (downcase text)))
         "settings.el still names dashscope")
        (yeah-qwen-check--note
         (string-match-p (regexp-quote (format ":host %S" yeah-qwen-check--host))
                         text)
         "settings.el lost the Token Plan host")
        (yeah-qwen-check--note
         (string-match-p (regexp-quote (format ":endpoint %S" yeah-qwen-check--endpoint))
                         text)
         "settings.el lost the Token Plan endpoint")
        (yeah-qwen-check--note
         (string-match-p
          (regexp-quote ":models '(qwen4-max qwen3.8-max qwen3.8-flash qwen3.7-max qwen3.7-plus qwen3.6-flash)")
          text)
         "settings.el lost the Token Plan models")
        (yeah-qwen-check--note
         (string-match-p (regexp-quote "(setq gptel-model 'qwen4-max)") text)
         "settings.el did not make qwen4-max the default model")))
    ;; The load inside the save configured the live gptel backend.
    (yeah-qwen-check--note
     (and (boundp 'gptel-backend)
          gptel-backend
          (string= (gptel-backend-host gptel-backend) yeah-qwen-check--host))
     "the loaded backend does not listen on the Token Plan host")
    (yeah-qwen-check--note
     (and (boundp 'gptel-backend)
          gptel-backend
          (string= (gptel-backend-endpoint gptel-backend) yeah-qwen-check--endpoint))
     "the loaded backend does not carry the chat completions endpoint")
    (yeah-qwen-check--note
     (eq gptel-model 'qwen4-max)
     "the loaded default model is not qwen4-max")))

(dolist (failure (nreverse yeah-qwen-check--failures))
  (message "wizard-qwen: %s" failure))
(if yeah-qwen-check--failures
    (kill-emacs 1)
  (message "PASS wizard-qwen")
  (kill-emacs 0))

;;; check-wizard-qwen.el ends here
