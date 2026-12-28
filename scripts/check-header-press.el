;;; check-header-press.el --- the phone's pressed things feed the touch road -*- lexical-binding: t; -*-
;;
;; The verifier of the claim `the-header-press-answers-the-touch-road':
;; header buttons, the in-buffer composer Send and the body-button
;; helper all expose the press the Android touch road counts.  The
;; press itself runs nothing; clean clicks and a guarded drag keep
;; their road.  The old composer header keymap is gone: Send lives
;; inside the field.
;;
;; Exit codes: 0 -- the road holds; 1 -- it broke.

;;; Code:

(require 'cl-lib)
(require 'yeah-touch)
(require 'yeah-compose)

(defvar check-header-press--failures nil
  "The failures this check found.")

(defun check-header-press--road-counts (map key)
  "Return non-nil when the touch road counts KEY of MAP bound."
  (let ((binding (lookup-key map key)))
    (and binding (not (eq binding 'undefined))
         (commandp binding)
         (not (and (symbolp binding)
                   (get binding 'ignored-mouse-command))))))

(defun check-header-press--require-keys (label map keys)
  "Note a failure unless MAP binds every KEY for LABEL."
  (dolist (key keys)
    (unless (check-header-press--road-counts map key)
      (push (format "%s lost %S: %S" label key (lookup-key map key))
            check-header-press--failures))))

(let ((ran nil))
  (condition-case err
      (progn
        ;; One road for a header-line button.
        (let ((header (get-text-property
                       0 'keymap
                       (yeah-touch--header-button
                        "Тест" (lambda () (interactive) (setq ran t))))))
          (check-header-press--require-keys
           "header button" header
           '([header-line down-mouse-1] [header-line down-mouse-3]
             [header-line mouse-1] [header-line mouse-3]
             [header-line drag-mouse-1] [header-line drag-mouse-3]))
          (funcall (lookup-key header [header-line down-mouse-1]))
          (when ran
            (push "the header press ran the action" check-header-press--failures)))
        ;; The composer Send now lives inside the field: its keymap is
        ;; the buffer stage, not a header-line stage.
        (let ((in-field (get-text-property 0 'keymap
                                           (yeah-compose--send-button))))
          (check-header-press--require-keys
           "in-field Send" in-field
           '([down-mouse-1] [down-mouse-3]
             [mouse-1] [mouse-3]
             [drag-mouse-1] [drag-mouse-3] "\r")))
        ;; Every insert-button surface uses the one body keymap.
        (check-header-press--require-keys
         "body-button helper" yeah-touch--button-map
         '([down-mouse-1] [down-mouse-3]
           [mouse-1] [mouse-2] [mouse-3]
           [drag-mouse-1] [drag-mouse-3]
           [touchscreen-down] "\r"))
        ;; the dead keymap of the composer is gone: one road of a press
        (when (boundp 'yeah-compose--send-keymap)
          (push "the composer carries a second keymap of the same press"
                check-header-press--failures)))
    (error
     (push (format "the road raised instead of answering: %S" err)
           check-header-press--failures))))

(dolist (failure check-header-press--failures)
  (message "header-press: %s" failure))
(if check-header-press--failures
    (kill-emacs 1)
  (kill-emacs 0)))

;;; check-header-press.el ends here
