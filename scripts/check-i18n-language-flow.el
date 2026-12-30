;;; check-i18n-language-flow.el --- the setting switches the phone surfaces and the answer -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:
;;
;; The end-to-end language contract of the phone (parent waves
;; i298-i300, mobile M3): with the default setting the splash, the
;; settings screen and the menu render English and carry no Cyrillic;
;; with `yeah-language' ru the same surfaces render their Russian
;; labels; the language row of the settings persists the choice into
;; settings.el and back; and the product prompt of the phone names
;; the configured answer language on both settings.  The surfaces
;; read the setting at render time -- this check re-renders them
;; under each setting, the way a tap does.
;;
;; Control (must answer exit 1):
;;   sed -i 's/(setq yeah-language next)/(ignore next)/' payload/yeah-mobile/yeah/yeah-settings.el
;;
;; Exit codes: 0 -- every surface follows the setting; 1 -- a surface
;; stays in the wrong language, the row does not persist, or the
;; prompt does not name the configured language.

;;; Code:

(require 'cl-lib)
(require 'yeah-i18n)
(require 'yeah-i18n-ru)
(require 'yeah-i18n-ru-mobile)
(require 'yeah-splash)
(require 'yeah-settings)
(require 'yeah-touch)
(require 'yeah-product)

;; The bootstrap defines these on the phone; the check declares them
;; special so the let below binds them dynamically for the surfaces.
(defvar yeah-mobile-home nil)
(defvar yeah-mobile-settings nil)

(defvar check-flow--failures nil)

(defun check-flow--note (what ok)
  "Note WHAT unless OK."
  (unless ok (push what check-flow--failures)))

(defun check-flow--buffer-text (name)
  "Return the text of the buffer NAME, or an empty string."
  (let ((buffer (get-buffer name)))
    (if buffer
        (with-current-buffer buffer
          (buffer-substring-no-properties (point-min) (point-max)))
      "")))

(let ((yeah-mobile-home (make-temp-file "yeah-flow-home-" t)))
  ;; 1. The default setting renders English, no Cyrillic.
  (let ((yeah-language 'en))
    (yeah-splash-show)
    (let ((text (check-flow--buffer-text "*splash*")))
      (check-flow--note "the en splash carries Cyrillic"
                        (not (string-match-p "[А-Яа-яЁё]" text)))
      (check-flow--note "the en splash misses its primary button"
                        ;; The splash button's label is one atomic tap
                        ;; target: its spaces are no-break spaces (the
                        ;; walk of 2026-12-30), so the search reads the
                        ;; characters the button carries.
                        (or (string-match-p (yeah-touch--label-key "Open the agent") text)
                            (string-match-p (yeah-touch--label-key "Set up the key") text))))
    (yeah-settings-open)
    (let ((text (check-flow--buffer-text "*Yeah настройки*")))
      (check-flow--note "the en settings carry Cyrillic"
                        (not (string-match-p "[А-Яа-яЁё]" text)))
      (check-flow--note "the en settings miss the Language row"
                        (string-match-p "Language" text)))
    (yeah-touch--global-menu-open)
    (let ((text (check-flow--buffer-text "*Yeah меню*")))
      (check-flow--note "the en menu carries Cyrillic"
                        (not (string-match-p "[А-Яа-яЁё]" text)))
      (check-flow--note "the en menu misses the Screens section"
                        (string-match-p "Screens" text)))
    (yeah-touch--menu-close))
  ;; 2. The Russian setting renders the Russian labels.
  (let ((yeah-language 'ru))
    (yeah-splash-show)
    (let ((text (check-flow--buffer-text "*splash*")))
      (check-flow--note "the ru splash misses its primary button"
                        (or (string-match-p (yeah-touch--label-key "Открыть агента") text)
                            (string-match-p (yeah-touch--label-key "Настроить ключ") text))))
    (yeah-settings-open)
    (let ((text (check-flow--buffer-text "*Yeah настройки*")))
      (check-flow--note "the ru settings miss the Язык row"
                        (string-match-p "Язык" text)))
    (yeah-touch--global-menu-open)
    (let ((text (check-flow--buffer-text "*Yeah меню*")))
      (check-flow--note "the ru menu misses the Экраны section"
                        (string-match-p "Экраны" text)))
    (yeah-touch--menu-close))
  ;; 3. The language row persists the choice and cycles back.
  (let ((settings (expand-file-name "settings.el" yeah-mobile-home))
        (yeah-language 'en))
    (with-temp-file settings (insert ";;; settings.el --- test -*- lexical-binding: t; -*-\n"))
    (yeah-settings--language-cycle)
    (check-flow--note "the cycle did not switch to ru"
                      (eq yeah-language 'ru))
    (check-flow--note "the cycle did not persist ru into settings.el"
                      (string-match-p "(setq yeah-language 'ru)"
                                      (with-temp-buffer
                                        (insert-file-contents settings)
                                        (buffer-string))))
    (yeah-settings--language-cycle)
    (check-flow--note "the cycle did not switch back to en"
                      (eq yeah-language 'en))
    (check-flow--note "the cycle did not persist en into settings.el"
                      (string-match-p "(setq yeah-language 'en)"
                                      (with-temp-buffer
                                        (insert-file-contents settings)
                                        (buffer-string)))))
  ;; 4. The product prompt of the phone names the configured language.
  (let ((root (make-temp-file "yeah-flow-root-" t)))
    (let ((yeah-language 'en))
      (check-flow--note "the en product prompt misses the English clause"
                        (string-match-p "written in English"
                                        (yeah-product--system-prompt root))))
    (let ((yeah-language 'ru))
      (check-flow--note "the ru product prompt misses the Russian clause"
                        (string-match-p "written in Russian"
                                        (yeah-product--system-prompt root))))
    (ignore-errors (delete-directory root t)))
  (ignore-errors (delete-directory yeah-mobile-home t)))

(dolist (failure check-flow--failures)
  (message "i18n-language-flow: %s" failure))
(kill-emacs (if check-flow--failures 1 0))

;;; check-i18n-language-flow.el ends here
