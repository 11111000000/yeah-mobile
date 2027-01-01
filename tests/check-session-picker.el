;;; check-session-picker.el --- sessions are a tappable list -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:
;;
;; The toolbar Agent button opens the sessions of every project, newest
;; first, followed by a New session road and a Restart road for the
;; current session.  The list reads the cheap light index of the
;; durable JSONL journals, not a second in-memory catalog, and every
;; row names the directory its journal file actually lives in.  The
;; open of a pick is proved into that directory -- the recomputed hash
;; of a candidate root -- and refuses instead of growing an empty twin
;; when no root can be proved or the journal is gone.  The check of
;; the current session is by id and by the file on screen, so twins
;; of one id mark only the row the screen reads.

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
                  ;; The root is where the journal file lives, the
                  ;; parent of its sessions/ directory -- never the
                  ;; cwd the header names.
                  (equal (plist-get (car found) :project-root) project)
                  (equal (plist-get (car found) :file) file)
                  ;; The header cwd survives only as the display hint.
                  (equal (plist-get (car found) :project-name)
                         "example-project"))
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

;; The pick opens the session where its journal actually lives: the
;; project root handed to the opener is proved by recomputing the
;; hash of a candidate root, and a journal whose project cannot be
;; proved refuses instead of growing an empty twin.
(let* ((home (make-temp-file "yeah-open-" t))
       (cwd (file-name-as-directory (make-temp-file "yeah-open-cwd-" t)))
       (canonical (file-name-as-directory (file-truename cwd)))
       (hash (secure-hash 'sha256 (encode-coding-string canonical 'utf-8)))
       (dir (expand-file-name (format "projects/%s" hash) home))
       (file (expand-file-name "carried-session.jsonl"
                               (expand-file-name "sessions" dir)))
       (captured nil))
  (unwind-protect
      (progn
        (make-directory (file-name-directory file) t)
        (with-temp-file file
          (insert (json-serialize
                   (list :type "header" :id 0 :session_id "carried-session"
                         :cwd canonical))
                  "\n"))
        (let ((yeah-data-home home))
          (cl-letf (((symbol-function 'yeah-product-open)
                     (lambda (&rest args)
                       (setq captured args)
                       (get-buffer-create " *open-capture*")))
                    ((symbol-function 'yeah-product-project-root)
                     (lambda () "/nonexistent/project")))
            ;; The cwd the header carries hashes to the directory the
            ;; journal lives in: the open goes exactly there.
            (yeah-mobile--open-session
             (list :id "carried-session" :cwd canonical
                   :project-root dir :profile "build"))
            (check-session-picker--note
             (and captured
                  (equal (nth 0 captured) (directory-file-name canonical))
                  (equal (nth 7 captured) "carried-session"))
             "the pick did not open the session in its own project")
            ;; A journal whose header names a project the hash cannot
            ;; prove refuses: the opener is never handed a root that
            ;; would grow a twin.
            (setq captured nil)
            (let ((refused nil))
              (condition-case err
                  (yeah-mobile--open-session
                   (list :id "carried-session" :cwd "/tmp/example-project"
                         :project-root (expand-file-name
                                        "projects/test-project" home)
                         :profile "build"))
                (error (setq refused err)))
              (check-session-picker--note
               (and refused (null captured))
               (format "a pick whose project cannot be proved opened instead of refusing: %S"
                       refused)))
            ;; A journal that is gone refuses too: the tap never
            ;; recreates what the trash took.
            (setq captured nil)
            (let ((refused nil))
              (condition-case err
                  (yeah-mobile--open-session
                   (list :id "carried-session" :cwd canonical
                         :project-root (expand-file-name "projects/nowhere"
                                                         home)))
                (error (setq refused err)))
              (check-session-picker--note
               (and refused (null captured))
               (format "a pick of a deleted journal opened instead of refusing: %S"
                       refused))))))
    (delete-directory home t)
    (delete-directory cwd t)))

;; The check of the picker marks the twin the screen reads, not
;; every row that shares its id.
(let ((twin-a (list :id "twin" :title "A" :file "/tmp/a/sessions/twin.jsonl"))
      (twin-b (list :id "twin" :title "B" :file "/tmp/b/sessions/twin.jsonl")))
  (check-session-picker--note
   (and (string-prefix-p "✓ " (yeah-mobile--session-label
                               twin-a "twin" (plist-get twin-a :file)))
        (not (string-prefix-p "✓ " (yeah-mobile--session-label
                                    twin-b "twin" (plist-get twin-a :file))))
        ;; No file to name the screen by: the id alone still checks.
        (string-prefix-p "✓ " (yeah-mobile--session-label twin-b "twin"))
        (not (string-prefix-p "✓ " (yeah-mobile--session-label twin-a "other"))))
   "the picker did not mark the session the screen reads"))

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
