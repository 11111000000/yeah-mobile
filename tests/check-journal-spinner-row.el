;;; check-journal-spinner-row.el --- the pulse rides the last row too -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The request of 2026-12-31: the live indicator of a run spun in the
;; mode line alone.  The pulse now also rides the row the journal
;; writes to: an overlay at the end of the transcript carries the
;; frame and the elapsed time, follows the growth of the journal, and
;; is gone when the run stops.
;;
;;   emacs -Q --batch -L payload/yeah-mobile/yeah \
;;     -l tests/check-journal-spinner-row.el
;;
;; Exit 0 -- the row spins while the run works and leaves when it
;; stops; 1 -- a FAIL names what broke.

;;; Code:

(require 'cl-lib)
(require 'yeah-journal)
(require 'yeah-ui)

(defvar check-spin--failures nil)

(defun check-spin--note (ok what)
  (unless ok
    (setq check-spin--failures (cons what check-spin--failures))
    (message "FAIL %s" what)))

(defun check-spin--view (running)
  "Return a view of one call; RUNNING leaves the call unmatched.
A call no end answers is a run still working; a turn that ends is a
run that stopped."
  (yeah-ui-view
   (append
    (list (list :type "user-message" :id 1 :payload "go")
          (list :type "tool-request" :id 2 :tool "bash"
                :args "(\"ls\")" :tool_call_id "call-1"))
    (unless running
      (list (list :type "tool-end" :id 3 :tool "bash" :ok t
                  :payload "file1" :tool_call_id "call-1")
            (list :type "turn-end" :id 4 :state "completed"))))))

(defun check-spin--open ()
  "Open a journal of a finished call and return the buffer."
  (let* ((buffer (get-buffer-create "*Yeah check spinner row*"))
         (journal (yeah-journal--make :buffer buffer :driver nil)))
    (with-current-buffer buffer
      (yeah-journal-mode)
      (let ((inhibit-read-only t))
        (erase-buffer))
      (setq yeah-journal--current journal)
      (yeah-journal-full-render journal (check-spin--view nil)))
    buffer))

(let ((buffer nil)
      (journal nil))
  ;; The sync refuses to spin a batch run: the check spins one on
  ;; purpose, the way a phone run is alive.
  (cl-letf (((symbol-value 'noninteractive) nil))
    (setq buffer (check-spin--open)
          journal (with-current-buffer buffer yeah-journal--current))
    (with-current-buffer buffer
      ;; The run starts: the row exists, sits at the end of the
      ;; transcript, and carries the frame and the elapsed time.
      (yeah-journal-update journal (check-spin--view t))
      (yeah-journal--flush-pending journal)
      (let ((row yeah-journal--spinner-row))
        (check-spin--note (overlayp row)
                          "the live run carries no overlay row")
        (when (overlayp row)
          (let ((string (overlay-get row 'after-string)))
            (check-spin--note
             (and (stringp string) (not (string-empty-p string)))
             "the overlay row carries no text")
            (check-spin--note
             (and string (string-match-p "[⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏/\\\\|]" string))
             (format "the overlay row carries no live frame: %S" string)))
          (check-spin--note
           (= (overlay-start row) (1- (point-max)))
           "the overlay row does not stand at the end of the transcript")
          (check-spin--note
           (= (overlay-end row) (point-max))
           "the overlay row does not close the transcript")
          ;; A tick moves the frame: the row turns.
          (let ((before (overlay-get row 'after-string)))
            (yeah-journal--spinner-tick journal)
            (let ((after (overlay-get row 'after-string)))
              (check-spin--note
               (and (stringp after) (not (equal before after)))
               (format "the tick did not turn the row: %S -> %S" before after)))
            ;; An append moves the row to the new end.
            (let ((inhibit-read-only t))
              (goto-char (point-max))
              (insert "appended by the run\n"))
            (yeah-journal--spinner-row-sync)
            (check-spin--note
             (= (overlay-start row) (1- (point-max)))
             "the row did not follow the growth of the journal"))
          ;; The run stops: the row is gone.
          (yeah-journal-update journal (check-spin--view nil))
          (yeah-journal--flush-pending journal)
          (check-spin--note
           (not (overlayp yeah-journal--spinner-row))
           "the stopped run left its row behind"))))
    (when (buffer-live-p buffer)
      (kill-buffer buffer))))

(if check-spin--failures
    (progn
      (dolist (failure (nreverse check-spin--failures))
        (message "spinner row FAIL: %s" failure))
      (kill-emacs 1))
  (message "spinner row: the pulse rides the last row while the run works")
  (kill-emacs 0))

;;; check-journal-spinner-row.el ends here
