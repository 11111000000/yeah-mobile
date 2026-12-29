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
;; The second half is the phone of 2026-12-29: when the service cannot
;; start at all (a missing socket, a child that died), the open must not
;; send the person back to the splash with the socket error.  It falls
;; back to the attached placement in this Emacs, so the agent still
;; opens.  The check stubs `yeah-service-open' to signal and asserts the
;; open returns a live attached journal buffer.
;;
;; Exit codes: 0 -- the product routes to the service placement and
;; answers a dead one with the attached road; 1 -- it does not.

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
       (yeah-mobile-home (make-temp-file "yeah-place-home" t))
       (yeah-product-placement 'service)
       (buffer nil)
       (fallback nil))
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
          (push "no live service process was started" failures))
        ;; A dead service must open the attached agent, not signal to the
        ;; splash.
        (let ((yeah-product-placement 'service))
          (cl-letf (((symbol-function 'yeah-service-open)
                     (lambda (&rest _)
                       (signal 'error '("yeah-client-connect: no service on socket")))))
            (setq fallback
                  (yeah-product-open root nil nil nil nil nil "auto" nil nil))))
        (unless (buffer-live-p fallback)
          (push "a dead service returned no buffer" failures))
        (when (buffer-live-p fallback)
          (with-current-buffer fallback
            (unless (derived-mode-p 'yeah-journal-mode)
              (push (format "the fallback returned %S, not a journal"
                            major-mode)
                    failures))
            (when (derived-mode-p 'yeah-service-ui-mode)
              (push "the fallback stayed in the service placement" failures))
            (unless (bound-and-true-p yeah-product--control)
              (push "the fallback opened no attached control" failures)))))
    (ignore-errors (yeah-service-stop "mobile"))
    (when (buffer-live-p buffer) (kill-buffer buffer))
    (when (buffer-live-p fallback) (kill-buffer fallback))
    (ignore-errors (delete-directory root t))
    (ignore-errors (delete-directory yeah-data-home t))
    (ignore-errors (delete-directory yeah-mobile-home t)))
  (dolist (failure failures)
    (message "service-placement: %s" failure))
  (kill-emacs (if failures 1 0)))

;;; check-product-service-placement.el ends here
