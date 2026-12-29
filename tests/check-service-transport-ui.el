;;; check-service-transport-ui.el -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; Wave F, stage 3 (transport UI <-> child): the service placement
;; already drives the child over the socket through yeah-service-ui, but
;; the phone's own touch layer still read the attached placement's
;; `yeah-product--control' to decide whether a run is live.  A service-ui
;; journal has no such control -- the turn lives in the child -- so the
;; toolbar and the header strip never showed Stop during a child run and
;; the person could not cancel it; and the composer's auto-open read the
;; same variable, so a service session did not get its composer.
;;
;; This check drives the real service-ui driver and the real
;; `yeah-service-ui--handle-request' in a service-ui buffer and asserts:
;;  1. ask / steer / cancel reach the child: session/prompt,
;;     session/steer and session/cancel leave over the client;
;;  2. a child's session/request_permission reaches the UI prompter and
;;     the person's answer (optionId "allow-once") goes back through
;;     respond; the buffer records request and decision;
;;  3. a busy / running service-ui buffer is live to the touch layer
;;     (Stop in the toolbar and the strip), an idle one is not;
;;  4. yeah-touch--ensure-composer opens a composer for a service-ui
;;     journal (the attached `yeah-product--control' gate no longer
;;     blocks it).
;;
;; Exit codes: 0 -- the service transport UI <-> child holds; 1 -- it is
;; broken.

;;; Code:

(require 'cl-lib)
(require 'yeah-touch)
(require 'yeah-compose)
(require 'yeah-service-ui)

(defvar check-service-transport--failures nil
  "Failures this check found.")

(defun check-service-transport--note (ok what)
  "Record WHAT unless OK holds."
  (unless ok (push what check-service-transport--failures)))

(defun check-service-transport--await (predicate &optional timeout)
  "Pump the event loop until PREDICATE holds, at most TIMEOUT seconds."
  (let ((deadline (+ (float-time) (or timeout 2))))
    (while (and (not (funcall predicate)) (< (float-time) deadline))
      (accept-process-output nil 0.05))
    (funcall predicate)))

(defun check-service-transport--composer-p ()
  "Return non-nil when some live buffer is a Yeah composer."
  (cl-some (lambda (buffer)
             (and (buffer-live-p buffer)
                  (with-current-buffer buffer
                    (derived-mode-p 'yeah-compose-mode))))
           (buffer-list)))

(let* ((journal (yeah-service-ui--journal-for "transport-check"))
       (buffer (yeah-journal-buffer journal)))
  (unwind-protect
      (progn
        (with-current-buffer buffer
          (yeah-service-ui-mode)
          (setq yeah-journal--current journal
                yeah-service-ui--client 'fake-client
                yeah-service-ui--session-id "session-1")
          (setf (yeah-journal-driver journal) (yeah-service-ui--driver journal)))
        ;; 1. ask / steer / cancel leave the UI for the child.
        (let (calls)
          (cl-letf (((symbol-function 'yeah-client-request)
                     (lambda (_client method params on-answer)
                       (push (cons method params) calls)
                       (when (functionp on-answer)
                         (funcall on-answer (list :stopReason "end_turn") nil))))
                    ((symbol-function 'yeah-client-notify)
                     (lambda (_client method params)
                       (push (cons method params) calls))))
            (yeah-journal-submit journal "hello")
            (yeah-journal-submit-steering journal "go left")
            (yeah-journal-cancel journal))
          (check-service-transport--note
           (cl-find "session/prompt" calls :key #'car :test #'equal)
           "the composer send did not leave as session/prompt for the child")
          (check-service-transport--note
           (cl-find "session/steer" calls :key #'car :test #'equal)
           "steering did not leave as session/steer for the child")
          (check-service-transport--note
           (cl-find "session/cancel" calls :key #'car :test #'equal)
           "cancel did not leave as session/cancel for the child"))
        ;; 2. the child's permission question reaches the UI and the
        ;;    person's answer goes back through respond.
        (let ((answer nil)
              (asked nil))
          (let ((yeah-service-ui-permission-prompter
                 (lambda (title raw-input continue)
                   (push (list title raw-input) asked)
                   (funcall continue "allow-once"))))
            (cl-letf (;; The handler schedules the asking outside the
                      ;; process filter with run-at-time 0; in batch no
                      ;; event loop fires the timer, so the check runs
                      ;; the scheduled thunk now.
                      ((symbol-function 'run-at-time)
                       (lambda (_seconds _repeat function &rest args)
                         (apply function args)
                         nil)))
            (yeah-service-ui--handle-request
             buffer "session/request_permission"
             (list :toolCall (list :title "bash on a temp path"
                                   :rawInput "rm -rf /tmp/x"
                                   :toolCallId "call-1"))
             (lambda (result) (setq answer result)))))
          (check-service-transport--await (lambda () answer))
          (check-service-transport--note
           (and asked (equal (car asked) '("bash on a temp path" "rm -rf /tmp/x")))
           (format "the permission request did not reach the UI prompter: %S" asked))
          (check-service-transport--note
           (equal answer '(:outcome (:optionId "allow-once")))
           (format "the answer did not return to the child: %S" answer))
          (with-current-buffer buffer
            (check-service-transport--note
             (cl-some (lambda (record)
                        (equal (plist-get record :type) "permission-request"))
                      yeah-service-ui--records)
             "the permission request left no record in the service journal")
            (check-service-transport--note
             (cl-some (lambda (record)
                        (and (equal (plist-get record :type) "permission-decision")
                             (equal (plist-get record :effect) "allow")))
                      yeah-service-ui--records)
             "the permission decision left no allow record in the service journal")))
        ;; 3. a busy / running service-ui buffer is live, idle is not.
        (with-current-buffer buffer
          (setq yeah-service-ui--busy t)
          (yeah-journal-update journal (yeah-service-ui--view))
          (yeah-journal--flush-pending journal)
          (check-service-transport--note (yeah-touch--context-live-p)
                                         "a busy service-ui journal reads as idle")
          (let ((map (yeah-touch--build-tool-bar-map)))
            (check-service-transport--note (lookup-key map [stop])
                                           "the toolbar carries no Stop during a service turn"))
          (check-service-transport--note
           (cl-some (lambda (pair) (equal (car pair) (yeah-tr "Stop")))
                    (yeah-touch--agent-strip))
           "the header strip carries no Stop during a service turn")
          (setq yeah-service-ui--busy nil)
          (yeah-journal-update
           journal
           (plist-put (yeah-service-ui--view) :status
                      (list :state "running" :active-tool-count 0 :error nil)))
          (yeah-journal--flush-pending journal)
          (check-service-transport--note (yeah-touch--context-live-p)
                                         "a running service view reads as idle")
          (yeah-journal-update
           journal
           (plist-put (yeah-service-ui--view) :status
                      (list :state "idle" :active-tool-count 0 :error nil)))
          (yeah-journal--flush-pending journal)
          (check-service-transport--note (not (yeah-touch--context-live-p))
                                         "an idle service view reads as live"))
        ;; 4. the composer auto-opens for a service-ui journal.
        (when (check-service-transport--composer-p)
          (dolist (b (buffer-list))
            (when (with-current-buffer b (derived-mode-p 'yeah-compose-mode))
              (ignore-errors (kill-buffer b)))))
        (let ((yeah-touch-composer-always t)
              (yeah-touch--composer-restoring nil))
          (with-current-buffer buffer
            (check-service-transport--note
             (yeah-touch--ensure-composer buffer)
             "the composer auto-open refused a service-ui journal"))
          (check-service-transport--note
           (check-service-transport--composer-p)
           "a service-ui journal opened no composer")))
    (dolist (b (buffer-list))
      (when (with-current-buffer b (derived-mode-p 'yeah-compose-mode))
        (ignore-errors (kill-buffer b))))
    (when (buffer-live-p buffer) (kill-buffer buffer))))

(dolist (failure check-service-transport--failures)
  (message "service-transport: %s" failure))
(kill-emacs (if check-service-transport--failures 1 0))

;;; check-service-transport-ui.el ends here
