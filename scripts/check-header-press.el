;;; check-header-press.el --- the press of the phone feeds the touch road -*- lexical-binding: t; -*-
;;
;; The verifier of the claim `the-header-press-answers-the-touch-road':
;; every header button and the composer's Send bind the press to a
;; command the touch road counts -- one without the
;; `ignored-mouse-command' property, exactly the predicate
;; touch-screen.el applies at the touch begin (the walk of
;; 2026-12-27: with the press unbound every stylus tap that slid
;; became a scroll, and Send answered the pen only when a tap landed
;; still) -- the press itself runs nothing, the guarded drag and the
;; clean clicks keep their road, and the dead keymap of the composer's
;; Send is gone: one road of a pressed thing, not a second behaviour.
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

(let ((ran nil)
      (buttons (list (yeah-touch--header-button "Тест" (lambda ()
                                             (interactive)
                                             (setq ran t)))
                     (yeah-compose--send-button))))
  (condition-case err
      (progn
        (dolist (stage buttons)
          (let ((map (get-text-property 0 'keymap stage)))
            ;; the press is bound, the road counts it, and it runs nothing
            (dolist (key '([header-line down-mouse-1]
                           [header-line down-mouse-3]))
              (unless (check-header-press--road-counts map key)
                (push (format "the touch road does not count the press %S: %S"
                              key (lookup-key map key))
                      check-header-press--failures)))
            (setq ran nil)
            (funcall (lookup-key map [header-line down-mouse-1]))
            (when ran
              (push "the press ran the action" check-header-press--failures))
            ;; the guarded drag and the clean clicks keep their road
            (dolist (key '([header-line mouse-1] [header-line mouse-3]
                           [header-line drag-mouse-1] [header-line drag-mouse-3]))
              (unless (check-header-press--road-counts map key)
                (push (format "the header road lost %S" key)
                      check-header-press--failures)))))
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
