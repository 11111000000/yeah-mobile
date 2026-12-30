;;; check-wizard-return.el --- the save ends the wizard -*- lexical-binding: t; -*-
;;
;; The verifier of the claim `the-wizard-save-returns-to-its-origin':
;; a successful save writes the provider and hands the screen back to
;; the buffer the wizard was opened over -- the wizard buffer dies
;; with its work, and an error on the form keeps it for the fix.  The
;; check walks the real save: the wizard form of a preset, the fields
;; it prefills, and the write into a temporary mobile home.

(require 'cl-lib)
(require 'yeah-i18n)
(require 'yeah-splash)
(require 'yeah-touch)

(defvar yeah-mobile-home
  "The mobile home the wizard writes its settings.el into.")

(defvar yeah-wizard-check--failures nil
  "The failures this check found.")

(defun yeah-wizard-check--note (ok what)
  "Record a failure named WHAT unless OK holds."
  (unless ok
    (push what yeah-wizard-check--failures)))

(let* ((home (make-temp-file "yeah-wizard-home" t))
       (origin (get-buffer-create "*wizard-return-origin*"))
       (yeah-mobile-home home)
       (yeah-mobile-provider-auth nil)
       (yeah-mobile-provider-keys nil))
  ;; The wizard opens over the origin buffer: the road home is where
  ;; the person read before the wizard took the screen.
  (switch-to-buffer origin)
  (yeah-splash--wizard-open)
  (yeah-wizard-check--note
   (string= (buffer-name) "*Yeah мастер*")
   "the wizard did not open its picker screen")
  ;; The form of a real paid preset: the host, endpoint and models
  ;; come prefilled; the key is filled so Save is valid.
  (yeah-splash--wizard-form 'zai-chat)
  (let ((fence (cdr (assq :key yeah-splash--wizard-fields))))
    (goto-char (car fence))
    (delete-region (car fence) (cdr fence))
    (insert "wizard-return-key")
    (set-marker (cdr fence) (point)))
  (yeah-wizard-check--note
   (string= (buffer-name) "*Yeah мастер*")
   "the wizard did not open its form")
  (yeah-splash--wizard-save)
  (yeah-wizard-check--note
   (eq (current-buffer) origin)
   "the save did not return to the buffer the wizard opened over")
  (yeah-wizard-check--note
   (not (get-buffer "*Yeah мастер*"))
   "the wizard buffer survived its own save")
  (yeah-wizard-check--note
   (file-exists-p (expand-file-name "settings.el" home))
   "the save wrote no settings.el"))

;; An error on the form keeps the wizard for the fix: an empty key of
;; a preset that requires one refuses the save and stays on the form.
(let* ((home (make-temp-file "yeah-wizard-refused" t))
       (origin (get-buffer-create "*wizard-refused-origin*"))
       (yeah-mobile-home home)
       (preset-entry (cl-find 'anthropic yeah-splash--wizard-presets
                              :key #'car)))
  (when preset-entry
    (switch-to-buffer origin)
    (yeah-splash--wizard-open)
    (let ((yeah-splash--wizard-presets
           (list (append preset-entry '(:key-required t)))))
      (yeah-splash--wizard-form 'anthropic)
      (yeah-splash--wizard-save)
      (yeah-wizard-check--note
       (string= (buffer-name) "*Yeah мастер*")
       "a refused save abandoned the form")
      (yeah-wizard-check--note
       (not (file-exists-p (expand-file-name "settings.el" home)))
       "a refused save wrote settings.el"))))

;; The dashboard is re-rendered on the way home: a save that lands on
;; the splash must replace the key line the splash drew before it.
;; The walk of 2026-12-27 read «не настроен» on the splash in the
;; same minute the echo area said «провайдер записан и загружен».
(let* ((home (make-temp-file "yeah-wizard-splash" t))
       (yeah-mobile-home home))
  (setq gptel-api-key nil)
  (yeah-splash-show)
  (let ((splash (get-buffer "*splash*")))
    (switch-to-buffer splash)
    (yeah-wizard-check--note
     (with-current-buffer splash
       (goto-char (point-min))
       (search-forward (yeah-tr "API key: not configured — paste it in the settings") nil t))
     "the splash did not draw its key-missing state")
    (yeah-splash--wizard-open)
    (yeah-splash--wizard-form 'zai-chat)
    (let ((fence (cdr (assq :key yeah-splash--wizard-fields))))
      (goto-char (car fence))
      (insert "splash-check-key"))
    (yeah-splash--wizard-save)
    (yeah-wizard-check--note
     (and (buffer-live-p splash)
          (with-current-buffer splash
            (goto-char (point-min))
            (and (search-forward (yeah-tr "API key: configured") nil t)
                 (not (search-forward (yeah-tr "API key: not configured — paste it in the settings") nil t)))))
     "the save left the splash with its stale key-missing picture")
    (yeah-wizard-check--note
     (not (get-buffer "*Yeah мастер*"))
     "the wizard buffer survived its own save")))

;; A cold UI starts with no gptel-api-key variable.  The splash must
;; read settings.el before it draws the key line.
(let* ((home (make-temp-file "yeah-wizard-cold" t))
       (yeah-mobile-home home)
       (gptel-api-key nil)
       (yeah-mobile-provider-auth nil)
       (yeah-mobile-provider-keys nil))
  (with-temp-file (expand-file-name "settings.el" home)
    (insert "(setq gptel-api-key \"cold-key\")\n"))
  (yeah-splash--load-settings)
  (yeah-splash-show)
  (yeah-wizard-check--note
   (and (equal gptel-api-key "cold-key")
        (with-current-buffer (get-buffer "*splash*")
          (goto-char (point-min))
          (search-forward (yeah-tr "API key: configured") nil t)))
   "cold start: settings.el was not read before the splash key line"))

;; Keys belong to their provider: a DeepSeek key never prefills Qwen.
(let ((yeah-mobile-provider-keys nil)
      (gptel-api-key "deepseek-key")
      (yeah-mobile-provider-id 'deepseek))
  (setq yeah-mobile-provider-keys
        (yeah-splash--remember-provider-key "deepseek" "deepseek-key"))
  (setq yeah-mobile-provider-keys
        (yeah-splash--remember-provider-key "qwen" "qwen-key"))
  (yeah-wizard-check--note
   (equal (yeah-splash--provider-key "deepseek") "deepseek-key")
   "provider-key: DeepSeek key was lost")
  (yeah-wizard-check--note
   (equal (yeah-splash--provider-key "qwen") "qwen-key")
   "provider-key: Qwen key was lost")
  (yeah-wizard-check--note
   (equal (yeah-splash--provider-key "openai") "")
   "provider-key: an unrelated provider inherited the active key")
  (let ((yeah-mobile-home (make-temp-file "yeah-wizard-qwen" t)))
    (yeah-splash--wizard-form 'qwen)
    (yeah-wizard-check--note
     (equal (yeah-splash--wizard-read :key) "qwen-key")
     "provider-key: the Qwen form did not prefill its own key")))

;; The key field is a boxed, padded stage, not two literal brackets.
(let ((yeah-mobile-home (make-temp-file "yeah-wizard-field" t)))
  (yeah-splash--wizard-form 'deepseek)
  (with-current-buffer (get-buffer "*Yeah мастер*")
    (let* ((fence (cdr (assq :key yeah-splash--wizard-fields)))
           (text (buffer-substring-no-properties (car fence) (cdr fence))))
      (yeah-wizard-check--note
       (and fence (>= (length text) 12))
       "key-field: the empty field is not a finger-sized target")
      (yeah-wizard-check--note
       (not (string-match-p "\\[\\]" text))
       "key-field: the field still draws two brackets")
      (yeah-wizard-check--note
       (eq (get-text-property (car fence) 'face)
           'yeah-splash--field-face)
       "key-field: the field has no boxed face"))))

(dolist (failure yeah-wizard-check--failures)
  (message "wizard-return: %s" failure))
(if yeah-wizard-check--failures
    (kill-emacs 1)
  (kill-emacs 0))

;;; check-wizard-return.el ends here
