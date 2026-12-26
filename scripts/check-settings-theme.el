;;; check-settings-theme.el --- the theme line is replaced whole -*- lexical-binding: t; -*-

(require 'cl-lib)

(defvar yeah-mobile-home nil
  "The home of the mobile payload; bound by the placement.")

(require 'yeah-splash)

(condition-case err
    (let* ((home (make-temp-file "yeah-theme-" t))
           (settings (expand-file-name "settings.el" home)))
      (make-directory (expand-file-name "lib" home) t)
      (with-temp-file (expand-file-name "lib/settings-template.el" home)
        (insert ";;; settings.el --- test template\n"))
      (with-temp-file settings
        (insert "(setq gptel-api-key \"old\")\n"
                "(load-theme 'modus-operandi t)\n"))
      (let ((yeah-mobile-home home))
        ;; A phone without an enabled theme writes the dark choice;
        ;; the fake load keeps the check off the display.
        (let ((custom-enabled-themes nil))
          (cl-letf (((symbol-function 'load-theme) #'ignore))
            (yeah-mobile--theme-toggle)))
        (with-temp-buffer
          (insert-file-contents settings)
          (goto-char (point-min))
          (let ((forms))
            (condition-case nil
                (while t (push (read (current-buffer)) forms))
              (end-of-file))
            (unless (member '(load-theme 'modus-vivendi t) forms)
              (error "the dark theme line is not whole: %S" forms))))
        ;; The dark theme is now recorded, so the next tap writes the
        ;; light line over the whole previous line.
        (let ((custom-enabled-themes '(modus-vivendi)))
          (cl-letf (((symbol-function 'disable-theme) #'ignore)
                    ((symbol-function 'load-theme) #'ignore))
            (yeah-mobile--theme-toggle))))
      (with-temp-buffer
        (insert-file-contents settings)
        (goto-char (point-min))
        (let ((forms))
          (condition-case nil
              (while t (push (read (current-buffer)) forms))
            (end-of-file))
          (unless (member '(load-theme 'modus-operandi t) forms)
            (error "the light theme line is not whole"))))
      (message "check-settings-theme: the theme line is replaced whole"))
  (error
   (message "check-settings-theme: FAIL %S" (error-message-string err))
   (kill-emacs 1)))

;;; check-settings-theme.el ends here
