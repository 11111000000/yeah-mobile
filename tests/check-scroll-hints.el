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
;; silent -- the arrows exist only on the screen.  The fixes of
;; 2026-12-29: the finger drives `touch-screen-scroll', so the set
;; must name it; the enablement rides `yeah-touch-activate' so it
;; restarts with the layer; and the hint buffer must be set through
;; a function that exists -- the v0.69 journal showed a void
;; `set-frame-buffer' dressed up as a refusal of the port, taking
;; the hints off on a name.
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

;; 1. the command set: the finger drives `touch-screen-scroll',
;; the wheel drives `mwheel-scroll', the pixel road drives
;; `pixel-scroll-precision' -- every road the phone takes must be
;; named.
(dolist (command '(pixel-scroll-precision mwheel-scroll
                   touch-screen-scroll
                   scroll-up-command scroll-down-command))
  (yeah-check--assert (memq command yeah-scroll-hints--scroll-commands)
                      (format "%S is not a scroll command" command)))

;; 2. the wiring of the phone: `yeah-touch' requires `yeah-scroll'
;; before the definition of `yeah-touch-activate', the activation
;; carries a scroll-hints step, and no require-time enablement is
;; left behind: the hints restart with the layer instead of being
;; switched on once by a require.
(let* ((source (with-temp-buffer
                 (insert-file-contents
                  (expand-file-name
                   "yeah-touch.el"
                   (file-name-directory (locate-library "yeah-touch"))))
                 (buffer-string)))
       (require-at (or (string-search "(require 'yeah-scroll)" source) -1))
       (activate-at (or (string-search "(defun yeah-touch-activate" source) -1))
       (step-at (or (string-search "\"scroll-hints\"" source) -1))
       (require-time-on
        (string-search
         "(when (and (featurep 'android) (display-graphic-p))\n  (yeah-scroll-hints-mode 1))"
         source)))
  (yeah-check--assert (>= require-at 0)
                      "yeah-touch does not require yeah-scroll")
  (yeah-check--assert (and (>= require-at 0) (< require-at activate-at))
                      "yeah-scroll loads after the activation is defined -- its mode would be a free function")
  (yeah-check--assert (> step-at 0)
                      "the scroll hints are not a step of yeah-touch-activate")
  (yeah-check--assert (null require-time-on)
                      "yeah-touch turns the hints on at require time too -- the enablement must ride the activation alone"))

;; 3. the frame buffer of the hints: `set-frame-buffer' is a name no
;; Emacs ever defined -- the v0.69 phone answered its void-function
;; error with the child-frame message and took the hints off.  The
;; buffer rides the frame's root window through `set-window-buffer'.
;; The call guard is a self-check: it holds only while no Emacs
;; defines the old name; should one ever do, the first assert says
;; so and the guard needs a rethink.
(let ((source (with-temp-buffer
                (insert-file-contents
                 (expand-file-name
                  "yeah-scroll.el"
                  (file-name-directory (locate-library "yeah-scroll"))))
                (buffer-string))))
  (yeah-check--assert (not (fboundp 'set-frame-buffer))
                      "set-frame-buffer exists today -- the call guard below names a real function and needs a rethink")
  (yeah-check--assert (null (string-search "(set-frame-buffer" source))
                      "yeah-scroll calls set-frame-buffer -- a void function the phone reads as a refusal")
  (yeah-check--assert (string-search "(set-window-buffer (frame-root-window" source)
                      "yeah-scroll does not set the hint buffer on the frame's root window"))

;; 4. a command that is not a scroll must not be mistaken for one.
(yeah-check--assert (null (memq 'self-insert-command
                                yeah-scroll-hints--scroll-commands))
                    "self-insert-command counts as scrolling")

;; 5. the jump: the arrows open the very edges of the buffer.
(with-temp-buffer
  (insert (make-string 100 ?x))
  (goto-char 50)
  (yeah-scroll-hints--goto-edge 'min)
  (yeah-check--assert (bolp) "the arrow up did not reach point-min")
  (goto-char 50)
  (yeah-scroll-hints--goto-edge 'max)
  (yeah-check--assert (eobp) "the arrow down did not reach point-max"))

;; 6. an unknown edge is a domain error, not a false success.
(with-temp-buffer
  (yeah-check--assert
   (condition-case nil
       (progn (yeah-scroll-hints--goto-edge 'sideways) nil)
     (user-error t))
   "an unknown edge did not raise user-error"))

;; 7. the mode: the hooks install and remove; a batch session has no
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

;; 8. the idle timer: armed by a show on the screen, cancelled by a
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
