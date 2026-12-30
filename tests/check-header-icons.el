;;; check-header-icons.el --- the header verbs read the registry -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The sidebar and *Yeah Sessions* run their verbs through the header
;; buttons of the touch layer, and every touch screen closes through
;; `yeah-touch--close-button'.  Wave i276 entered the header verbs
;; into the central registry of the kernel; the owner's walk of
;; 2026-12-29 set the shape of the session headers: *Yeah Sessions*
;; creates a session from a body button (Новая сессия), the header
;; refresh rides its registry icon, and the close is the cross of
;; every screen at
;; the right border — never the word Закрыть, because a window that
;; closes with a word where every other window closes with a cross
;; is a different act in the same place.  This check holds what the
;; surfaces owe the registry now: the plain batch reads as clean text
;; — words and the build's own marks, no private-use glyph anywhere
;; near them — a display that carries the decoration font may reduce a
;; header verb to the registry glyph with the word in its tooltip (the
;; owner request of 2026-12-30: the narrow phone shows the icon only),
;; and the three
;; source files name no `nf-cod-' glyph of their own: the glyph of a
;; verb is adjusted in the registry alone, the surfaces read kinds.
;;
;;   emacs -Q --batch -L payload/yeah-mobile/yeah \
;;     -L payload/yeah-mobile/nerd-icons -l tests/check-header-icons.el
;;
;; Exit 0 -- every law holds; 1 -- a FAIL names what broke.

;;; Code:

