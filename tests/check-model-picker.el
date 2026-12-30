;;; check-model-picker.el --- the model is one tap away on the phone -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:
;;
;; The owner asked for a model chooser reachable from the mode line.
;; The service placement and the attached placement take different
;; control roads, so the check follows both: the mode-line segment
;; carries the picker keymap, a service selection sends
;; `session/set_config_option' with the model option, and an attached
;; selection updates `gptel-model' and journals `session-model'.

;;; Code:

(require 'cl-lib)
(require 'yeah-control)
(require 'yeah-look)
(require 'yeah-service-ui)
(require 'yeah-touch)
(require 'yeah-product)

(defvar check-model-picker--failures nil)

(defun check-model-picker--note (ok what)
  (unless ok
    (setq check-model-picker--failures
          (cons what check-model-picker--failures))
    (message "FAIL %s" what)))

(cl-letf (((symbol-function 'display-multi-font-p) (lambda () t))
          ((symbol-function 'char-displayable-p) (lambda (&rest _) t))
          ((symbol-function 'yeah-faces--android-build-p) (lambda () nil))
          ((symbol-function 'yeah-look--powerline) (lambda (_) nil))
          ((symbol-function 'window-width) (lambda (&optional _) 80)))
  (let* ((view (list :status (list :state 'idle)
                     :session (list :model "deepseek-chat")
                     :usage (list :reported-p nil)))
         (composed (yeah-look--compose view))
         (model (cl-find-if
                 (lambda (part)
                   (and (stringp part)
                        (string-search "deepseek-chat" part)))
                 (delq nil (mapcar (lambda (part)
                                    (when (stringp part) part))
                                  composed))))
         (map (and model
                   (cl-some (lambda (i)
                              (get-text-property i 'keymap model))
                            (number-sequence 0 (1- (length model)))))))
    (check-model-picker--note
     (and map (eq (lookup-key map [mode-line mouse-1])
                  'yeah-mobile-model-picker))
     "the mode-line model lost the picker keymap")
    (check-model-picker--note
     (and model
          (cl-some (lambda (i)
                     (string-match-p
                      "Choose a model"
                      (or (get-text-property i 'help-echo model) "")))
                   (number-sequence 0 (1- (length model)))))
     "the mode-line model lost its picker tooltip")))

;; The service road: the selection is the ACP config option, not a
;; local gptel mutation that the child never sees.
(let ((buffer (generate-new-buffer " *model-service-check*"))
      (request nil))
  (unwind-protect
      (with-current-buffer buffer
        (yeah-service-ui-mode)
        (setq yeah-service-ui--client 'fake-client
              yeah-service-ui--session-id "session-model-check"
              yeah-service-ui--records nil)
        (cl-letf (((symbol-function 'yeah-service-ui--request-control)
                   (lambda (method params &optional _callback)
                     (setq request (list method params))
                     nil)))
          (yeah-mobile--select-model "glm-5.3-flash"))
        (check-model-picker--note
         (equal (car request) "session/set_config_option")
         "the service model selection did not use session/set_config_option")
        (check-model-picker--note
         (and (equal (plist-get (cadr request) :sessionId)
                     "session-model-check")
              (equal (plist-get (cadr request) :configId) "model")
              (equal (plist-get (cadr request) :value) "glm-5.3-flash"))
         "the service model selection carried the wrong option"))
    (kill-buffer buffer)))

;; The attached road: the next run reads gptel-model and the journal
;; records the choice.
(let ((buffer (generate-new-buffer " *model-attached-check*"))
      (written nil)
      (old-model (and (boundp 'gptel-model) gptel-model)))
  (unwind-protect
      (with-current-buffer buffer
        (yeah-journal-mode)
        (setq-local yeah-product--control
                    (yeah-control--make
                     :session (list :id "attached-model-check")))
        (cl-letf (((symbol-function 'yeah-events-write)
                   (lambda (_session type &rest fields)
                     (setq written (list type fields))))
                  ((symbol-function 'yeah-product-render)
                   (lambda (&optional _buffer) nil)))
          (yeah-mobile--select-model "glm-5.3-flash"))
        (check-model-picker--note
         (and (boundp 'gptel-model)
              (equal (format "%s" gptel-model) "glm-5.3-flash"))
         "the attached model selection did not change gptel-model")
        (check-model-picker--note
         (equal (car written) "session-model")
         "the attached model selection did not journal session-model"))
    (when (boundp 'gptel-model)
      (setq gptel-model old-model))
    (kill-buffer buffer)))

(if check-model-picker--failures
    (kill-emacs 1)
  (message "model-picker: the mode line selects the session model")
  (kill-emacs 0))

;;; check-model-picker.el ends here
