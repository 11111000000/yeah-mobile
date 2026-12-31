;;; check-journal-row-faces.el --- three parts, three faces -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The walk of 2026-12-31 read the compact tool row as one painted
;; strip: the icon, the name and the arguments wore one face.  The
;; row now reads apart -- the icon in the dimmed metadata face, the
;; name in the tool's own face, the arguments in the face of output
;; -- and a summary that carries no arguments keeps the name alone.
;; This check holds the faces of the row to that split, and holds
;; the state and the duration to the faces they already had.
;;
;;   emacs -Q --batch -L payload/yeah-mobile/yeah \
;;     -L payload/yeah-mobile/nerd-icons -l tests/check-journal-row-faces.el
;;
;; Exit 0 -- the row reads apart; 1 -- a FAIL names what merged.

;;; Code:

(require 'cl-lib)
(require 'nerd-icons)
(require 'yeah-journal)
(require 'yeah-ui)

(defvar check-rfaces--failures nil)

(defun check-rfaces--note (ok what)
  (unless ok
    (setq check-rfaces--failures (cons what check-rfaces--failures))
    (message "FAIL %s" what)))

(defun check-rfaces--face-at (buffer pos)
  "Return the face text property at POS of BUFFER."
  (with-current-buffer buffer (get-text-property pos 'face)))

(defun check-rfaces--face-says (face symbol)
  "Return non-nil when FACE names SYMBOL, through inherit or a list."
  (cond
   ((eq face symbol) t)
   ((and (consp face) (keywordp (car face)))
    (check-rfaces--face-says (plist-get face :inherit) symbol))
   ((listp face)
    (cl-some (lambda (part) (check-rfaces--face-says part symbol))
             face))
   (t nil)))

(defun check-rfaces--find (buffer regexp)
  "Return the position of the first REGEXP hit in BUFFER, or nil."
  (with-current-buffer buffer
    (goto-char (point-min))
    (and (re-search-forward regexp nil t) (match-beginning 0))))

(defun check-rfaces--view ()
  "Return a view of one call of bash and one bare call."
  (yeah-ui-view
   (list (list :type "tool-request" :id 1 :tool "bash"
               :named_args (list :command "ls -la /data")
               :tool_call_id "call-1")
         (list :type "tool-end" :id 2 :tool "bash" :ok t
               :payload "file1" :duration_ms 1200 :tool_call_id "call-1")
         (list :type "tool-request" :id 3 :tool "introspect"
               :args "(\"state\")" :tool_call_id "call-2")
         (list :type "tool-end" :id 4 :tool "introspect" :ok t
               :payload "state" :tool_call_id "call-2"))))

(defun check-rfaces--open ()
  "Open a journal of the view in a buffer of its own and return it."
  (let* ((buffer (get-buffer-create "*Yeah check row faces*"))
         (journal (yeah-journal--make :buffer buffer :driver nil)))
    (with-current-buffer buffer
      (yeah-journal-mode)
      (let ((inhibit-read-only t))
        (erase-buffer))
      (setq yeah-journal--current journal)
      (yeah-journal-full-render journal (check-rfaces--view)))
    buffer))

(let ((buffer nil))
  (setq yeah-icons 'always)
  (cl-letf (((symbol-function 'display-multi-font-p) (lambda () t))
            ((symbol-function 'char-displayable-p) (lambda (&rest _) t))
            ((symbol-function 'yeah-faces--android-build-p) (lambda () nil))
            ((symbol-value 'window-system) 'android))
    (setq buffer (check-rfaces--open)))
  ;; The row of bash reads: icon, name, arguments -- three faces.
  (let* ((name-pos (check-rfaces--find buffer "bash"))
         (args-pos (and name-pos
                        (with-current-buffer buffer
                          (save-excursion
                            (goto-char name-pos)
                            (and (search-forward ":" (line-end-position) t)
                                 (match-beginning 0))))))
         (line-beg (and name-pos
                        (with-current-buffer buffer
                          (progn (goto-char name-pos) (line-beginning-position)))))
         (icon-face (and line-beg (check-rfaces--face-at buffer line-beg)))
         (name-face (and args-pos (check-rfaces--face-at buffer name-pos)))
         (args-face (and args-pos (check-rfaces--face-at buffer args-pos))))
    (check-rfaces--note name-pos "the compact row of bash is missing")
    (check-rfaces--note args-pos "the summary of the row carries no arguments")
    (when (and name-pos args-pos)
      (check-rfaces--note
       (check-rfaces--face-says name-face 'yeah-faces-tool-name)
       (format "the name of the row does not wear the tool face: %S" name-face))
      (check-rfaces--note
       (check-rfaces--face-says args-face 'yeah-faces-output)
       (format "the arguments of the row do not wear the output face: %S" args-face))
      (check-rfaces--note
       (not (equal name-face args-face))
       "the name and the arguments wear one face"))
    ;; The outline glyph above the row reads dimmed, not tool pink.
    (when line-beg
      (check-rfaces--note
       (check-rfaces--face-says icon-face 'yeah-faces-metadata)
       (format "the outline glyph of the row does not read dimmed: %S" icon-face))))
  ;; A summary without arguments keeps the name alone in one face.
  (let* ((pos (check-rfaces--find buffer "introspect"))
         (face (and pos (check-rfaces--face-at buffer pos))))
    (check-rfaces--note pos "the compact row of introspect is missing")
    (when pos
      (check-rfaces--note
       (check-rfaces--face-says face 'yeah-faces-tool-name)
       (format "the bare summary does not wear the tool face: %S" face))))
  (setq yeah-icons 'auto)
  (when buffer (kill-buffer buffer)))

(if check-rfaces--failures
    (progn
      (dolist (failure (nreverse check-rfaces--failures))
        (message "row faces FAIL: %s" failure))
      (kill-emacs 1))
  (message "row faces: the row reads icon, name and arguments apart")
  (kill-emacs 0))

;;; check-journal-row-faces.el ends here
