;;; check-settings-repair.el --- the wizard repairs, the beat is silent -*- lexical-binding: t; -*-
;;
;; The verifier of `the-wizard-repairs-and-the-phone-stops-buzzing':
;; a broken settings.el (unbalanced parentheses) is repaired by the
;; wizard with the broken file kept as .broken-TIME; the strip cannot
;; break redisplay; the refresh timer swallows the errors of a beat
;; and stays silent on a hidden frame.

(require 'cl-lib)
(defvar yeah-mobile-home nil
  "The home of the mobile payload; bound by the placement.")
(require 'yeah-splash)
(require 'yeah-touch)

(condition-case err
    (progn
      (let* ((home (make-temp-file "yeah-home-" t))
             (settings (expand-file-name "settings.el" home)))
        (make-directory (expand-file-name "lib" home) t)
        (with-temp-file (expand-file-name "lib/settings-template.el" home)
          (insert ";;; settings.el --- test template\n"))
        (with-temp-file settings
          (insert "(setq gptel-api-key \"old\")\n"
                  "(setq broken 'unbalanced\n"))
        (let ((yeah-mobile-home home))
          (cl-letf (((symbol-function 'yeah-splash--wizard-preset)
                     (lambda ()
                       (cons "test"
                             '(:feature gptel-openai
                               :constructor gptel-make-openai
                               :key-required t))))
                    ((symbol-function 'yeah-splash--wizard-read)
                     (lambda (name)
                       (pcase name
                         (:key "test-key")
                         (:host "test-host")
                         (:endpoint "/v1")
                         (:models "test-model")))))
            (yeah-splash--wizard-save)))
        (unless (file-exists-p settings)
          (error "settings.el is gone"))
        (unless (condition-case nil
                   (progn (load settings nil t) t)
                 (error nil))
          (error "settings.el still does not load"))
        (unless (directory-files home nil "\\.broken-")
          (error "the broken file was not kept")))
      (cl-letf (((symbol-function 'derived-mode-p)
                 (lambda (&rest _) (error "boom"))))
        (let ((strip (yeah-touch--header-strip)))
          (unless (string-empty-p strip)
            (error "a strip error breaks the redisplay: %S" strip))))
      (let ((source (with-temp-buffer
                      (insert-file-contents
                       "payload/yeah-mobile/yeah/yeah-product.el")
                      (buffer-string))))
        (unless (and (string-match-p "condition-case nil" source)
                     (string-match-p "frame-visible-p" source))
          (error "the refresh timer can still ring the bell in a loop")))
      (message "check-settings-repair: the wizard repairs, the beat is silent"))
  (error
   (message "check-settings-repair: FAIL %S" (error-message-string err))
   (kill-emacs 1)))
