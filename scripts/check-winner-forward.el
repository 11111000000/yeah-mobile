;;; check-winner-forward.el --- forward follows back in the window history -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The verifier of the claim `the-winner-forward-follows-an-undo':
;; the forward road walks the window history after a back step on
;; both roads -- the toolbar buttons and the edge swipe.  The phone
;; calls `winner-undo'/`winner-redo' through wrappers, so the command
;; loop never puts `winner-undo' into `last-command'; the wrappers
;; carry the sequence state into `last-command' themselves, and a
;; `winner-redo' after a back restores the windows instead of saying
;; "Previous command was not a `winner-undo'" (the owner's walk of
;; 2026-12-29).  A second forward with nothing ahead stays put, and
;; an intervening command closes the open sequence.
;;
;; Exit codes: 0 -- forward follows back; 1 -- a FAIL names what broke.

;;; Code:

(require 'cl-lib)
(require 'winner)
(require 'yeah-touch)

(defvar yeah-wf-check--failures nil)

(defun yeah-wf-check--note (ok what)
  (unless ok
    (push what yeah-wf-check--failures)
    (princ (format "FAIL %s\n" what))))

(defun yeah-wf-check--command (command)
  "Run COMMAND the way the command loop does, for the real winner.
`winner' reads `this-command' and `last-command', saves from
`post-command-hook' and notices changes on
`window-configuration-change-hook' (which redisplay runs in the
real command loop)."
  (setq this-command command)
  (condition-case err
      (call-interactively command)
    (error
     (yeah-wf-check--note nil (format "%S signalled: %S" command err))))
  (run-hooks 'window-configuration-change-hook)
  (run-hooks 'post-command-hook)
  (setq last-command this-command))

;; 1. the toolbar road with the real winner: three windows, walk back
;; twice, then forward restores the configuration before the undo.
(yeah-touch--install-edge-history)
(winner-mode 1)
(delete-other-windows)
(yeah-wf-check--command #'split-window-right)
(yeah-wf-check--command #'split-window-below)
(yeah-wf-check--note (= (length (window-list)) 3)
                     "the setup did not make three windows")
(yeah-wf-check--command #'yeah-touch--winner-back)
(yeah-wf-check--note (= (length (window-list)) 2)
                     (format "the first back did not step 3 -> 2 (got %d)"
                             (length (window-list))))
(yeah-wf-check--note (eq yeah-touch--winner-last 'undo)
                     "a back step left the winner state not undo")
(yeah-wf-check--command #'yeah-touch--winner-back)
(yeah-wf-check--note (= (length (window-list)) 1)
                     (format "the second back did not step 2 -> 1 (got %d)"
                             (length (window-list))))
(yeah-wf-check--command #'yeah-touch--winner-forward)
(yeah-wf-check--note (= (length (window-list)) 3)
                     (format "forward did not restore the 3-window configuration (got %d)"
                             (length (window-list))))
(yeah-wf-check--note (eq yeah-touch--winner-last 'redo)
                     "a forward step left the winner state not redo")
;; A second forward with nothing ahead stays put and never signals.
(yeah-wf-check--command #'yeah-touch--winner-forward)
(yeah-wf-check--note (= (length (window-list)) 3)
                     "a second forward changed the window configuration")

;; 2. the edge road: the left edge opens the undo state and steps once
;; per gesture; the right edge with a new tool passes the winner-undo
;; sequence state into `last-command' for `winner-redo'.
(let ((calls nil)
      (undo-last nil)
      (redo-last nil)
      (tool (list 'touch (selected-window) nil nil nil nil nil nil nil nil)))
  (cl-letf (((symbol-function 'yeah-touch--tool-start-frame-x)
             (lambda ()
               (if (eq touch-screen-current-tool tool) 40 1400)))
            ((symbol-function 'frame-pixel-width) (lambda () 1440))
            ((symbol-function 'winner-undo)
             (lambda ()
               (setq undo-last last-command)
               (push 'undo calls)))
            ((symbol-function 'winner-redo)
             (lambda ()
               (setq redo-last last-command)
               (push 'redo calls))))
    (let ((touch-screen-current-tool tool)
          (yeah-touch--winner-gesture nil)
          (yeah-touch--winner-last nil))
      (yeah-touch--edge-history-or-scroll #'ignore 1)
      (yeah-wf-check--note (equal calls '(undo))
                           "the left edge did not call winner-undo")
      (yeah-wf-check--note (not (eq undo-last 'winner-undo))
                           "a fresh back called winner-undo as a sequence continuation")
      (yeah-wf-check--note (eq yeah-touch--winner-last 'undo)
                           "the left edge did not open the undo state")
      (yeah-touch--edge-history-or-scroll #'ignore 1)
      (yeah-wf-check--note (equal calls '(undo))
                           "one edge gesture stepped the history twice")
      (setq touch-screen-current-tool
            (list 'touch (selected-window) nil nil nil nil nil nil nil nil))
      (yeah-touch--edge-history-or-scroll #'ignore 1)
      (yeah-wf-check--note (equal calls '(redo undo))
                           "the right edge did not call winner-redo")
      (yeah-wf-check--note (eq redo-last 'winner-undo)
                           (format "winner-redo saw last-command %S, not winner-undo"
                                   redo-last))
      (yeah-wf-check--note (eq yeah-touch--winner-last 'redo)
                           "the right edge did not close the undo state"))))

;; 3. the state is the open sequence: the winner wrappers and the
;; events of the gesture that stepped the history keep it; another
;; command closes it, because a redo after it would restore the wrong
;; configuration.
(let ((yeah-touch--winner-gesture 'tool)
      (touch-screen-current-tool 'tool))
  (let ((yeah-touch--winner-last 'undo)
        (this-command 'touch-screen-scroll))
    (yeah-touch--winner-post-command)
    (yeah-wf-check--note (eq yeah-touch--winner-last 'undo)
                         "a scroll event of the winner gesture closed the state"))
  (let ((yeah-touch--winner-last 'undo)
        (this-command 'self-insert-command))
    (yeah-touch--winner-post-command)
    (yeah-wf-check--note (null yeah-touch--winner-last)
                         "an intervening command left the winner state open"))
  (let ((yeah-touch--winner-last 'undo)
        (this-command 'yeah-touch--winner-back))
    (yeah-touch--winner-post-command)
    (yeah-wf-check--note (eq yeah-touch--winner-last 'undo)
                         "a winner wrapper closed its own state"))
  (let ((yeah-touch--winner-last 'undo)
        (touch-screen-current-tool 'another-tool)
        (this-command 'touch-screen-scroll))
    (yeah-touch--winner-post-command)
    (yeah-wf-check--note (null yeah-touch--winner-last)
                         "a scroll that was not the winner gesture left the state open")))

;; 4. a forward with no back before it never calls winner-redo and
;; says "nowhere forward" in words instead of the winner's own
;; "Previous command was not a `winner-undo'".
(let ((called nil)
      (messages nil)
      (yeah-touch--winner-last nil))
  (cl-letf (((symbol-function 'winner-redo)
             (lambda () (setq called t)))
            ((symbol-function 'message)
             (lambda (format-string &rest args)
               (push (apply #'format format-string args) messages)))
            ((symbol-function 'yeah-tr)
             (lambda (format-string &rest args)
               (apply #'format format-string args))))
    (yeah-touch--winner-forward))
  (yeah-wf-check--note (null called)
                       "a forward with no back before it called winner-redo")
  (yeah-wf-check--note
   (and messages (string-match-p "nowhere forward" (car messages)))
   (format "a forward with nothing ahead said %S" (car messages))))

(if yeah-wf-check--failures
    (progn
      (message "check-winner-forward: FAIL (%d)"
               (length yeah-wf-check--failures))
      (kill-emacs 1))
  (message "check-winner-forward: forward follows back on both roads")
  (kill-emacs 0))

;;; check-winner-forward.el ends here