(require 'cl-lib)
(require 'nerd-icons)
(require 'yeah-sidebar)
(require 'yeah-session-list)
(require 'yeah-touch)

(defvar yeah-check-hicons--failures nil)

(defun yeah-check-hicons--assert (ok reason)
  (unless ok
    (push reason yeah-check-hicons--failures)
    (message "FAIL %s" reason)))

(defun yeah-check-hicons--header-text (header)
  "Return HEADER, a `header-line-format' list, as one plain string."
  (mapconcat (lambda (part) (if (stringp part) part ""))
             (if (listp header) header (list header)) ""))

(defun yeah-check-hicons--decorated-p (string)
  "Return non-nil when STRING carries a private-use decoration glyph."
  (let ((found nil))
    (dotimes (i (length string) found)
      (let ((c (aref string i)))
        (when (and (>= c #xe000) (<= c #xf8ff))
          (setq found t))))))

;; Law one, the plain batch: the words stand alone.  Nothing is
;; stubbed — the batch display answers `display-multi-font-p' nil, and
;; that answer is the fallback the phone walk of 2026-12-23 demanded.
(with-temp-buffer
  (yeah-sidebar-mode)
  (let ((text (yeah-check-hicons--header-text header-line-format)))
    (yeah-check-hicons--assert
     (string-search (yeah-tr "Refresh") text)
     "the plain sidebar header lost a verb word")
    (yeah-check-hicons--assert
     (and (or (string-search "×" text) (string-search "✕" text))
          (not (string-search (yeah-tr "Close") text)))
     "the plain sidebar header does not close with the cross")
    (yeah-check-hicons--assert
     (not (yeah-check-hicons--decorated-p text))
     "the plain sidebar header carries a private-use glyph")))
(with-temp-buffer
  (yeah-session-list-mode)
  (with-no-warnings
    (setq-local yeah-session-list--origin (current-buffer))
    (setq-local yeah-session-list--root (make-temp-file "hicons-root-" t)))
  ;; Populate with the sessions of an empty root: the shape is what
  ;; the check reads, not any session, and the empty list keeps the
  ;; header road of the real refresh intact.
  (condition-case err
      (yeah-session-list--populate '())
    (error (yeah-check-hicons--assert
            nil (format "the batch populate signalled: %S" err))))
  (let ((text (yeah-check-hicons--header-text header-line-format)))
    (yeah-check-hicons--assert
     (string-search (yeah-tr "Refresh") text)
     "the plain session-list header lost the refresh verb")
    (yeah-check-hicons--assert
     (not (string-search "Новая" text))
     "the session-list header still carries the new-session button")
    (yeah-check-hicons--assert
     (string-search
      (yeah-touch--label-key (yeah-tr "New session"))
      (buffer-substring-no-properties (point-min) (point-max)))
     "the session-list body misses the new-session button")
    (yeah-check-hicons--assert
     (and (or (string-search "×" text) (string-search "✕" text))
          (not (string-search (yeah-tr "Close") text)))
     "the plain session-list header does not close with the cross")
    (yeah-check-hicons--assert
     (not (yeah-check-hicons--decorated-p text))
     "the plain session-list header carries a private-use glyph"))
  (let ((label (yeah-touch--close-label)))
    (yeah-check-hicons--assert
     (and (member label '("×" "✕"))
          (not (yeah-check-hicons--decorated-p label)))
     "the plain close label is not the build's bare mark")))

;; Law two, the dressed display: the same surfaces with the font the
;; APK carries — the display predicates stubbed the way
;; `check-mobile-icons' stubs them, because a batch session cannot
;; answer for a frame that does not exist.  The registry glyph rides
;; before the word and the word stays whole.
(cl-letf (((symbol-function 'display-multi-font-p) (lambda () t))
          ((symbol-function 'char-displayable-p) (lambda (&rest _) t))
          ((symbol-function 'yeah-faces--android-build-p) (lambda () t))
          ((symbol-function 'yeah-faces--available-p) (lambda (_family) t)))
  ;; The real provider renders here — the payload of the port carries
  ;; nerd-icons and its codicon table, the same data the APK ships —
  ;; so the glyph the law reads is the registry's own codicon for
  ;; `close' and `refresh', not a stand-in the check could fool.
  (let ((refresh-glyph (yeah-faces-icon 'refresh 'yeah-faces-press))
        (close-glyph (yeah-faces-icon 'close 'yeah-faces-press)))
    (yeah-check-hicons--assert
     (and refresh-glyph (yeah-check-hicons--decorated-p refresh-glyph))
     "the registry answers no glyph for refresh on a ready display")
    (yeah-check-hicons--assert
     (and close-glyph (yeah-check-hicons--decorated-p close-glyph))
     "the registry answers no glyph for close on a ready display")
    (with-temp-buffer
      (yeah-sidebar-mode)
      (let ((text (yeah-check-hicons--header-text header-line-format)))
        (yeah-check-hicons--assert
         (string-search refresh-glyph text)
         "the sidebar header does not ride the refresh glyph")
        (yeah-check-hicons--assert
         (string-search close-glyph text)
         "the sidebar header does not ride the close cross")
        (yeah-check-hicons--assert
         (not (string-search (yeah-tr "Refresh") text))
         "the sidebar header kept the word beneath the icon")))
    (with-temp-buffer
      (yeah-session-list-mode)
      (with-no-warnings
        (setq-local yeah-session-list--origin (current-buffer))
        (setq-local yeah-session-list--root (make-temp-file "hicons-root-" t)))
      (yeah-session-list--populate '())
      (let ((text (yeah-check-hicons--header-text header-line-format)))
        (yeah-check-hicons--assert
         (string-search refresh-glyph text)
         "the session-list header does not ride the refresh glyph")
        (yeah-check-hicons--assert
         (not (string-search (yeah-tr "Refresh") text))
         "the session-list header kept the word beneath the icon")
        (yeah-check-hicons--assert
         (string-search close-glyph text)
         "the session-list header does not ride the close cross")
        (yeah-check-hicons--assert
         (not (string-search "Новая" text))
         "the decorated session-list header still carries the new-session button")))
    ;; The close button of a screen: the registry mark dresses the
    ;; build's mark, and the label of the button stays readable.
    (let* ((segment (yeah-touch--close-button #'ignore nil 5))
           (text (substring-no-properties segment))
           (label (yeah-touch--close-label)))
      (yeah-check-hicons--assert
       (string-search close-glyph text)
       "the close button lost the registry mark")
      (yeah-check-hicons--assert
       (and (not (string-search "×" text))
            (not (string-search "✕" text)))
       "the close button kept a second cross under the icon")
      (yeah-check-hicons--assert
       (equal label close-glyph)
       "the close label is not the single registry glyph")
      (yeah-check-hicons--assert
       (and (not (string-search "×" label))
            (not (string-search "✕" label)))
       "the close label kept a second cross beside the registry glyph"))))


;; Law three, the source: no surface names a glyph.  An `nf-cod-'
;; literal in a UI file is a second point of adjustment; the registry
;; is the one.  (The word `nf-' may appear in prose — the docstrings
;; say what this check forbids — so the scan reads the glyph prefix.)
(dolist (file '("yeah-sidebar.el" "yeah-session-list.el" "yeah-touch.el"))
  (let ((path (locate-library file)))
    (yeah-check-hicons--assert
     path
     (format "the check cannot find %s on the load path" file))
    (when path
      (with-temp-buffer
        (insert-file-contents path)
        (yeah-check-hicons--assert
         (not (search-forward "nf-cod-" nil t))
         (format "%s names a glyph of its own instead of the registry"
                 file))))))

(if yeah-check-hicons--failures
    (kill-emacs 1)
  (message "header-icons: the verbs wear the registry beside the word")
  (kill-emacs 0))

;;; check-header-icons.el ends here
