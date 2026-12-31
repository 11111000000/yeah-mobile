;;; check-journal-heading-icons.el --- one heading, one mark -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The walk of 2026-12-31 caught the Activity heading wearing its
;; pulse twice on the phone: the outline stars drew the kind's icon
;; and the label drew it again.  The rule now is one heading, one
;; mark -- the outline draws the glyph, and a label whose outline
;; already carries one draws text only.  This check holds every
;; heading of the journal to it: on a display that carries the
;; decoration font the heading line of a speaker and the heading of
;; the activity wear exactly one private-use glyph each; the compact
;; tool row keeps its own state glyph beside the outline glyph, and
;; the row's name draws no second glyph of its own.
;;
;;   emacs -Q --batch -L payload/yeah-mobile/yeah \
;;     -L payload/yeah-mobile/nerd-icons -l tests/check-journal-heading-icons.el
;;
;; Exit 0 -- every heading carries one mark; 1 -- a FAIL names what broke.

;;; Code:

(require 'cl-lib)
(require 'nerd-icons)
(require 'yeah-journal)
(require 'yeah-ui)

(defvar check-hicons--failures nil)

(defun check-hicons--note (ok what)
  (unless ok
    (setq check-hicons--failures (cons what check-hicons--failures))
    (message "FAIL %s" what)))

(defun check-hicons--pua-count (text)
  "Count the private-use glyphs of the string TEXT."
  (let ((count 0))
    (dolist (c (string-to-list text) count)
      (when (and (>= c #xe000) (<= c #xf8ff))
        (setq count (1+ count))))))

(defun check-hicons--drawn-glyphs (buffer beg end)
  "Count the glyphs the display draws between BEG and END in BUFFER.
The outline glyph rides the `display' property of the stars: the
count reads the property's string instead of the star it replaces,
and a glyph drawn as text counts as itself."
  (let ((count 0))
    (with-current-buffer buffer
      (let ((pos beg)
            (last-disp nil))
        (while (< pos end)
          (let ((disp (get-text-property pos 'display)))
            ;; One glyph spans the run of characters that carry it:
            ;; the two stars of a heading share their marker, and a
            ;; count per character would count the mark twice.
            (cond
             ((and (eq disp last-disp) (stringp disp)))
             ((stringp disp)
              (setq count (+ count (check-hicons--pua-count disp))))
             ((and (consp disp) (stringp (car disp)))
              (setq count (+ count (check-hicons--pua-count (car disp)))))
             ((let ((c (char-after pos)))
                (and (>= c #xe000) (<= c #xf8ff)))
              (setq count (1+ count))))
            (setq last-disp disp))
          (setq pos (1+ pos)))))
    count))

(defun check-hicons--view ()
  "Return a view of a turn: a person, an activity, two calls."
  (yeah-ui-view
   (list (list :type "user-message" :id 1 :payload "analyze the causes")
         (list :type "tool-request" :id 2 :tool "journal-query"
               :named_args (list :query "records, last")
               :tool_call_id "call-1")
         (list :type "tool-end" :id 3 :tool "journal-query" :ok t
               :payload "ok" :tool_call_id "call-1")
         (list :type "assistant-message" :id 4 :payload "the causes follow"))))

(defun check-hicons--open ()
  "Open a journal of the view in a buffer of its own and return it."
  (let* ((buffer (get-buffer-create "*Yeah check heading icons*"))
         (journal (yeah-journal--make :buffer buffer :driver nil)))
    (with-current-buffer buffer
      (yeah-journal-mode)
      (let ((inhibit-read-only t))
        (erase-buffer))
      (setq yeah-journal--current journal)
      (yeah-journal-full-render journal (check-hicons--view)))
    buffer))

(defun check-hicons--heading-line (buffer label)
  "Return (BEG . END) of the heading line of BUFFER that names LABEL."
  (with-current-buffer buffer
    (goto-char (point-min))
    (let ((found nil))
      (while (and (not found) (re-search-forward label nil t))
        (when (get-text-property (line-beginning-position)
                                 'yeah-journal-heading)
          (setq found (cons (line-beginning-position)
                            (line-end-position)))))
      found)))

(let ((buffer nil))
  (setq yeah-icons 'always)
  (cl-letf (((symbol-function 'display-multi-font-p) (lambda () t))
            ((symbol-function 'char-displayable-p) (lambda (&rest _) t))
            ((symbol-function 'yeah-faces--android-build-p) (lambda () nil))
            ((symbol-value 'window-system) 'android))
    (setq buffer (check-hicons--open)))
  (let* ((activity (check-hicons--heading-line buffer "Activity"))
         (user (check-hicons--heading-line buffer "User"))
         (row (check-hicons--heading-line buffer "journal-query"))
         (activity-glyphs (and activity
                               (check-hicons--drawn-glyphs
                                buffer (car activity) (cdr activity))))
         (user-glyphs (and user
                           (check-hicons--drawn-glyphs
                            buffer (car user) (cdr user))))
         (row-glyphs (and row
                          (check-hicons--drawn-glyphs
                           buffer (car row) (cdr row)))))
    (check-hicons--note activity "the Activity heading is missing")
    (when activity
      (check-hicons--note
       (= activity-glyphs 1)
       (format "the Activity heading wears %d glyphs, not one"
               activity-glyphs)))
    ;; A speaker: the account glyph of the outline, and no second
    ;; glyph in the label.
    (check-hicons--note user "the User heading is missing")
    (when user
      (check-hicons--note
       (= user-glyphs 1)
       (format "the User heading wears %d glyphs, not one"
               user-glyphs)))
    ;; The compact row: the outline glyph and the state glyph of the
    ;; row are two marks of two kinds; the name itself adds none.
    (check-hicons--note row "the compact tool row is missing")
    (when row
      (check-hicons--note
       (<= row-glyphs 2)
       (format "the compact tool row wears %d glyphs"
               row-glyphs))))
  (setq yeah-icons 'auto)
  (when buffer (kill-buffer buffer)))

(if check-hicons--failures
    (progn
      (dolist (failure (nreverse check-hicons--failures))
        (message "heading icons FAIL: %s" failure))
      (kill-emacs 1))
  (message "heading icons: every heading carries one mark")
  (kill-emacs 0))

;;; check-journal-heading-icons.el ends here
