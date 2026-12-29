;;; probe-buttons.el --- diagnose Back and the cross on the device -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The complaint of 2026-12-30: the Back button and the cross of the
;; header line do nothing.  Three causes are possible and the code
;; alone cannot tell them apart: the tap never reaches the command
;; (event routing), the command runs but errors or undoes nothing
;; (winner history empty, navigation aborted), or the button is not
;; bound where the finger lands.  This probe runs in the LIVE session,
;; names the state, and calls the commands directly so a command that
;; errors is separated from a tap that never arrives.
;;
;; Run it on the screen whose buttons fail:
;;   (load "/data/data/org.yeah.mobile/files/src/yeah-mobile/scripts/probe-buttons.el")
;; Then tap Back / the cross once and run (yeah-probe-buttons-keys) to
;; read the events the port actually delivered.

;;; Code:

(require 'yeah-touch)
(require 'winner)

(defun yeah-probe-buttons ()
  "Return and print the button diagnostic of the current screen."
  (let* ((header header-line-format)
         (report
          (list :buffer (buffer-name)
                :major-mode major-mode
                :winner-mode (bound-and-true-p winner-mode)
                :winner-ring-length
                (and (boundp 'winner-ring) (ring-length winner-ring))
                :header-is-eval (and (consp header) (eq (car header) :eval))
                :close-screen
                (condition-case err
                    (progn (yeah-touch--close-screen) :ran)
                  (error (format "ERROR: %s" (error-message-string err))))
                :winner-back
                (condition-case err
                    (progn (yeah-touch--winner-back) :ran)
                  (error (format "ERROR: %s" (error-message-string err)))))))
    (message "yeah-probe-buttons: %S" report)
    report))

(defun yeah-probe-buttons-keys ()
  "Print the last keys the port delivered (tap a button, then run this)."
  (let ((keys (recent-keys)))
    (message "yeah-probe-buttons keys: %S" keys)
    keys))

(yeah-probe-buttons)

;;; probe-buttons.el ends here
