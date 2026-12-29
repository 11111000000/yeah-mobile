;;; check-product-service-placement.el -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; Wave F of 2026-12-30: the mobile product opens the service placement
;; by default.  With `yeah-product-placement' = `service', the open must
;; start a separate child Emacs (the service) and return its service-ui
;; journal buffer -- never the attached buffer that would share the UI's
;; main thread with the turn.  The check binds the placement to `service',
;; opens a temp project and asserts the buffer is a service-ui buffer and
;; that a live child process carries the service.  The control (forcing
;; the attached branch) makes the return an attached journal.
;;
;; Exit codes: 0 -- the product routes to the service placement;
;; 1 -- it routes to the attached one.

;;; Code:

(require 'cl-lib)
(require 'yeah-product)
(require 'yeah-service-ui)

(defun yeah-check--await (predicate &optional timeout)
  "Pump the event loop until PREDICATE holds, at most TIMEOUT seconds."
  (let ((deadline (+ (float-time) (or timeout 10))))
    (while (and (not (funcall predicate)) (< (float-time) deadline))
      (sit-for 0.05))
    (funcall predicate)))

(let* ((failures nil)
       (root (make-temp-file "yeah-place-root" t))
       (yeah-data-home (make-temp-file "yeah-place-data" t))
       (yeah-product-placement 'service)
       (buffer nil))
  (unwind-protect
      (progn
        (setq buffer (yeah-product-open root nil nil nil nil nil "auto" nil nil))
        (unless (buffer-live-p buffer)
          (push "the product opened no buffer" failures))
        (when (buffer-live-p buffer)
          (with-current-buffer buffer
            (unless (derived-mode-p 'yeah-service-ui-mode)
              (push (format "the open returned %S, not the service placement"
                            major-mode)
                    failures))))
        (unless (yeah-check--await
                 (lambda ()
                   (let ((proc (gethash "mobile" yeah-service--processes)))
                     (and proc (process-live-p proc)))))
          (push "no live service process was started" failures)))
    (ignore-errors (yeah-service-stop "mobile"))
    (when (buffer-live-p buffer) (kill-buffer buffer))
    (ignore-errors (delete-directory root t))
    (ignore-errors (delete-directory yeah-data-home t)))
  (dolist (failure failures)
    (message "service-placement: %s" failure))
  (kill-emacs (if failures 1 0)))

;;; check-product-service-placement.el ends here
