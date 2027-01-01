;;; check-scroll-hints.el --- the touch scroll hints hold their road -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The rhythm of 2026-12-29: while the finger scrolls, the screen
;; carries no arrows; a moment after the scroll rests, the far
;; edges rise at the head and the foot of the scrolling WINDOW --
;; not of the frame, whose bottom stands past the mode line and the
;; tool bar -- and only in the buffers of `yeah-scroll-hints-modes',
;; the journal alone by default.  A tap opens the very edge of the
;; buffer; any other command dismisses the hints.  This check holds
;; that road: the command set names every scroll the phone takes
;; (the fling drives the page scrolls of `pixel-scroll-precision',
;; the walk of 2026-12-29), the reveal waits on a plain timer and
;; not on input idle (a fling animates while the finger is gone),
;; the geometry is a pure function of the window edges so the
;; placement bites without a display, the scroll hides and re-arms
;; while anything else dismisses, and a batch session (no display at
;; all) stays silent -- the arrows exist only on the screen.  The
;; refinement of 2026-12-30 is guarded here too: only the glass arms
;; the reveal -- a scroll the wheel or the keyboard drives hides and
;; leaves them away -- and the word of 2027-01-01: at rest the
;; reveal rises EVERY far edge, the arrow up when the beginning is
;; far, the arrow down when the end is far, while the direction
;; still names the last gesture and a tap re-aims it.  The
;; older roads stay guarded: `yeah-touch' wires the enablement,
;; `set-frame-buffer' is a name no Emacs ever defined (the v0.69
;; journal), and Emacs 31.1 obsoleted the plain `if-let'.
;;
;;   emacs -Q --batch -L payload/yeah-mobile/yeah \
;;     -l tests/check-scroll-hints.el
;;
;; Exit 0 -- every assertion holds; 1 -- a FAIL names what broke.

;;; Code:

(require 'cl-lib)
(require 'yeah-scroll)

(defvar yeah-check--failures nil)

(defun yeah-check--fail (reason)
  (setq yeah-check--failures (cons reason yeah-check--failures))
  ;; princ, not message: a FAIL raised under `inhibit-message'
  ;; would otherwise vanish with its reason
  (princ (format "FAIL %s\n" reason)))

(defun yeah-check--assert (ok reason)
  (unless ok (yeah-check--fail reason)))

(defun yeah-check--source (library)
  "Return the source of LIBRARY as text."
  (with-temp-buffer
    (insert-file-contents
     (expand-file-name
      (concat library ".el")
      (file-name-directory (locate-library library))))
    (buffer-string)))

