;;; check-button-faces.el --- the touch button is a pill -*- lexical-binding: t; -*-
;;
;; The verifier of the claim `the-touch-button-is-a-pill': every touch
;; button carries the filled stage face, and the face holds no box --
;; the port drew the one-pixel box displaced from its text, and the
;; person read the stray rectangles as unclear marks beside the
;; buttons (the walk of 2026-12-23).

(require 'yeah-touch)
(require 'yeah-sidebar)

(defvar yeah-pill-check--failures nil
  "The failures this check found.")

(defun yeah-pill-check--note (ok what)
  "Record a failure named WHAT unless OK holds."
  (unless ok
    (push what yeah-pill-check--failures)))

(defun yeah-pill-check--face-pill-p (face)
  "Return non-nil when FACE is the pill: filled, no box."
  (and (eq face 'yeah-touch-button)
       (stringp (face-attribute 'yeah-touch-button :background))
       (eq (face-attribute 'yeah-touch-button :box) 'unspecified)))

;; The strip, the close button and the sidebar header carry the pill.
(dolist (button (list (yeah-touch--header-button "Тест" #'ignore)
                      (yeah-touch--button "Тест" #'ignore "Тест")
                      (yeah-sidebar--header-button "Тест" #'ignore)))
  (yeah-pill-check--note
   (yeah-pill-check--face-pill-p (get-text-property 0 'face button))
   "a touch button does not carry the filled pill face"))

;; The face itself: a background, a foreground, and no box anywhere.
(yeah-pill-check--note
 (stringp (face-attribute 'yeah-touch-button :foreground))
 "the pill face names no foreground")
(yeah-pill-check--note
 (eq (face-attribute 'yeah-touch-button :box) 'unspecified)
 "the pill face carries a box: the port draws it displaced")

;; The button answers on the release, never on the press: the press
;; is a no-op the touch road can count (an unbound press makes a
;; sliding tap a scroll), and a swipe that began on the button must
;; not run the button (the walk of 2026-12-23).
(let* ((button (yeah-touch--header-button "Тест" #'ignore))
       (map (get-text-property 0 'keymap button)))
  (yeah-pill-check--note
   (and (keymapp map)
        (lookup-key map [header-line mouse-1])
        (lookup-key map [header-line mouse-3])
        (let ((press (lookup-key map [header-line down-mouse-1])))
          (and (commandp press)
               (not (get press 'ignored-mouse-command)))))
   "a touch button misses a pointer or has no counted no-op press"))

(dolist (failure yeah-pill-check--failures)
  (message "button-faces: %s" failure))
(if yeah-pill-check--failures
    (kill-emacs 1)
  (kill-emacs 0))

;;; check-button-faces.el ends here
