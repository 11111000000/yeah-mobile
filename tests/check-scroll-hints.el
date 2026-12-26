;;; check-scroll-hints.el --- the touch scroll hints hold their road -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The request of 2026-12-26: while the finger scrolls, the edges
;; that are still far away carry an arrow -- up at the top, down at
;; the bottom -- and a tap opens the very edge of the buffer.  The
;; hints live only while the scroll commands run: any other command
;; and the idle take them away.  This check holds the logic of
;; `yeah-scroll': the command set names the real scroll commands,
;; the jump reaches the edges of the buffer, the mode installs and
;; removes its hooks, and a batch session (no display at all) stays
;; silent -- the arrows exist only on the screen.
;;
;;   emacs -Q --batch -L payload/yeah-mobile/yeah \
;;     -l tests/check-scroll-hints.el
;;
;; Exit 0 -- every assertion holds; 1 -- a FAIL names what broke.

;;; Code:

(require 'yeah-scroll)

(defvar yeah-check--failures nil)

(defun yeah-check--fail (reason)
  (setq yeah-check--failures (cons reason yeah-check--failures))
  (message "FAIL %s" reason))

(defun yeah-check--assert (ok reason)
  (unless ok (yeah-check--fail reason)))

;; 1. the command set: the touch scroll of the port arrives as
;; pixel/wheel events, so both roads the phone drives must be named.
(dolist (command '(pixel-scroll-precision mwheel-scroll
                   scroll-up-command scroll-down-command))
  (yeah-check--assert (memq command yeah-scroll-hints--scroll-commands)
                      (format "%S is not a scroll command" command)))

;; 2. a command that is not a scroll must not be mistaken for one.
(yeah-check--assert (null (memq 'self-insert-command
                                yeah-scroll-hints--scroll-commands))
                    "self-insert-command counts as scrolling")

;; 3. the jump: the arrows open the very edges of the buffer.
(with-temp-buffer
  (insert (make-string 100 ?x))
  (goto-char 50)
  (yeah-scroll-hints--goto-edge 'min)
  (yeah-check--assert (bolp) "the arrow up did not reach point-min")
  (goto-char 50)
  (yeah-scroll-hints--goto-edge 'max)
  (yeah-check--assert (eobp) "the arrow down did not reach point-max"))

;; 4. an unknown edge is a domain error, not a false success.
(with-temp-buffer
  (yeah-check--assert
   (condition-case nil
       (progn (yeah-scroll-hints--goto-edge 'sideways) nil)
     (user-error t))
   "an unknown edge did not raise user-error"))

;; 5. the mode: the hooks install and remove; a batch session has no
;; display, so a show must stay a no-op and must not error.
(yeah-scroll-hints-mode 1)
(yeah-check--assert
 (and (memq #'yeah-scroll-hints--post-command
            (default-value 'post-command-hook))
      (memq #'yeah-scroll-hints--frame-deleted
            (default-value 'delete-frame-functions)))
 "the mode did not install its hooks")
(let ((inhibit-message t))
  (yeah-scroll-hints--show)
  (yeah-scroll-hints--post-command))
(yeah-check--assert
 (null (and (frame-live-p yeah-scroll-hints--up)
            (frame-visible-p yeah-scroll-hints--up)))
 "a batch show left the arrow up visible")
(yeah-check--assert
 (null (and (frame-live-p yeah-scroll-hints--down)
            (frame-visible-p yeah-scroll-hints--down)))
 "a batch show left the arrow down visible")
(yeah-scroll-hints-mode -1)
(yeah-check--assert
 (not (memq #'yeah-scroll-hints--post-command
            (default-value 'post-command-hook)))
 "the mode left its post-command hook behind")

;; 6. the idle timer: armed by a show on the screen, cancelled by a
;; hide.  In batch nothing arms it, so the state stays clean.
(yeah-check--assert (null yeah-scroll-hints--timer)
                    "a batch session armed the hide timer")

(if yeah-check--failures
    (progn
      (message "check-scroll-hints: FAIL (%d)"
               (length yeah-check--failures))
      (kill-emacs 1))
  (message "check-scroll-hints: the scroll hints hold their road")
  (kill-emacs 0))

;;; check-scroll-hints.el ends here
