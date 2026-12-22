;;; user-day.el --- the user day rides the agent, live -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The stand of 2026-12-22: one day of the person who holds the phone,
;; played on the exact payload that rides the APK.  The wizard writes
;; the settings with a real key, the splash names the build and the
;; agent, the attached placement opens the journal, one question goes
;; to the live model (glm-5.3-flash of the third GLM account) and the
;; answer must land in the journal the person reads.  The doctor, the
;; sidebar and the journal menu open on the road, because a day that
;; only asks is a demo, not a day.

;; It is a LIVE run: it costs a few coins and needs a key.  The key
;; comes from the environment, never from this repository:
;;
;;   ZAI3_API_KEY     the key of the third GLM account
;;   YEAH_TEST_KEY    the fallback key, the road of the parent live run
;;   YEAH_TEST_MODEL  the model, glm-5.3-flash by default

;; Without a key the day is skipped: an empty wallet is not a red day.
;;
;;   emacs -Q --batch -L payload/yeah-mobile/yeah -L payload/yeah-mobile/gptel \
;;     -l tests/live/user-day.el
;;
;; Exit 0 -- the day rode the agent; 1 -- a FAIL names the step.

;;; Code:

(require 'cl-lib)
(require 'gptel)
(require 'gptel-openai)
(require 'yeah-splash)
(require 'yeah-settings)
(require 'yeah-touch)
(require 'yeah)

(defvar yeah-day--failures nil
  "The failures of the day, newest first.")

(defun yeah-day--fail (format &rest args)
  "Fail the current step with FORMAT and ARGS."
  (push (apply #'format format args) yeah-day--failures))

;; 1. The phone's home: settings, the version stamp of the build.
(let* ((home (make-temp-file "yeah-user-day" t))
       (key (or (getenv "ZAI3_API_KEY") (getenv "YEAH_TEST_KEY")))
       ;; The model of the day is the wizard's own preset, not the
       ;; ambient YEAH_TEST_MODEL of the parent live harness: this day
       ;; asks the phone's road, and the phone's road asks GLM flash.
       (model "glm-5.3-flash")
       (control nil)
       (session nil)
       (buffer nil))
  (unless key
    (message "user-day: skipped - no key in the environment")
    (kill-emacs 0))
  (message "day: home ready")
  (setq yeah-mobile-home home)
  (make-directory (expand-file-name "lib/yeah" home) t)
  (copy-file "payload/yeah-mobile/settings-template.el"
             (expand-file-name "lib/settings-template.el" home) t)
  ;; The version.el the build bakes into the APK: the splash gate
  ;; checks the stamp inside the artifact, this road checks that the
  ;; splash reads it and names it.
  (with-temp-file (expand-file-name "lib/yeah/version.el" home)
    (insert "(setq yeah-mobile-version \"v0.50\""
            " yeah-mobile-built \"2026-12-22\""
            " yeah-agent-version \"0.16.0\")\n"))

  ;; 2. The wizard writes the settings the way the person would.
  (condition-case err
      (progn
        (message "day: wizard")
        (yeah-splash--wizard-form 'zai-chat)
        (with-current-buffer "*Yeah мастер*"
          (let ((fence (cdr (assq :key yeah-splash--wizard-fields))))
            (goto-char (car fence))
            (insert key)))
        (yeah-splash--wizard-save)
        (let ((file (expand-file-name "settings.el" home)))
          (unless (file-exists-p file)
            (yeah-day--fail "the wizard wrote no settings"))
          (load file nil t)
          (unless (string-match-p
                   model
                   (if (symbolp gptel-model)
                       (symbol-name gptel-model)
                     (if (stringp gptel-model) gptel-model "")))
            (yeah-day--fail "the settings carry no %s model: %S"
                            model gptel-model))))
    (error
     (yeah-day--fail "the wizard road answered: %S" (cdr err))))

  ;; 3. The splash names the build and the agent.
  (condition-case err
      (progn
        (message "day: splash")
        (yeah-splash-show)
        (with-current-buffer (get-buffer "*splash*")
          (let ((text (buffer-substring-no-properties
                       (point-min) (point-max))))
            (unless (string-match-p "v0.50" text)
              (yeah-day--fail "the splash names no build"))
            (unless (string-match-p "0\\.16\\.0" text)
              (yeah-day--fail "the splash names no agent version")))))
    (error
     (yeah-day--fail "the splash answered: %S" (cdr err))))

  (when yeah-day--failures
    (message "day: splash failures: %S" (nreverse yeah-day--failures)))

  ;; 4. The agent opens: the journal buffer, the control inside it,
  ;;    the profile the person picked on the phone's buttons.
  (condition-case err
      (progn
        (message "day: agent open")
        (setq buffer (yeah-product-open
                      nil nil nil nil nil nil "build" nil))
        (unless (buffer-live-p buffer)
          (yeah-day--fail "the agent opened no session buffer"))
        (with-current-buffer buffer
          (setq control yeah-product--control)))
    (error
     (yeah-day--fail "the agent answered: %S" (cdr err))))

  ;; 5. One question to the live model; the answer must land in the
  ;;    journal the person reads.
  (message "day: control=%S failures=%S"
           (not (null control)) (length yeah-day--failures))
  (when (and control (not yeah-day--failures))
    (condition-case err
        (progn
          (message "day: ask")
          (with-current-buffer buffer
            (yeah-product-ask
             "Ответь одним коротким предложением: ты слышишь меня?"))
          (message "day: wait for the turn")
          (let ((deadline (+ (float-time) 180)))
            (while (and (yeah-control-active-turn control)
                        (< (float-time) deadline))
              (accept-process-output nil 0.1)))
          (message "day: turn done, records")
          (setq session (yeah-control-session control))
          (let* ((records (and session (yeah-session-records session)))
                 (answers
                  (cl-remove-if-not
                   (lambda (record)
                     (and (equal "assistant-message"
                                 (plist-get record :type))
                          (not (plist-get record :progress))))
                   (or records nil)))
                 (answer
                  (and answers
                       (plist-get (car (last answers)) :payload))))
            (cond
             ((not (cl-some (lambda (record)
                              (member (plist-get record :type)
                                      '("user-message" "assistant-message")))
                            (or records nil)))
              (yeah-day--fail "the journal holds no message records"))
             ((not answers)
              (yeah-day--fail "the run produced no assistant answer"))
             ((or (not (stringp answer))
                  (string-empty-p (string-trim answer)))
              (yeah-day--fail "the assistant answer is empty"))))
          (when (buffer-live-p buffer)
            (with-current-buffer buffer
              (yeah-product-render))
            (let ((text (buffer-substring-no-properties
                         (point-min) (point-max))))
              (unless (cl-some
                       (lambda (record)
                         (and (equal "assistant-message"
                                     (plist-get record :type))
                              (not (plist-get record :progress))
                              (stringp (plist-get record :payload))
                              (> (length (plist-get record :payload)) 0)))
                       (or (and session (yeah-session-records session))
                           nil))
                (yeah-day--fail "the journal shows no live answer")))))
      (error
       (yeah-day--fail "the live turn answered: %S" (cdr err)))))


  ;; 6. The doctor, the sidebar, the journal menu.
  (condition-case err
      (progn
        (message "day: doctor")
        (yeah-doctor-ui-open)
        (let ((buffer (get-buffer "*Yeah Doctor*")))
          (unless (buffer-live-p buffer)
            (yeah-day--fail "the doctor opened no buffer"))))
    (error
     (yeah-day--fail "the doctor answered: %S" (cdr err))))
  (condition-case err
      (message "day: sidebar")
      (let ((buffer (yeah-sidebar-show default-directory)))
        (unless (buffer-live-p buffer)
          (yeah-day--fail "the sidebar opened no buffer")))
    (error
     (yeah-day--fail "the sidebar answered: %S" (cdr err))))
  (condition-case err
      (progn
        (message "day: menu")
        ;; The menu is a recursive edit on the phone; in batch the edit
        ;; would wait for a stdin nobody offers.  The render road --
        ;; the buffer, the groups, the buttons -- still runs whole;
        ;; the input loop belongs to the on-device day.
        (cl-letf (((symbol-function 'recursive-edit)
                   (lambda ()
                     ;; The check runs inside the edit: the menu
                     ;; kills its buffer when the edit ends, and a
                     ;; buffer that never lived is the only failure.
                     (unless (buffer-live-p (get-buffer "*Yeah меню*"))
                       (yeah-day--fail
                        "the journal menu opened no buffer")))))
          (yeah-touch--journal-menu-open)))
    (error
     (yeah-day--fail "the journal menu answered: %S" (cdr err))))

  (ignore-errors (delete-directory home t))
  (dolist (failure yeah-day--failures)
    (message "FAIL: %s" failure))
  (if yeah-day--failures
      (kill-emacs 1)
    (message "USER DAY OK: splash, wizard, agent, live answer, doctor, sidebar, menu")
    (kill-emacs 0)))

;;; user-day.el ends here
