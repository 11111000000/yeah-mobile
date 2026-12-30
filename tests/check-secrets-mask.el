;;; check-secrets-mask.el --- provider keys stay out of the agent's eyes -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:
;;
;; The live phone of 2026-12-30 let `read' print settings.el, and the
;; DeepSeek key reached the journal.  This check holds the mobile guard:
;; settings and secret files are refused by read/grep, hidden from
;; discovery, and known keys are masked at the one tool-result boundary.

;;; Code:

(require 'cl-lib)
(require 'yeah-result)
(require 'yeah-secrets)

(defvar check-secrets--failures nil)

(defun check-secrets--note (ok what)
  "Record WHAT unless OK."
  (unless ok
    (setq check-secrets--failures (cons what check-secrets--failures))))

(let* ((dir (make-temp-file "yeah-secrets-" t))
       (settings (expand-file-name "settings.el" dir))
       (secret "plain-provider-key-12345")
       (gptel-api-key secret)
       (yeah-mobile-provider-keys
        (list (cons "deepseek" secret)
              (cons "qwen" "qwen-secret-67890"))))
  (unwind-protect
      (progn
        (with-temp-file settings (insert "(setq gptel-api-key \"x\")\n"))
        (with-temp-file (expand-file-name "safe.txt" dir) (insert "safe\n"))
        (check-secrets--note
         (yeah-secrets--sensitive-path-p settings)
         "settings.el is not recognized as a secret file")
        (check-secrets--note
         (let ((result (yeah-files--read settings)))
           (and (not (plist-get result :ok))
                (string-match-p "protected" (or (plist-get result :error) ""))))
         "the read tool did not refuse settings.el")
        (check-secrets--note
         (let ((result (yeah-files--grep "\\(.\\)" settings)))
           (and (not (plist-get result :ok))
                (string-match-p "protected" (or (plist-get result :error) ""))))
         "the grep tool did not refuse settings.el")
        (let ((files (plist-get (yeah-files--discover dir) :files)))
          (check-secrets--note
           (and (cl-some (lambda (f) (string-suffix-p "safe.txt" f)) files)
                (not (cl-some #'yeah-secrets--sensitive-path-p files)))
           "discovery exposed a secret file"))
        (let ((result (yeah-result-bound
                       (yeah-result-ok (format "key=%s other=%s"
                                               secret "qwen-secret-67890"))
                       4096)))
          (check-secrets--note
           (and (not (string-match-p (regexp-quote secret)
                                     (plist-get result :content)))
                (not (string-match-p "qwen-secret-67890"
                                     (plist-get result :content)))
                (string-match-p "\\*\\*\\*" (plist-get result :content)))
           "the tool result leaked a known provider key"))
        (let ((result (yeah-result-bound
                       (format "Authorization: Bearer sk-abcdefghijk")
                       4096)))
          (check-secrets--note
           (not (string-match-p "sk-abcdefghijk" (format "%S" result)))
           "the named sk- pattern reached the tool result")))
    (ignore-errors (delete-directory dir t))))

(dolist (failure check-secrets--failures)
  (message "secrets-mask: %s" failure))
(if check-secrets--failures
    (kill-emacs 1)
  (message "secrets-mask: the agent sees no provider key")
  (kill-emacs 0))

;;; check-secrets-mask.el ends here
