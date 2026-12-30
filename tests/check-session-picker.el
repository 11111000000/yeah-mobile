;;; check-session-picker.el --- sessions are a tappable list -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:
;;
;; The toolbar Agent button opens the sessions of every project, newest
;; first, followed by a New session road and a Restart road for the
;; current session.  The list reads durable JSONL headers, not a second
;; in-memory catalog.

;;; Code:

(require 'cl-lib)
(require 'json)
(require 'yeah-touch)
(require 'yeah-product)

(defvar check-session-picker--failures nil)

(defun check-session-picker--note (ok what)
  (unless ok
    (setq check-session-picker--failures
          (cons what check-session-picker--failures))
    (message "FAIL %s" what)))

(let* ((home (make-temp-file "yeah-picker-" t))
       (project (expand-file-name "projects/test-project" home))
       (sessions (expand-file-name "sessions" project))
       (file (expand-file-name "session-1.jsonl" sessions)))
  (unwind-protect
      (progn
        (make-directory sessions t)
        (with-temp-file file
          (insert
           (json-serialize
            (list :type "header" :id 0 :session_id "session-1"
                  :cwd "/tmp/example-project"))
           "\n"))
        (let ((yeah-data-home home))
          (let ((found (yeah-mobile--sessions-across-projects)))
            (check-session-picker--note
             (and (= (length found) 1)
                  (equal (plist-get (car found) :id) "session-1")
                  (equal (plist-get (car found) :project-root)
                         "/tmp/example-project"))
             "the picker did not read the durable session header"))
          (let (captured)
            (let ((journal (generate-new-buffer " *picker-journal*")))
              (unwind-protect
                  (cl-letf (((symbol-function 'yeah-touch--command-menu-open)
                             (lambda (title groups &optional target)
                               (setq captured (list title groups target))))
                            ((symbol-function 'yeah-mobile--journal-buffer)
                             (lambda () journal))
                            ((symbol-function 'yeah-mobile--current-session-id)
                             (lambda () nil)))
                    (with-temp-buffer
                      (setq-local major-mode 'fundamental-mode)
                      (yeah-mobile-agent-command)))
                (kill-buffer journal)))
            (let ((groups (nth 1 captured)))
              (check-session-picker--note
               (and (assoc "Sessions" groups)
                    (assoc "Other" groups)
                    (cl-some (lambda (entry)
                               (equal (car entry) "New session"))
                             (cdr (assoc "Other" groups))))
               "the Agent picker missed the sessions or the New session road")))))
    (delete-directory home t)))

;; Restart dispatches to the placement that owns the buffer, never to
;; the wrong controller.
(let ((buffer (generate-new-buffer " *picker-restart*")))
  (unwind-protect
      (with-current-buffer buffer
        (yeah-service-ui-mode)
        (setq yeah-service-ui--session-id "s1")
        (let ((called nil))
          (cl-letf (((symbol-function 'yeah-service-ui-restart)
                     (lambda () (setq called 'service)))
                    ((symbol-function 'yeah-mobile--journal-buffer)
                     (lambda () buffer)))
            (yeah-mobile-restart-agent))
          (check-session-picker--note
           (eq called 'service)
           "Restart did not reach the service placement")))
    (kill-buffer buffer)))

(with-temp-buffer
  (setq major-mode 'yeah-journal-mode)
  (let ((map (yeah-touch--build-tool-bar-map)))
    (check-session-picker--note
     (lookup-key map [new-session])
     "the toolbar lost the New session button")))

(let ((buffer (generate-new-buffer " *picker-attached-restart*")))
  (unwind-protect
      (with-current-buffer buffer
        (yeah-mode)
        (let ((called nil))
          (cl-letf (((symbol-function 'yeah-mobile--journal-buffer)
                     (lambda () buffer))
                    ((symbol-function 'yeah-product-restart)
                     (lambda () (setq called 'attached))))
            (yeah-mobile-restart-agent))
          (check-session-picker--note
           (eq called 'attached)
           "Restart did not reach the attached placement")))
    (kill-buffer buffer)))

(if check-session-picker--failures
    (kill-emacs 1)
  (message "session-picker: durable sessions, New session and Restart")
  (kill-emacs 0))

;;; check-session-picker.el ends here
