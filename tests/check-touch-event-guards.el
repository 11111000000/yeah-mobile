;;; check-touch-event-guards.el --- the guards of the touch road hold -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The v0.69 phone log of 2026-12-28 named two touch defects.  The
;; first: `Args out of range: N' nine times -- the guarded drag of
;; `yeah-touch--drag-stayed-on-map' read the position of a release
;; the re-rendered journal had left behind, `get-char-property'
;; signalled inside the press handler, and the button died with it
;; (the kernel wave i275, fixed the same way in `yeah-faces').  The
;; second: `pixel-scroll-precision-scroll-up-page: Wrong type
;; argument: wholenump' twice -- a fling longer than the window
;; handed the port's page scroll a DELTA above the height the
;; docstring of that function names as its own limit, and the
;; port's `posn-at-x-y' answered a position with a negative y.
;; This check holds both guards: the stale position reads as a
;; gone drag at every border, and the page clamp leaves a small
;; delta alone, truncates a long one to the window, keeps its sign
;; and refuses to answer zero or negative.
;;
;;   emacs -Q --batch -L payload/yeah-mobile/yeah \
;;     -l tests/check-touch-event-guards.el
;;
;; Exit 0 -- every assertion holds; 1 -- a FAIL names what broke.

;;; Code:

(require 'cl-lib)
(require 'pixel-scroll)
(require 'yeah-touch)

(defvar yeah-touch-check--failures nil)

(defun yeah-touch-check--fail (reason)
  (setq yeah-touch-check--failures
        (cons reason yeah-touch-check--failures))
  (message "FAIL %s" reason))

(defun yeah-touch-check--assert (ok reason)
  (unless ok (yeah-touch-check--fail reason)))

;; 1. the shape of the log, reproduced here and not remembered:
;; get-char-property past the visible range signals
;; args-out-of-range with exactly one number.
(with-temp-buffer
  (insert "0123456789")
  (yeah-touch-check--assert
   (eq 'bit (condition-case e
               (progn (get-char-property 12 'keymap) 'no-error)
             (args-out-of-range
              (if (equal (cdr e) '(12)) 'bit 'wrong-data))))
   "get-char-property past point-max stopped signalling the shape of the log"))

;; 2. the source of the drag guard must route the position through
;; the helper: a silent edit back to the raw point is the defect
;; returning (and locate-library proves the file under test is the
;; one on the load path).
(let ((body (with-temp-buffer
              (insert-file-contents (locate-library "yeah-touch.el"))
              (goto-char (point-min))
              (let ((from (and (search-forward
                                "(defun yeah-touch--drag-stayed-on-map"
                                nil t)
                               (point)))
                    (to (and (search-forward
                              "(defun yeah-touch--press-keymap" nil t)
                             (match-beginning 0))))
                (and from to
                     (buffer-substring-no-properties from to))))))
  (yeah-touch-check--assert body
                            "the drag guard of yeah-touch.el was not found")
  (when body
    (yeah-touch-check--assert
     (string-match-p "yeah-touch--posn-point-here" body)
     "the drag guard no longer routes the position through the helper")
    (yeah-touch-check--assert
     (not (string-match-p "(posn-point end)" body))
     "the drag guard still reads a raw posn point")))

;; 3. the helper at its borders (the posn shape is the real one of
;; subr.el: slot 0 the window, slot 1 the buffer position).
(with-temp-buffer
  (insert "0123456789")
  (let ((window (selected-window)))
    (yeah-touch-check--assert
     (eq 5 (yeah-touch--posn-point-here (list window 5)))
     "a valid point was refused")
    (yeah-touch-check--assert
     (eq 2 (yeah-touch--posn-point-here (list window 9 nil nil nil 2)))
     "the recorded position of a posn was ignored")
    (yeah-touch-check--assert (null (yeah-touch--posn-point-here nil))
                              "no posn answered a point")
    (yeah-touch-check--assert (null (yeah-touch--posn-point-here
                                     (list window nil)))
                              "a posn without a point answered a point")
    (yeah-touch-check--assert (null (yeah-touch--posn-point-here
                                     (list window 'two)))
                              "a non-integer point answered a point")
    (yeah-touch-check--assert (null (yeah-touch--posn-point-here
                                     (list window 12)))
                              "a point past point-max answered a point")
    (save-restriction
      (narrow-to-region 3 7)
      (yeah-touch-check--assert
       (eq 4 (yeah-touch--posn-point-here (list window 4)))
       "a point inside the narrowing was refused")
      (yeah-touch-check--assert
       (null (yeah-touch--posn-point-here (list window 2)))
       "a point before point-min answered a point")
      (yeah-touch-check--assert
       (null (yeah-touch--posn-point-here (list window 8)))
       "a point after the narrowed point-max answered a point"))))

;; 4. the guard of the drag: a stale release reads as gone, with no
;; signal; a release on the stage keeps its yes and its no.
(let* ((map (make-sparse-keymap))
       (window (selected-window)))
  (with-temp-buffer
    (insert "stay ")
    (put-text-property (point-min) (point-max) 'keymap map)
    (insert "gone")
    (yeah-touch-check--assert
     (yeah-touch--drag-stayed-on-map
      (list 'drag-mouse-1 nil (list window 3)) map)
     "a release on the stage stopped firing")
    (yeah-touch-check--assert
     (null (yeah-touch--drag-stayed-on-map
            (list 'drag-mouse-1 nil (list window 3))
            (make-sparse-keymap)))
     "a release on another stage started firing")
    (yeah-touch-check--assert
     (null (yeah-touch--drag-stayed-on-map
            (list 'drag-mouse-1 nil (list window 99)) map))
     "a stale release signalled or fired instead of reading as gone")))

;; 5. the page clamp, pure arithmetic: a small delta passes through
;; untouched, a long one truncates to the height, the sign is kept,
;; a fling never answers zero, and an unmeasurable height changes
;; nothing (the unit under test is the clamp, as with the zoom).
(yeah-touch-check--assert (eq 10 (yeah-touch--clamp-page-delta 10 23))
                          "a small positive delta was changed")
(yeah-touch-check--assert (eq -10 (yeah-touch--clamp-page-delta -10 23))
                          "a small negative delta was changed")
(yeah-touch-check--assert (eq 0 (yeah-touch--clamp-page-delta 0 23))
                          "a zero delta was changed")
(yeah-touch-check--assert (eq 23 (yeah-touch--clamp-page-delta 342 23))
                          "a fling longer than the window was not truncated")
(yeah-touch-check--assert (eq -23 (yeah-touch--clamp-page-delta -342 23))
                          "a long fling lost its sign")
(yeah-touch-check--assert (eq -1 (yeah-touch--clamp-page-delta -1 23))
                          "a delta inside the window changed its size")
(yeah-touch-check--assert
 (eq 342 (yeah-touch--clamp-page-delta 342 nil))
 "an unmeasurable height changed the delta")
(yeah-touch-check--assert
 (eq 342 (yeah-touch--clamp-page-delta 342 0))
 "a zero height changed the delta")
(yeah-touch-check--assert
 (eq 'two (yeah-touch--clamp-page-delta 'two 23))
 "a non-integer delta was invented instead of passed through")

;; 6. the control bites where the log bled: the port function itself,
;; advice removed, still answers the wholenump error for a delta the
;; batch window cannot carry; with the advice installed the same call
;; never signals the type error.  The batch window answers a height
;; (measured: 23), so the very delta of the log, 342, is out of reach.
(with-temp-buffer
  (insert (make-string 400 ?x))
  (advice-remove 'pixel-scroll-precision-scroll-up-page
                 #'yeah-touch--guard-page-scroll)
  (yeah-touch-check--assert
   (equal '(wrong-type-argument wholenump)
          (let ((last-nonmenu-event t))
            (condition-case e
                (progn (pixel-scroll-precision-scroll-up-page 342)
                       '(no-error nil nil))
              (wrong-type-argument
               (list 'wrong-type-argument (cadr e)))
              (error (list 'other (car e))))))
   "the unguarded page scroll stopped answering the defect of the log")
  (yeah-touch--install-page-scroll-guard)
  (yeah-touch-check--assert
   (not (eq 'wrong-type-argument
            (car (let ((last-nonmenu-event t))
                   (condition-case e
                       (progn (pixel-scroll-precision-scroll-up-page 342)
                              '(no-error))
                     (error e))))))
   "the guarded page scroll still signals the defect of the log"))

;; 7. the guard is installed with the road that needs it: the
;; activation step that enables precision scrolling installs it (the
;; source names both in one step), and installing it twice is the
;; same single advice.
(yeah-touch-check--assert
 (equal (get 'pixel-scroll-precision-scroll-up-page 'advice)
        (progn (yeah-touch--install-page-scroll-guard)
               (get 'pixel-scroll-precision-scroll-up-page 'advice)))
 "installing the page guard twice changed the advice")
(let ((sources (with-temp-buffer
                 (insert-file-contents (locate-library "yeah-touch.el"))
                 (buffer-string))))
  (yeah-touch-check--assert
   (string-match-p
    "(setq touch-screen-precision-scroll t)[^)]*\\s-*[^\n]*\n[^\n]*yeah-touch--install-page-scroll-guard"
    sources)
   "the page guard is not installed with the road that enables precision scrolling"))

(if yeah-touch-check--failures
    (progn
      (message "check-touch-event-guards: FAIL (%d)"
               (length yeah-touch-check--failures))
      (kill-emacs 1))
  (message "check-touch-event-guards: the touch guards hold their road")
  (kill-emacs 0))

;;; check-touch-event-guards.el ends here