;; 1. the command set: the finger drives `touch-screen-scroll', the
;; wheel drives `mwheel-scroll', the pixel road drives
;; `pixel-scroll-precision', and a fling drives its page twins --
;; every road the phone takes must be named: the page command that
;; read as a non-scroll took the arrows away at the very end of the
;; gesture, where the person reaches for them (2026-12-29).
(dolist (command '(pixel-scroll-precision
                   pixel-scroll-precision-scroll-up-page
                   pixel-scroll-precision-scroll-down-page
                   mwheel-scroll touch-screen-scroll
                   scroll-up-command scroll-down-command))
  (yeah-check--assert (memq command yeah-scroll-hints--scroll-commands)
                      (format "%S is not a scroll command" command)))

;; 1b. the touch roads: the drag and the fling twins are scrolls,
;; and they are the only commands the reveal may arm from -- the
;; wheel and the keyboard read the wider set and never rise the
;; hints (the owner's word of 2026-12-30).
(dolist (command yeah-scroll-hints--touch-commands)
  (yeah-check--assert (memq command yeah-scroll-hints--scroll-commands)
                      (format "%S is a touch road outside the scroll commands" command)))
(yeah-check--assert (null (memq 'mwheel-scroll yeah-scroll-hints--touch-commands))
                    "the wheel counts as a touch road")
(yeah-check--assert (null (memq 'scroll-up-command yeah-scroll-hints--touch-commands))
                    "the keyboard counts as a touch road")

;; 2. the wiring of the phone: `yeah-touch' requires `yeah-scroll'
;; before the definition of `yeah-touch-activate', the activation
;; carries a scroll-hints step, and no require-time enablement is
;; left behind: the hints restart with the layer instead of being
;; switched on once by a require.
(let* ((source (yeah-check--source "yeah-touch"))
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
(let ((source (yeah-check--source "yeah-scroll")))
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

;; 7. the geometry of the rhythm: the arrows ride the WINDOW, not
;; the frame.  The top arrow sits inset at the head of the text
;; area, the bottom arrow sits inset at its foot -- above the mode
;; line and the tool bar, since the frame's bottom is not the
;; window's bottom (the phone's walk of 2026-12-29 saw the down
;; arrow blinking on the toolbar's face).  The center is the
;; window's center, and nothing crosses the window.
(let ((edges (list 10 20 400 300)))          ;; left top right bottom
  (let ((pos (yeah-scroll-hints--position edges 60 30 10 nil)))
    (yeah-check--assert (and (= (car pos) 175) (= (cdr pos) 30))
                        "the arrow up does not sit inset at the head of the window"))
  (let ((pos (yeah-scroll-hints--position edges 60 30 10 t)))
    (yeah-check--assert (and (= (car pos) 175) (= (cdr pos) 260))
                        "the arrow down does not sit inset at the foot of the window")
    (yeah-check--assert (< (cdr pos) 300)
                        "the arrow down crosses the foot of the window"))
  (let ((pos (yeah-scroll-hints--position (list 0 0 40 300) 60 30 10 nil)))
    (yeah-check--assert (>= (car pos) 0)
                        "a window narrower than the arrow pushes it off-screen left")))

;; 8. the placement reads the window's inside edges: the text area
;; of the window, free of the header line and the mode line.  A
;; source guard until a display exists to measure: the walk of
;; 2026-12-29 placed by the frame's pixel height, and only a real
;; frame knew it was wrong.
(let ((source (yeah-check--source "yeah-scroll")))
  (yeah-check--assert (string-search "(window-inside-pixel-edges" source)
                      "the hint placement does not read the window's inside edges")
  (yeah-check--assert (null (string-search "(- ph ch" source))
                      "the hint placement measures the frame's pixel height again"))

;; 9. the reveal waits on a plain timer, not on input idle: a fling
;; animates while the finger has left the glass, and an idle timer
;; wakes in that silence -- the arrows would rise mid-fling.  The
;; old hide-on-idle custom is gone with the old rhythm.
(let ((source (yeah-check--source "yeah-scroll")))
  (yeah-check--assert (string-search "(run-with-timer yeah-scroll-hints-settle" source)
                      "the reveal does not wait on the settle timer")
  (yeah-check--assert (null (string-search "run-with-idle-timer" source))
                      "the hints still drive an idle timer -- a fling animates without input events")
  (yeah-check--assert (null (string-search "yeah-scroll-hints-idle" source))
                      "the old hide-on-idle custom survived the inversion"))

;; 10. the rhythm of the state: a scroll hides both arrows, re-arms
;; the reveal, and keeps the window it was asked in; any other
;; command dismisses and cancels.  In batch nothing is visible to
;; begin with, so the asserts read the timer and the state.
(yeah-scroll-hints-mode 1)
(yeah-check--assert
(and (memq #'yeah-scroll-hints--post-command
           (default-value 'post-command-hook))
      (memq #'yeah-scroll-hints--pre-command
            (default-value 'pre-command-hook))
      (memq #'yeah-scroll-hints--frame-deleted
            (default-value 'delete-frame-functions)))
 "the mode did not install its hooks")
(let ((inhibit-message t)
      (buffer (window-buffer (selected-window))))
  (with-current-buffer buffer
    ;; the gate reads the major mode, and batch has no journal
    ;; standing yet -- dress the buffer the way the phone wears it
    (setq major-mode 'yeah-journal-mode))
  (cl-letf (((symbol-function 'display-graphic-p) (lambda () t)))
    ;; the road the phone runs is faked here: batch has no graphic
    ;; display, and the drive must read `post-command', the hook a
    ;; control that inverts the rhythm has to bite.  A scroll
    ;; hides and re-arms the reveal; the fling's page twin is a
    ;; scroll too (the walk of 2026-12-29).
    (dolist (command '(touch-screen-scroll
                       pixel-scroll-precision-scroll-down-page))
      (let ((this-command command))
        (yeah-scroll-hints--post-command))
      (yeah-check--assert (timerp yeah-scroll-hints--timer)
                          (format "%S did not arm the reveal" command))
      (yeah-check--assert (eq (window-buffer yeah-scroll-hints--window)
                              buffer)
                          "a scroll did not keep the window it was asked in")
      (yeah-check--assert
       (null (and (frame-live-p yeah-scroll-hints--up)
                  (frame-visible-p yeah-scroll-hints--up)))
       "a scroll left the arrow up visible")
      (yeah-check--assert
       (null (and (frame-live-p yeah-scroll-hints--down)
                  (frame-visible-p yeah-scroll-hints--down)))
       "a scroll left the arrow down visible"))
    ;; the reveal of a buffer whose ends stand near keeps the
    ;; arrows at rest and quiets its waiting timer.  The near-ends
    ;; verdict is named here, not measured: a batch session has no
    ;; display, and its `pos-visible-in-window-p' answers nil for
    ;; every position, which would read every edge as far and send
    ;; the reveal after frames no batch session can have.
    (cl-letf (((symbol-function 'yeah-scroll-hints--far-p) #'ignore))
      (yeah-scroll-hints--reveal))
    (yeah-check--assert (null yeah-scroll-hints--timer)
                        "the reveal left its timer waiting")
    (yeah-check--assert
     (null (and (frame-live-p yeah-scroll-hints--down)
                (frame-visible-p yeah-scroll-hints--down)))
     "the reveal raised the arrow down on a buffer that ends in sight")
    ;; a fresh scroll arms the reveal
    (let ((this-command 'touch-screen-scroll))
      (yeah-scroll-hints--post-command))
    (yeah-check--assert (timerp yeah-scroll-hints--timer)
                        "a fresh scroll armed no reveal")
    ;; a non-scroll command that STAYS in the journal window keeps the
    ;; reveal armed: at rest the arrows hang so a tap can reach them,
    ;; instead of blinking off on the next touch event (2026-12-29)
    (let ((this-command 'self-insert-command))
      (yeah-scroll-hints--post-command))
    (yeah-check--assert (timerp yeah-scroll-hints--timer)
                        "a non-scroll command in the journal window cancelled the reveal -- the arrows vanish at rest")
    ;; leaving the journal window dismisses and cancels
    (let ((this-command 'self-insert-command)
          (yeah-scroll-hints--window nil))
      (yeah-scroll-hints--post-command))
    (yeah-check--assert (null yeah-scroll-hints--timer)
                        "leaving the journal window left the reveal armed")
    ;; a buffer outside the named modes must not arm anything
    (with-current-buffer buffer
      (setq major-mode 'fundamental-mode))
    (let ((this-command 'touch-screen-scroll))
      (yeah-scroll-hints--post-command))
    (yeah-check--assert (null yeah-scroll-hints--timer)
                        "a scroll outside the journal modes armed the reveal"))
  ;; the real batch road: no display, so a scroll arms nothing, a
  ;; reveal shows nothing, and the state stays clean
  (let ((this-command 'touch-screen-scroll))
    (yeah-scroll-hints--post-command))
  (yeah-check--assert (null yeah-scroll-hints--timer)
                      "a batch scroll armed the reveal")
  (yeah-scroll-hints--reveal)
  (yeah-check--assert
   (null (and (frame-live-p yeah-scroll-hints--up)
              (frame-visible-p yeah-scroll-hints--up)))
   "a batch session left the arrow up visible")
  (yeah-check--assert
   (null (and (frame-live-p yeah-scroll-hints--down)
              (frame-visible-p yeah-scroll-hints--down)))
   "a batch session left the arrow down visible")
  (yeah-check--assert (null yeah-scroll-hints--timer)
                      "a batch session armed the reveal timer"))
(yeah-scroll-hints-mode -1)
(yeah-check--assert
 (not (memq #'yeah-scroll-hints--post-command
            (default-value 'post-command-hook)))
 "the mode left its post-command hook behind")

;; 10b. the hot path of a gesture: repeated scroll events slide the
;; SAME timer instead of cancelling and rebuilding one (the
;; measurement of 2026-12-29: cancel+run-with-timer allocated a
;; timer per event, the reused timer allocates nothing).  The check
;; reads the object identity of the armed timer across events.
(let ((inhibit-message t)
      (buffer (window-buffer (selected-window))))
  (with-current-buffer buffer
    (setq major-mode 'yeah-journal-mode))
  (cl-letf (((symbol-function 'display-graphic-p) (lambda () t)))
    (let ((this-command 'touch-screen-scroll))
      (yeah-scroll-hints--post-command))
    (yeah-check--assert (timerp yeah-scroll-hints--timer)
                        "10b: the first scroll event armed no timer")
    (let ((armed yeah-scroll-hints--timer))
      (dotimes (_ 50)
        (let ((this-command 'pixel-scroll-precision-scroll-down-page))
          (yeah-scroll-hints--post-command)))
      (yeah-check--assert (eq armed yeah-scroll-hints--timer)
                          "10b: scroll events rebuilt the timer instead of sliding it -- one allocation per event is back")
      ;; identity alone is not enough: a cancelled timer keeps its
      ;; object and reveals nothing forever.  The sliding event must
      ;; leave the same timer still scheduled.
      (yeah-check--assert (memq armed timer-list)
                          "10b: the armed timer left the timer list -- a slide that cancelled it would never reveal"))
    ;; the reveal clears the slot so the next gesture arms a new one
    ;; (the far edges are named near here: no display exists to
    ;; measure them, and the batch reveal must stay frameless)
    (cl-letf (((symbol-function 'yeah-scroll-hints--far-p) #'ignore))
      (yeah-scroll-hints--reveal))
    (yeah-check--assert (null yeah-scroll-hints--timer)
                        "10b: the reveal left a dead timer in the slot")
    (let ((this-command 'touch-screen-scroll))
      (yeah-scroll-hints--post-command))
    (yeah-check--assert (timerp yeah-scroll-hints--timer)
                        "10b: a fresh gesture after the reveal armed nothing")
    (yeah-scroll-hints--hide))
  (with-current-buffer buffer
    (setq major-mode 'fundamental-mode)))

;; 10c. the reveal waits for the finger to lift: while a touch tool
;; stands on the glass the gesture is not over, and the reveal
;; reschedules instead of rising mid-drag between the finger's own
;; events -- the flicker the owner reported again on 2026-12-29.
(let ((inhibit-message t)
      (buffer (window-buffer (selected-window))))
  (with-current-buffer buffer
    (setq major-mode 'yeah-journal-mode))
  (cl-letf (((symbol-function 'display-graphic-p) (lambda () t)))
    (let ((this-command 'touch-screen-scroll))
      (yeah-scroll-hints--post-command))
    (yeah-check--assert (timerp yeah-scroll-hints--timer)
                        "10c: the scroll armed no reveal")
    (cl-letf (((symbol-function 'yeah-scroll-hints--finger-down-p)
               (lambda () t)))
      (yeah-scroll-hints--reveal)
      (yeah-check--assert (timerp yeah-scroll-hints--timer)
                          "10c: the reveal rose mid-gesture instead of waiting for the finger to lift"))
    ;; once the finger lifts the reveal proceeds and clears the slot
    ;; (the far edges are named near here: no display exists to
    ;; measure them, and the batch reveal must stay frameless)
    (cl-letf (((symbol-function 'yeah-scroll-hints--finger-down-p)
               (lambda () nil))
              ((symbol-function 'yeah-scroll-hints--far-p) #'ignore))
      (yeah-scroll-hints--reveal))
    (yeah-check--assert (null yeah-scroll-hints--timer)
                        "10c: the reveal after the lift left its timer waiting")
    (yeah-scroll-hints--hide))
  (with-current-buffer buffer
    (setq major-mode 'fundamental-mode)))

;; 11. the journal gate: the hints ride the windows of
;; `yeah-scroll-hints-modes', the journal alone by default; a
;; window of any other buffer carries no arrows, and a dead window
;; carries nothing at all.
(yeah-check--assert (equal (default-value 'yeah-scroll-hints-modes)
                           '(yeah-journal-mode))
                    "the scroll hints do not belong to the journal by default")
(let* ((window (selected-window))
       (buffer (window-buffer window))
       (old-mode (buffer-local-value 'major-mode buffer)))
  (with-current-buffer buffer
    (setq major-mode 'yeah-journal-mode)
    (yeah-check--assert (yeah-scroll-hints--journal-p window)
                        "a journal window is refused the hints")
    (let ((yeah-scroll-hints-modes nil))
      (yeah-check--assert (yeah-scroll-hints--journal-p window)
                          "nil modes must carry every buffer"))
    (setq major-mode old-mode)
    (yeah-check--assert (null (yeah-scroll-hints--journal-p window))
                        "a non-journal window carries the hints"))
  (yeah-check--assert (null (yeah-scroll-hints--journal-p nil))
                      "a dead window carries the hints"))

;; 12. Emacs 31.1 obsoleted the plain `if-let': the phone's journal
;; printed the warning at every child start.  The file keeps one
;; `if-let*' and no `if-let'.
(let ((source (yeah-check--source "yeah-scroll")))
  (yeah-check--assert (string-search "(if-let* " source)
                      "yeah-scroll calls no if-let* at all -- the obsoletion claim lost its site")
  (yeah-check--assert (null (string-match "(if-let (" source))
                      "yeah-scroll calls the obsolete plain if-let"))

;; 13. only the glass arms the reveal: a scroll the wheel or the
;; keyboard drives hides what stands and cancels what waits, so the
;; arrows never rise over a view the keyboard moved -- the owner's
;; word of 2026-12-30.  The keyboard scroll must land between the
;; touch events and the reveal and leave nothing behind.
(let ((inhibit-message t)
      (buffer (window-buffer (selected-window))))
  (with-current-buffer buffer
    (setq major-mode 'yeah-journal-mode))
  (cl-letf (((symbol-function 'display-graphic-p) (lambda () t)))
    (let ((this-command 'scroll-up-command))
      (yeah-scroll-hints--post-command))
    (yeah-check--assert (null yeah-scroll-hints--timer)
                        "13: a keyboard scroll armed the reveal")
    (let ((this-command 'mwheel-scroll))
      (yeah-scroll-hints--post-command))
    (yeah-check--assert (null yeah-scroll-hints--timer)
                        "13: a wheel scroll armed the reveal")
    (let ((this-command 'pixel-scroll-precision-scroll-up))
      (yeah-scroll-hints--post-command))
    (yeah-check--assert (null yeah-scroll-hints--timer)
                        "13: a wheel pixel scroll armed the reveal")
    (let ((this-command 'touch-screen-scroll))
      (yeah-scroll-hints--post-command))
    (yeah-check--assert (timerp yeah-scroll-hints--timer)
                        "13: a touch scroll armed no reveal")
    (let ((this-command 'scroll-down-command))
      (yeah-scroll-hints--post-command))
    (yeah-check--assert (null yeah-scroll-hints--timer)
                        "13: a keyboard scroll left a touch reveal waiting -- the arrows would rise over a keyboard view")
    (yeah-check--assert (null yeah-scroll-hints--shown)
                        "13: a keyboard scroll left the arrows shown")
    (yeah-scroll-hints--hide))
  (with-current-buffer buffer
    (setq major-mode 'fundamental-mode)))

;; 14. the direction and the far edges: the direction still names
;; the last gesture -- toward the end reads down, toward the
;; beginning reads up, a gesture that moved nowhere reads nil --
;; but it gates nothing since the word of 2027-01-01: at rest the
;; reveal rises EVERY far edge, the arrow up when the beginning is
;; far and the arrow down when the end is far, so after a scroll
;; toward the beginning the arrow down stands ready to return.  A
;; tap on an arrow still re-aims the direction for the next gesture.
;; Which edge is far is NAMED here, not measured: a batch session
;; has no display, and its `pos-visible-in-window-p' answers nil
;; for every position, which would read every edge as far.
(let ((inhibit-message t)
      (buffer (window-buffer (selected-window)))
      (ensured nil)
      (beginning-far t)
      (end-far t))
  (unwind-protect
      (progn
        (with-current-buffer buffer
          (setq major-mode 'yeah-journal-mode)
          (erase-buffer)
          (insert (make-string 20000 ?x)))
        (cl-letf (((symbol-function 'display-graphic-p) (lambda () t))
                  ((symbol-function 'yeah-scroll-hints--ensure)
                   (lambda (which) (push which ensured) 'fake-frame))
                  ((symbol-function 'yeah-scroll-hints--finger-down-p)
                   (lambda () nil))
                  ((symbol-function 'yeah-scroll-hints--far-p)
                   (lambda (position window)
                     (if (= position (point-min)) beginning-far end-far)))
                  ((symbol-function 'select-frame-set-input-focus) #'ignore))
          ;; the walk toward the end: the direction reads down, and
          ;; both far edges rise -- the arrow up beside the arrow down
          (let ((this-command 'touch-screen-scroll))
            (yeah-scroll-hints--pre-command)
            (set-window-start (selected-window) 10000)
            (yeah-scroll-hints--post-command))
          (yeah-check--assert (eq yeah-scroll-hints--direction 'down)
                              "14: a walk toward the end did not read as down")
          (yeah-scroll-hints--reveal)
          (yeah-check--assert (and (memq 'up ensured) (memq 'down ensured))
                              (format "14: the down gesture rose %S -- every far edge must rise" ensured))
          ;; the walk toward the beginning: the beginning is in sight
          ;; now, so the arrow up stays away while the arrow down
          ;; stands ready to return (the owner's word of 2027-01-01)
          (setq ensured nil beginning-far nil)
          (yeah-scroll-hints--hide)
          (let ((this-command 'touch-screen-scroll))
            (yeah-scroll-hints--pre-command)
            (set-window-start (selected-window) 1)
            (yeah-scroll-hints--post-command))
          (yeah-check--assert (eq yeah-scroll-hints--direction 'up)
                              "14: a walk toward the beginning did not read as up")
          (yeah-scroll-hints--reveal)
          (yeah-check--assert (and (memq 'down ensured) (null (memq 'up ensured)))
                              (format "14: the beginning in sight rose %S" ensured))
          ;; a gesture that moved the view nowhere still names no
          ;; direction, yet the far edges rise just the same
          (setq ensured nil beginning-far t)
          (yeah-scroll-hints--hide)
          (let ((this-command 'touch-screen-scroll))
            (yeah-scroll-hints--pre-command)
            (yeah-scroll-hints--post-command))
          (yeah-check--assert (null yeah-scroll-hints--direction)
                              "14: a still gesture read a direction")
          (yeah-scroll-hints--reveal)
          (yeah-check--assert (and (memq 'up ensured) (memq 'down ensured))
                              (format "14: a still gesture rose %S" ensured))
          ;; the tap: the up arrow jumps to the beginning and re-aims
          ;; the direction, so the arrow down stands ready at rest
          (yeah-scroll-hints--hide)
          (yeah-scroll-hints--click-up)
          (yeah-check--assert (eq yeah-scroll-hints--direction 'down)
                              "14: the tap on the arrow up did not re-aim the direction")
          (yeah-check--assert (timerp yeah-scroll-hints--timer)
                              "14: the tap armed no reveal for the arrow back")
          (yeah-scroll-hints--hide))
        (with-current-buffer buffer
          (erase-buffer)
          (setq major-mode 'fundamental-mode)))
    (with-current-buffer buffer
      (erase-buffer))))

;; 15. the edge is not a fault: a fling at either end makes the
;; pixel scroll signal boundary after boundary.  The guard must swallow
;; those two signals only -- because Emacs turns every bell on this
;; port into vibrator traffic; any other error still announces itself.
(let ((boundary
       (condition-case err
           (yeah-scroll--without-gc
            (lambda () (signal 'end-of-buffer '(the edge))))
         (error err)))
      (other
       (condition-case err
           (yeah-scroll--without-gc
            (lambda () (signal 'arith-error '(real failure))))
         (error err))))
  (yeah-check--assert (null boundary)
                      "15: a boundary fling was not quiet -- the bell buzzed again")
  (yeah-check--assert (eq (car other) 'arith-error)
                      "15: the boundary guard swallowed a real error"))

(if yeah-check--failures
    (progn
      (message "check-scroll-hints: FAIL (%d)"
               (length yeah-check--failures))
      (kill-emacs 1))
  (message "check-scroll-hints: the scroll hints rest, then rise over the window")
  (kill-emacs 0))

;;; check-scroll-hints.el ends here
