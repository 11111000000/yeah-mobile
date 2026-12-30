;;; check-free-ai-methods.el --- the phone reads the method snapshot -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; The phone does not install yeah-free-ai.  It bundles the generated
;; JSON snapshot and feeds it into the one wizard it already has:
;; free and local methods first, the static paid presets after them.
;; A local method saves no key, a keyed method writes the key into
;; settings.el only, and the service child carries it one way into the
;; accounts environment.  This check walks the real picker and save.

;;; Code:

(require 'cl-lib)
(require 'json)
(require 'yeah-i18n)
(require 'yeah-splash)
(require 'yeah-touch)

(defvar yeah-mobile-home)
(defvar yeah-check-free-ai--failures nil)

(defun yeah-check-free-ai--note (ok what)
  "Record WHAT unless OK holds."
  (unless ok (push what yeah-check-free-ai--failures)))

(defun yeah-check-free-ai--set-field (name value)
  "Overwrite wizard field NAME with VALUE."
  (let ((fence (cdr (assq name yeah-splash--wizard-fields))))
    (unless fence
      (error "the wizard has no field %S" name))
    (with-current-buffer "*Yeah мастер*"
      (let ((inhibit-read-only t))
        (goto-char (car fence))
        (delete-region (car fence) (cdr fence))
        (insert value)
        (set-marker (cdr fence) (point))))))

(defun yeah-check-free-ai--file-text (file)
  "Return FILE as a string."
  (with-temp-buffer
    (insert-file-contents file)
    (buffer-string)))

(let* ((root (directory-file-name
              (expand-file-name ".." (file-name-directory load-file-name))))
       (snapshot (expand-file-name
                  "payload/yeah-mobile/yeah/free-ai-methods.json" root))
       (home (make-temp-file "yeah-free-ai-mobile" t))
       (origin (generate-new-buffer " *free-ai-origin*"))
       (yeah-mobile-home home))
  (unwind-protect
      (progn
        (make-directory (expand-file-name "lib/yeah" home) t)
        (copy-file snapshot
                   (expand-file-name "lib/yeah/free-ai-methods.json" home) t)
        (let* ((methods (yeah-splash--free-ai-methods))
               (ids (mapcar #'car methods))
               (all (yeah-splash--wizard-all-presets)))
          (yeah-check-free-ai--note
           (> (length methods) 10)
           "the phone did not load the free-method snapshot")
          (yeah-check-free-ai--note
           (= (length ids) (length (cl-delete-duplicates ids :test #'eq)))
           "the free-method snapshot carries duplicate ids")
          (dolist (id '(openrouter ollama pollinations))
            (yeah-check-free-ai--note
             (member id ids)
             (format "the phone snapshot lacks %s" id)))
          (yeah-check-free-ai--note
           (cl-find 'openai all :key #'car)
           "the static paid presets disappeared from the phone wizard")
          (yeah-check-free-ai--note
           (cl-every (lambda (preset)
                       (plist-get (cdr preset) :free-ai))
                     (cl-subseq all 0 (length methods)))
           "the free presets do not lead the phone wizard"))
        (switch-to-buffer origin)
        (yeah-splash--wizard-open)
        (let ((picker (with-current-buffer "*Yeah мастер*" (buffer-string))))
          (yeah-check-free-ai--note
           (string-match-p "Legal free and trial methods" picker)
           "the picker has no free-method group")
          (yeah-check-free-ai--note
           (string-match-p "Paid providers" picker)
           "the picker lost the paid-provider group")
          (yeah-check-free-ai--note
           (< (or (string-match-p "Legal free and trial methods" picker)
                  1000000)
              (or (string-match-p "Paid providers" picker) 0))
           "the paid providers precede the free methods")
          (yeah-check-free-ai--note
           (< (or (string-match-p "OpenRouter" picker) 1000000)
              (or (string-match-p "Paid providers" picker) 0))
           "OpenRouter does not sit in the free group")
          (yeah-check-free-ai--note
           (< (or (string-match-p
                   (yeah-touch--label-key "Ollama (local)") picker)
                  1000000)
              (or (string-match-p "Paid providers" picker) 0))
           "the local Ollama preset does not sit in the free group"))
        ;; A local method asks no key and writes an HTTP OpenAI backend.
        (yeah-splash--wizard-form 'ollama)
        (yeah-check-free-ai--note
         (null (assq :key yeah-splash--wizard-fields))
         "the local method asked for an API key")
        (yeah-check-free-ai--note
         (equal (yeah-splash--wizard-read :host) "127.0.0.1:11434")
         "the local method lost its host")
        (yeah-splash--wizard-save)
        (let* ((settings (expand-file-name "settings.el" home))
               (text (and (file-exists-p settings)
                          (yeah-check-free-ai--file-text settings))))
          (yeah-check-free-ai--note
           (and (stringp text)
                (string-match-p
                 (regexp-quote "(setq yeah-mobile-provider-id \"ollama\")") text))
           "the local save did not name the provider")
         (yeah-check-free-ai--note
          (and (stringp text)
               (string-match-p
                (regexp-quote "(setq yeah-mobile-provider-auth \"none\")") text))
          "the local save did not name its auth kind")
         (yeah-check-free-ai--note
           (and (stringp text)
                (string-match-p (regexp-quote ":protocol \"http\"") text))
           "the local save did not use http")
          (yeah-check-free-ai--note
           (and (stringp text)
                (string-match-p (regexp-quote ":key nil") text))
           "the local save still asked the backend for a key")
          (yeah-check-free-ai--note
           (and (stringp text)
                (string-match-p (regexp-quote "(setq gptel-api-key \"\")") text))
           "the local save carried a non-empty key line")
         (yeah-check-free-ai--note
          (and (stringp text)
               (string-match-p (regexp-quote "(setq yeah-mobile-provider-keys 'nil)") text))
          "the local save stored a key in the provider map"))
        ;; A keyed free method keeps the key in settings.el only.
        (switch-to-buffer origin)
        (yeah-splash--wizard-open)
        (yeah-splash--wizard-form 'groq)
        (yeah-check-free-ai--note
         (assq :key yeah-splash--wizard-fields)
         "the keyed free method asked no key")
        (yeah-check-free-ai--set-field :key "check-free-ai-key")
        (yeah-splash--wizard-save)
        (let* ((settings (expand-file-name "settings.el" home))
               (text (and (file-exists-p settings)
                          (yeah-check-free-ai--file-text settings))))
          (yeah-check-free-ai--note
           (and (stringp text)
                (string-match-p (regexp-quote "(setq gptel-api-key \"check-free-ai-key\")") text))
           "the keyed save lost the key")
          (yeah-check-free-ai--note
           (and (stringp text)
                (string-match-p (regexp-quote "(setq yeah-mobile-provider-id \"groq\")") text))
           "the keyed save lost the provider id")
         (yeah-check-free-ai--note
          (and (stringp text)
               (string-match-p
                (regexp-quote
                 "(setq yeah-mobile-provider-keys '((\"groq\" . \"check-free-ai-key\")))")
                text))
          "the keyed save lost the durable provider key")
          (yeah-check-free-ai--note
           (and (stringp text)
                (string-match-p (regexp-quote ":protocol \"https\"") text))
           "the keyed save did not use https"))
        (setq yeah-check-free-ai--failures
              (nreverse yeah-check-free-ai--failures)))
    (when (buffer-live-p origin) (kill-buffer origin))
    (ignore-errors (delete-directory home t)))
  (dolist (failure yeah-check-free-ai--failures)
    (princ (format "FAIL: %s\n" failure)))
  (princ (if yeah-check-free-ai--failures
            "FAIL free-ai-methods\n"
          "PASS free-ai-methods\n"))
  (kill-emacs (if yeah-check-free-ai--failures 1 0)))

;;; check-free-ai-methods.el ends here
