;;; check-mobile-icons.el --- states ride the registry icon beside the word -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The request of 2026-12-28: every state the phone lists wears the
;; icon the registry offers for it, riding the word, never in place
;; of it -- the readable fallback that survived the fontless port (the
;; walk of 2026-12-23) must survive the dressed one.  The icon comes
;; through `yeah-faces-icon' alone: no UI file names a glyph.  This
;; check holds the three laws on both session surfaces, the sidebar
;; line and the *Yeah Sessions* entry: the plain batch reads as clean
;; text; a display that carries the Symbols font reads as the icon,
;; a space, then the same word whole; and the two UI files name no
;; `nf-' glyph of their own -- the registry is the one point of
;; adjustment.

;;   emacs -Q --batch -L payload/yeah-mobile/yeah \
;;     -L payload/yeah-mobile/nerd-icons -l tests/check-mobile-icons.el

;; Exit 0 -- every law holds; 1 -- a FAIL names what broke.

;;; Code:

(require 'cl-lib)
(require 'nerd-icons)
(require 'yeah-journal)
(require 'yeah-look)
(require 'yeah-presentation)
(require 'yeah-sidebar)
(require 'yeah-session-list)
(require 'yeah-touch)

(defvar yeah-check-icons--failures nil)

(defun yeah-check-icons--fail (reason)
  (setq yeah-check-icons--failures
        (cons reason yeah-check-icons--failures))
  (message "FAIL %s" reason))

(defun yeah-check-icons--assert (ok reason)
  (unless ok (yeah-check-icons--fail reason)))

(defun yeah-check-icons--decorated-p (string)
  "Return non-nil when STRING carries a decoration glyph.
The codepoints the codicon fonts draw are private use: the port
boxes them when it cannot draw them (the walk of 2026-12-23), so a
clean text line holds none of them."
  (let ((found nil))
    (dotimes (i (length string) found)
      (let ((c (aref string i)))
        (when (and (>= c #xe000) (<= c #xf8ff))
          (setq found t))))))

(defun yeah-check-icons--face-has-family-p (face family)
  "Return non-nil when FACE spec names FAMILY, including a face list."
  (cond
   ((and (consp face) (keywordp (car face)))
    (equal (plist-get face :family) family))
   ((listp face)
    (cl-some (lambda (item)
               (yeah-check-icons--face-has-family-p item family))
             face))
   (t nil)))

(defun yeah-check-icons--kind (state)
  "Return the kind the project's own tables name for STATE, or nil.
The resolution repeats the two lookups the surfaces perform -- the
pulse map of the kernel mode line first, the registry map of states
after -- so the check names the icon without the surfaces exposing a
getter the registry does not own."
  (or (cdr (assq state yeah-mode-line--state-icons))
      (cdr (assq state yeah-faces--status-kinds))))

;; Law one, the plain batch: no font is asked, no glyph rides, the
;; word is the whole state.  Nothing is stubbed here -- the batch
;; display answers `display-multi-font-p' nil, and that answer is
;; itself the fallback the walk of 2026-12-23 demanded.
(let ((line (yeah-sidebar--line
             (list :id "s1" :title "Test" :status 'completed
                   :mtime nil)
             nil)))
  (yeah-check-icons--assert
   (string= line "  completed  Test  ---\n")
   "the batch sidebar line is not clean state text")
  (yeah-check-icons--assert
   (not (yeah-check-icons--decorated-p line))
   "the batch sidebar line carries a private-use glyph")
  (yeah-check-icons--assert
   (keymapp (get-text-property 0 'keymap line))
   "the plain line lost the keymap that answers the tap"))

(let* ((entry (nth 1 (yeah-session-list--entry
                      (list :id "s1" :title "Test" :status 'running
                            :mtime nil))))
       (cell (aref entry 2)))
  (yeah-check-icons--assert
   (equal (substring-no-properties cell) "running")
   "the batch session-list cell is not clean state text")
  (yeah-check-icons--assert
   (not (yeah-check-icons--decorated-p cell))
   "the batch session-list cell carries a private-use glyph"))

;; Law two, the dressed display: the same call with a font the
;; station carries -- the build and display predicates are stubbed
;; the way `check-header-close-glyph' stubs the build, because a
;; batch session cannot answer for a frame that does not exist.  The
;; icon rides BEFORE the word and the word stays whole: an icon that
;; replaces the text is the regression this law forbids.
(cl-letf (((symbol-function 'display-multi-font-p) (lambda () t))
          ((symbol-function 'char-displayable-p) (lambda (&rest _) t))
          ((symbol-function 'yeah-faces--android-build-p) (lambda () nil)))
  (dolist (status '(running awaiting-approval completed cancelled idle))
    (let* ((face (yeah-sidebar--state-face status))
           (glyph (yeah-faces-icon (yeah-check-icons--kind status) face))
           (line (yeah-sidebar--line
                  (list :id "s1" :title "Test" :status status
                        :mtime nil)
                  nil))
           (word (format "%s" status))
           (at (and glyph (string-search glyph line))))
      (yeah-check-icons--assert
       glyph
       (format "the registry names no icon for the %s state" status))
      (yeah-check-icons--assert
       (and at (string-search (concat glyph " " word) line))
       (format "the sidebar line does not ride the icon beside %s"
               status))
      (yeah-check-icons--assert
       (string-search word line)
       (format "the sidebar line lost the word of %s" status))
      (yeah-check-icons--assert
       (and at (equal (get-text-property at 'face line)
                      (get-text-property 0 'face glyph)))
       (format "the icon of %s lost the face its provider gave it"
               status))
      (yeah-check-icons--assert
       (keymapp (get-text-property 0 'keymap line))
       (format "the dressed line of %s lost the keymap" status))
      (let* ((entry (nth 1 (yeah-session-list--entry
                            (list :id "s1" :title "Test" :status status
                                  :mtime nil))))
             (cell (aref entry 2))
             ;; The session list prints the short label of its own
             ;; map (the complaint of 2026-12-28: a fourteen-column
             ;; column truncated `awaiting-approval'); the icon law
             ;; speaks of the word the column actually prints, and
             ;; `check-session-list-labels' holds the help-echo side.
             (label (yeah-session-list--status-label status)))
        (yeah-check-icons--assert
         (and glyph
              (string-search (concat glyph " " label)
                             (substring-no-properties cell)))
         (format "the session-list cell does not ride the icon beside %s"
                 status))
        (yeah-check-icons--assert
         (and glyph
              (equal (substring-no-properties cell)
                     (concat glyph " " label)))
         (format "the session-list cell dressed the word away for %s"
                 status)))))
  ;; A state the project's tables do not name stays quiet even where
  ;; a font could answer: unknown is the list's own word for absence.
  (let ((line (yeah-sidebar--line
               (list :id "s1" :title "Test" :status nil :mtime nil)
               nil)))
    (yeah-check-icons--assert
     (equal line "  unknown  Test  ---\n")
     "the dressed line decorated the unknown state no table names")))

;; Law two-b, Android: the port's `char-displayable-p' answers nil for
;; private-use codepoints the bundled Symbols Nerd Font Mono draws.  A
;; ready family is the trust there; the icon must still ride.
(cl-letf (((symbol-function 'display-multi-font-p) (lambda () t))
          ((symbol-function 'char-displayable-p) (lambda (&rest _) nil))
          ((symbol-function 'font-family-list)
           (lambda (&rest _) (list yeah-faces--icon-font-family)))
          ((symbol-function 'yeah-faces--android-build-p) (lambda () t)))
  (yeah-look-enable)
  (unwind-protect
      (progn
        (dolist (kind '(running success grants))
          (let ((glyph (yeah-faces-icon kind 'yeah-faces-metadata)))
            (yeah-check-icons--assert
             (and glyph (yeah-check-icons--decorated-p glyph))
             (format "the Android family gate dropped the %s icon when char-displayable-p said nil"
                     kind))))
        (let ((private (string #xea77)))
          (yeah-check-icons--assert
           (equal (yeah-faces-glyph private "fallback") private)
           "yeah-faces-glyph dropped a bundled Android glyph when char-displayable-p said nil"))
        ;; The display property of a quiet line must keep the icon's
        ;; font face; stripping it turns the glyph into a hex box.
        (let* ((line (yeah-journal--quiet-line "turn-start" "turn started"))
               (display (get-text-property 0 'display line))
               (face (and (stringp display)
                          (get-text-property 0 'face display))))
          (yeah-check-icons--assert
           (yeah-check-icons--face-has-family-p
            face yeah-faces--icon-font-family)
           "the quiet line stripped the icon font face from its display property"))
        ;; A geometric marker is not in the bundled Nerd font: when
        ;; char-displayable-p refuses it the kernel must keep its
        ;; readable fallback instead of forcing a hex box.
        (let* ((marker (yeah-presentation-marker 'tool 1))
               (face (and (stringp marker)
                          (get-text-property 0 'face marker))))
          (yeah-check-icons--assert
           (null marker)
           "the Android marker ignored the displayability fallback"))
        ;; A private-use glyph the family carries must still travel with
        ;; the decoration face through the marker path.
        (let* ((private (string #xea77))
               (marker (yeah-faces-glyph private "fallback"))
               (face (and (stringp marker)
                          (get-text-property 0 'face marker))))
          (yeah-check-icons--assert
           (and (equal marker private)
                (yeah-check-icons--face-has-family-p
                 face yeah-faces--icon-font-family))
           "a private-use Android glyph lost the decoration face"))
        ;; A tappable button must add its face without overwriting the
        ;; provider's face on an embedded icon.
        (dolist (button (list (yeah-touch--button
                               (yeah-touch--close-label) #'ignore)
                              (yeah-touch--header-button
                               (yeah-touch--close-label) #'ignore)))
          (let* ((glyph (yeah-faces-icon 'close 'yeah-faces-press))
                 (at (and glyph (string-search glyph button)))
                 (face (and at (get-text-property at 'face button))))
            (yeah-check-icons--assert
             (yeah-check-icons--face-has-family-p
              face yeah-faces--icon-font-family)
             "a touch button overwrote the icon font face with the button face"))))
    (yeah-look-disable)))

;; Law three, the source: the two UI files name no glyph themselves.
;; An `nf-' literal in a surface is a second point of adjustment --
;; the registry is the one the request of 2026-12-28 asked for.
(dolist (file '("yeah-sidebar.el" "yeah-session-list.el"))
  (let ((path (locate-library file)))
    (yeah-check-icons--assert
     path
     (format "the check cannot find %s on the load path" file))
    (when path
      (with-temp-buffer
        (insert-file-contents path)
        (yeah-check-icons--assert
         (not (search-forward "nf-" nil t))
         (format "%s names a glyph of its own instead of the registry"
                 file))))))

(if yeah-check-icons--failures
    (kill-emacs 1)
  (message "mobile-icons: the states wear the registry beside the word")
  (kill-emacs 0))

;;; check-mobile-icons.el ends here
