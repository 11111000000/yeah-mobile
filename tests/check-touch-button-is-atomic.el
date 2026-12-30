;;; check-touch-button-is-atomic.el --- a touch button wraps whole or not at all -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The walk of 2026-12-30: on the phone the splash row «Настройки» +
;; «Провайдер и модели» broke the long button mid-label («моде» on
;; one line, «ли» on the next), because the buffer wrapped at any
;; character and the label's own spaces were break opportunities.
;; The road is `yeah-touch--insert-button': every plain space of the
;; label becomes a no-break space and the buffer wraps at words
;; (`word-wrap'), so the space between two buttons stays the only
;; break opportunity of a row and a button that does not fit moves
;; to the next line whole.  A label longer than the whole line still
;; breaks at the edge -- the worst case is the old behavior, never
;; worse.  The special display of the no-break space stays off
;; (`nobreak-char-display' nil), or the pill would paint
;; inverse-video holes over its own spaces.

;; The wrap semantics itself was walked in a real display
;; (`vertical-motion' in a 30-column terminal frame, 2026-12-30):
;; with plain spaces and `word-wrap' the break lands inside the
;; label, with no-break spaces the whole button moves.  The batch
;; display of this check carries no real metrics -- its wrap
;; degenerates to the line edge -- so the check holds the
;; structural laws the wrap rides on: no plain space inside a
;; button, no lost property on a no-break space, the gap between
;; two buttons still breakable, `word-wrap' on and the no-break
;; visualization off.

;; The control bites in this file, the way the pinch check runs its
;; own: with the no-break walk taken off the subject, the same
;; insertion keeps plain spaces inside the button and the detector
;; must see them -- a check that cannot fail is a comment.

;;   emacs -Q --batch -L payload/yeah-mobile/yeah \
;;     -l tests/check-touch-button-is-atomic.el
;;
;; Exit 0 -- every law holds; 1 -- a FAIL names what broke.

;;; Code:

(require 'cl-lib)
(require 'yeah-touch)

(defvar yeah-check--failures nil
  "The failures this check found.")

(defun yeah-check--insert (label &rest properties)
  "Insert LABEL with PROPERTIES as a touch button in a fresh buffer.
Return the buffer; the caller kills it."
  (let ((buffer (generate-new-buffer " *yeah-atomic*")))
    (with-current-buffer buffer
      (apply #'yeah-touch--insert-button label properties))
    buffer))

(defun yeah-check--plain-spaces-inside (buffer start end)
  "Count the plain spaces BUFFER holds between START and END."
  (with-current-buffer buffer
    (let ((count 0))
      (save-excursion
        (goto-char start)
        (while (< (point) end)
          (when (eq (char-after (point)) ?\s)
            (setq count (1+ count)))
          (forward-char 1)))
      count)))

;;; The green road: a decorated, multi-word label inserts atomic.

(let* ((label (concat (propertize "  Провайдер и модели  "
                                  'help-echo "Провайдер и модели")))
       (buffer (yeah-check--insert label 'face 'bold))
       (button (with-current-buffer buffer
                 (button-at (point-min)))))
  (unless button
    (push "the inserted button is not a button" yeah-check--failures))
  (when button
    (let* ((start (button-start button))
           (end (button-end button))
           (text (with-current-buffer buffer
                   (buffer-substring start end))))
      ;; The label carries no plain space: every space became
      ;; a no-break space.
      (let ((plain (yeah-check--plain-spaces-inside buffer start end)))
        (unless (= plain 0)
          (push (format "the button label holds %d plain space(s) inside" plain)
                yeah-check--failures)))
      ;; Every space of the original label is still there, as
      ;; a no-break space -- the air of the label is preserved.
      (let ((spaces (cl-count ?\s label))
            (nbsp (with-current-buffer buffer
                    (cl-count ?\u00A0 text))))
        (unless (= spaces nbsp)
          (push (format "the label had %d space(s) but the button holds %d no-break space(s)"
                        spaces nbsp)
                yeah-check--failures)))
      ;; The pill paints as one stage: the overlay face covers the
      ;; whole label, spaces included.
      (let ((face (overlay-get button 'face)))
        (unless (eq face 'bold)
          (push (format "the button overlay carries face %S, not bold" face)
                yeah-check--failures)))
      ;; The properties of the original string ride with their
      ;; spaces: the help-echo of the decorated label is not dropped
      ;; at the no-break spaces.
      (let ((echo (with-current-buffer buffer
                    (save-excursion
                      (goto-char start)
                      (if (search-forward "\u00A0" end t)
                          (get-text-property (1- (point)) 'help-echo)
                        "no no-break space found to read")))))
        (unless (string= echo "Провайдер и модели")
          (push (format "the no-break spaces dropped the help-echo (%S)" echo)
                yeah-check--failures)))))
  ;; The buffer wraps at words, so the gap between buttons is the
  ;; break road; and the no-break space does not paint inverse video.
  (with-current-buffer buffer
    (unless (and (local-variable-p 'word-wrap) (eq word-wrap t))
      (push (format "the buffer does not wrap at words (word-wrap %S, local %S)"
                    (default-value 'word-wrap) (local-variable-p 'word-wrap))
            yeah-check--failures))
    (unless (and (local-variable-p 'nobreak-char-display)
                 (eq nobreak-char-display nil))
      (push (format "the no-break display is not off (nobreak-char-display %S, local %S)"
                    (default-value 'nobreak-char-display)
                    (local-variable-p 'nobreak-char-display))
            yeah-check--failures)))
  (kill-buffer buffer))

;;; Two buttons in a row: the plain space between them stays the
;;; one break opportunity -- inside the buttons there is none.

(let ((buffer (generate-new-buffer " *yeah-atomic-row*")))
  (with-current-buffer buffer
    (yeah-touch--insert-button "  Настройки  " 'face 'bold)
    (insert " ")
    (yeah-touch--insert-button "  Провайдер и модели  " 'face 'bold)
    (let* ((first (button-at (point-min)))
           (second (button-at (- (point-max) 1))))
      (unless (and first second (not (eq first second)))
        (push "the row did not produce two buttons" yeah-check--failures))
      (when (and first second)
        (let ((row-plain (yeah-check--plain-spaces-inside
                          buffer (point-min) (point-max)))
              (inside (+
                       (yeah-check--plain-spaces-inside
                        buffer (button-start first) (button-end first))
                       (yeah-check--plain-spaces-inside
                        buffer (button-start second) (button-end second)))))
          (unless (= row-plain 1)
            (push (format "the row holds %d plain space(s), the one gap must be 1"
                          row-plain)
                  yeah-check--failures))
          (unless (= inside 0)
            (push (format "the buttons of the row hold %d plain space(s) inside"
                          inside)
                  yeah-check--failures)))))
    (kill-buffer buffer)))

;;; The control bites: with the no-break walk off the subject, the
;;; same insertion keeps plain spaces inside the button and the
;;; detector above would fail -- the green road is not a comment.

(let ((buffer (generate-new-buffer " *yeah-atomic-control*")))
  (with-current-buffer buffer
    (cl-letf (((symbol-function 'yeah-touch--nobreak-label) #'identity))
      (yeah-touch--insert-button "  Провайдер и модели  " 'face 'bold))
    (let* ((button (button-at (point-min)))
           (plain (if button
                      (yeah-check--plain-spaces-inside
                       buffer (button-start button) (button-end button))
                    -1)))
      (unless (> plain 0)
        (push (format "the control did not bite: the broken subject answered %S plain space(s) inside"
                      plain)
              yeah-check--failures))))
  (kill-buffer buffer))

(dolist (failure yeah-check--failures)
  (message "FAIL: %s" failure))
(if yeah-check--failures
    (kill-emacs 1)
  (kill-emacs 0)))

;;; check-touch-button-is-atomic.el ends here
