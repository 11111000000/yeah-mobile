#!/usr/bin/env bash
# The wizard flow check: form writable, key lands in the fence, the
# candidate loads, settings.el carries key + cookie + backend, the
# settings screen opens and the foreign-screen tool bar map holds its
# four global buttons.
# Run: ./scripts/check-wizard.sh   (needs emacs 30+ on PATH; the
# plist-get/(require ...) semantics follow the payload's emacs 31)
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
exec emacs -Q --batch -L "$HERE/payload/yeah-mobile/yeah" -L "$HERE/payload/yeah-mobile/gptel" --eval '(progn
  (require (quote gptel))
  (require (quote gptel-openai))
  (require (quote yeah-splash))
  (require (quote yeah-settings))
  (require (quote yeah-touch))
  (setq yeah-mobile-home (make-temp-file "yeah-wiz" t))
  (make-directory (expand-file-name "lib" yeah-mobile-home) t)
  (copy-file (expand-file-name "payload/yeah-mobile/settings-template.el" (getenv "PWD"))
             (expand-file-name "lib/settings-template.el" yeah-mobile-home) t)
  (yeah-splash--wizard-form (quote zai-chat))
  (with-current-buffer "*Yeah мастер*"
    (when buffer-read-only (error "E2: form read-only"))
    (let ((fence (cdr (assq :key yeah-splash--wizard-fields))))
      (goto-char (car fence))
      (insert "secret-key-123"))
    (yeah-splash--wizard-save))
  (let* ((file (expand-file-name "settings.el" yeah-mobile-home))
         (content (with-temp-buffer (insert-file-contents file) (buffer-string))))
    (unless (string-match-p "secret-key-123" content) (error "E4: key lost"))
    (unless (string-match-p "lexical-binding" (car (split-string content "\n" t))) (error "E4: no cookie"))
    (unless (string-match-p "gptel-make-openai" content) (error "E4: no backend"))
    (when (file-exists-p (concat file ".tmp")) (error "E4: tmp left"))
    (with-temp-buffer (insert-file-contents file) (condition-case e (progn (emacs-lisp-mode) (check-parens)) (error (error "E5: %S" e)))))
  (yeah-settings-open)
  (unless (get-buffer "*Yeah настройки*") (error "E6: no settings buffer"))
  (let ((map (yeah-touch--build-tool-bar-map)) (n 0))
    (map-keymap (lambda (_e _b) (setq n (1+ n))) map)
    (unless (= n 4) (error "E7: toolbar %d" n)))
  (message "WIZARD FLOW OK: 4/4"))'
