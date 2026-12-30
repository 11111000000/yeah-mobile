;;; check-service-init-carries-gptel.el -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The phone of 2026-12-29 answered "no service on ...yeah-service-
;; mobile.sock".  One half of the cause was the service program
;; (/proc/self/exe on the port, fixed in the kernel); the other half is
;; here: the clean service child starts with -Q --batch and loads only
;; the :init-file it is given.  v0.74 gave it settings.el alone, which
;; runs (require 'gptel-openai) / (gptel-make-openai ...) with no gptel
;; on the child's load-path -- the child died before it bound its
;; socket.  yeah-product--service-init-file now writes service-init.el:
;; the payload's load-path, (require 'gptel), (require 'yeah-gptel)
;; and then settings.el.  This check builds the installed layout in a
;; temp HOME, writes the init, runs a clean child Emacs on that init
;; alone, and asserts the child ends with gptel-backend, the model and
;; yeah-gptel-request available.
;;
;; Exit codes: 0 -- the clean child is configured; 1 -- it is not.

;;; Code:

(require 'cl-lib)
(require 'yeah-product)

(defvar check-service-init--failures nil
  "Failures this check found.")

(defun check-service-init--note (ok what)
  "Record WHAT unless OK holds."
  (unless ok (push what check-service-init--failures)))

(let* ((repo (expand-file-name "."))
       (payload (expand-file-name "payload/yeah-mobile" repo))
       (home (make-temp-file "yeah-svc-home" t))
       (emacs-dir (expand-file-name ".emacs.d" home))
       (mobile (expand-file-name "yeah-mobile" emacs-dir))
       (lib (expand-file-name "lib" mobile))
       (bin (expand-file-name "bin" home))
       (client (expand-file-name "emacsclient" bin))
       (expected-server (expand-file-name "server"
                                          (expand-file-name "run" mobile)))
       (user-emacs-directory (file-name-as-directory emacs-dir))
       (yeah-mobile-home mobile)
       (process-environment (cons (concat "HOME=" home) process-environment))
       (default-directory (file-name-as-directory home))
       (emacs (expand-file-name invocation-name invocation-directory)))
  (unwind-protect
      (progn
        (make-directory lib t)
        (make-directory bin t)
        (with-temp-file client
          (insert "#!/bin/sh\n"))
        (set-file-modes client #o755)
        (dolist (pkg '("yeah" "gptel" "compat" "transient" "nerd-icons"))
          (make-symbolic-link (expand-file-name pkg payload)
                              (expand-file-name pkg lib) t))
        (let ((settings (expand-file-name "settings.el" mobile)))
          (copy-file (expand-file-name "settings-template.el" payload)
                     settings t)
          (with-temp-buffer
            (insert-file-contents settings)
            (goto-char (point-max))
            (insert "\n(setq gptel-api-key \"check-provider-key\")\n"
                    "(setq yeah-mobile-provider-id 'groq)\n")
            (write-region (point-min) (point-max) settings nil 'silent)))
        (let ((init (yeah-product--service-init-file)))
          (check-service-init--note
           (and (stringp init) (file-exists-p init))
           "yeah-product--service-init-file wrote no init file")
          (let ((out (generate-new-buffer " *service-init-out*")))
            (unwind-protect
                (let ((status
                       (call-process
                        emacs nil out nil "-Q" "--batch" "-l" init
                        "--eval"
                        (concat
                         "(princ (format \"%S\" (list"
                         " (and (boundp 'gptel-backend) (not (null gptel-backend)))"
                         " (fboundp 'yeah-gptel-request)"
                         " (and (boundp 'gptel-model) gptel-model)"
                         " (equal (getenv \"YEAH_ACP_ACCOUNT_GROQ_KEY\") \"check-provider-key\")"
                         " (equal yeah-bridge-program " (format "%S" client) ")"
                         " (equal yeah-bridge-server " (format "%S" expected-server) ")"
                         " (equal (executable-find \"emacsclient\") " (format "%S" client) ")"
                         " (and (yeah-tools-get \"bridge__eval\") t)"
                         " (and (yeah-tools-get \"bridge__buffer_read\") t)"
                         " (and (yeah-tools-get \"bridge__buffer_edit\") t)"
                         "))))"))))
                  (with-current-buffer out
                    (princ (buffer-string))
                    (check-service-init--note
                     (eql status 0)
                     (format "the clean child exited %S: %s"
                             status (string-trim (buffer-string) "[ \t\n]+" "[ \t\n]+")))
                    (check-service-init--note
                     (string-match-p "(t t glm-5.3-flash t t t t t t t)"
                                     (buffer-string))
                     (format "the clean child ended with %s, not (t t glm-5.3-flash t t t t t t t)"
                             (string-trim (buffer-string) "[ \t\n]+" "[ \t\n]+")))))
              (kill-buffer out)))))
    (ignore-errors (delete-directory home t))))

(dolist (failure check-service-init--failures)
  (message "service-init: %s" failure))
(kill-emacs (if check-service-init--failures 1 0))

;;; check-service-init-carries-gptel.el ends here
