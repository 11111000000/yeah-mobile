;;; check-product-restart.el --- restart the attached controller in place -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:
;;
;; The attached placement must keep its journal buffer and durable
;; history when the person restarts a dead or wedged agent.  This check
;; builds a real attached session and controller with a non-network
;; transport, then restarts it through the public command.

;;; Code:

(require 'cl-lib)
(require 'yeah-product)
(require 'yeah-session)
(require 'yeah-control)

(defvar check-product-restart--failures nil)

(defun check-product-restart--note (ok what)
  (unless ok
    (setq check-product-restart--failures
          (cons what check-product-restart--failures))
    (message "FAIL %s" what)))

(let* ((root (make-temp-file "yeah-product-restart-root-" t))
       (home (make-temp-file "yeah-product-restart-home-" t))
       (yeah-data-home home)
       (yeah-product-placement 'attached)
       (session (yeah-session-open
                 "restart-session"
                 (yeah-product-session-root root)
                 root))
       (control
        (yeah-control-new
         session
         (lambda (_prompt _callback) nil)
         (lambda (_request) (list :effect :deny :reply :reject))))
       (journal
        (yeah-journal-open
         (yeah-product--driver control)
         (yeah-product--view control "build" root)
         "*Yeah product restart check*"))
       (buffer (yeah-journal-buffer journal)))
  (yeah-session-append session
                       (list :type "user-message" :payload "keep this history"))
  (unwind-protect
      (with-current-buffer buffer
        (yeah-mode)
        (setq yeah-journal--current journal
              yeah-product--control control
              yeah-product--profile "build"
              yeah-product--root root)
        (let ((old-control control)
              (old-count (length (yeah-session-records session))))
          (yeah-product-restart)
          (check-product-restart--note
           (eq (current-buffer) buffer)
           "restart moved away from the attached journal buffer")
          (check-product-restart--note
           (and yeah-product--control
                (not (eq yeah-product--control old-control)))
           "restart kept the old controller")
          (check-product-restart--note
           (equal (plist-get (yeah-control-session yeah-product--control) :id)
                  "restart-session")
           "restart changed the attached session id")
          (check-product-restart--note
           (>= (length (yeah-session-records
                        (yeah-control-session yeah-product--control)))
               old-count)
           "restart dropped the durable attached history"))
        (when (timerp yeah-product--refresh-timer)
          (cancel-timer yeah-product--refresh-timer)))
    (when (buffer-live-p buffer)
      (kill-buffer buffer))))

(if check-product-restart--failures
    (kill-emacs 1)
  (message "product-restart: the attached history and session stay")
  (kill-emacs 0))

;;; check-product-restart.el ends here
