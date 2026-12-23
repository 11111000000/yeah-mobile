;;; check-edge-history.el --- the screen edges own the history -*- lexical-binding: t; -*-
;;
;; The verifier of the claim `the-screen-edges-own-the-history': a
;; horizontal drag that begins at the left screen edge walks the
;; window history back once, one from the right edge walks it
;; forward, and a drag from the body of the screen keeps the standard
;; scroll -- the centre never turns the page.  A swipe that begins on
;; a header button runs no button until its release: the press fires
;; before the port can see a drag.

(require 'cl-lib)
(require 'yeah-touch)

(defvar yeah-edge-check--failures nil
  "The failures this check found.")

(defvar yeah-edge-check--start-x nil
  "The start X the stubbed tool reports for this probe.")

(defun yeah-edge-check--note (ok what)
  "Record a failure named WHAT unless OK holds."
  (unless ok
    (push what yeah-edge-check--failures)))

(let* ((tool (list 'touch (selected-window) nil nil nil nil nil nil nil nil))
       (winner-calls nil)
       (origin-calls nil)
       (origin-scroll (lambda (&optional _arg _margin)
                        (push 'scroll origin-calls))))
  (cl-letf (((symbol-function 'yeah-touch--tool-start-frame-x)
             (lambda () yeah-edge-check--start-x))
            ((symbol-function 'frame-pixel-width) (lambda () 1440))
            ((symbol-function 'winner-undo)
             (lambda () (push 'undo winner-calls)))
            ((symbol-function 'winner-redo)
             (lambda () (push 'redo winner-calls)))
            (yeah-edge-check--start-x 700)
            (yeah-touch--winner-gesture nil))
    (setq touch-screen-current-tool tool)
    ;; The centre: the standard scroll, and never the history.
    (yeah-touch--edge-history-or-scroll origin-scroll 1)
    (yeah-edge-check--note (equal origin-calls '(scroll))
                           "a centre drag lost the standard scroll")
    (yeah-edge-check--note (null winner-calls)
                           "a centre drag turned the page")
    ;; The left edge: the history back, once per gesture.
    (setq yeah-edge-check--start-x 40
          winner-calls nil
          origin-calls nil)
    (yeah-touch--edge-history-or-scroll origin-scroll 1)
    (yeah-touch--edge-history-or-scroll origin-scroll 1)
    (yeah-edge-check--note (equal winner-calls '(undo))
                           "the left edge walked the history forward or twice")
    (yeah-edge-check--note (null origin-calls)
                           "the left edge scrolled instead of the history")
    ;; The right edge: the history forward.
    (setq yeah-edge-check--start-x 1400
          winner-calls nil
          yeah-touch--winner-gesture nil)
    (yeah-touch--edge-history-or-scroll origin-scroll 1)
    (yeah-edge-check--note (equal winner-calls '(redo))
                           "the right edge did not walk the history forward")
    nil))
(dolist (failure yeah-edge-check--failures)
  (message "edge-history: %s" failure))
(if yeah-edge-check--failures
    (kill-emacs 1)
  (kill-emacs 0))

;;; check-edge-history.el ends here
