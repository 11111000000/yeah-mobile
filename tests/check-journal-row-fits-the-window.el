;;; check-journal-row-fits-the-window.el --- the row reads the window -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The walk of 2027-01-02 read the compact tool row of the phone at a
;; zoomed-out font: the mirror of ACP carries the titled command
;; whole, the row cut it at the short cap of a name -- twenty columns
;; -- and the right half of the screen stood empty.  The row now
;; takes the budget of the window it shows in: a zoom that changes
;; the font changes the count of columns, a wide window reads more of
;; the command, a narrow one still fits, and a zoom schedules a fresh
;; render so the rows follow the new count.
;;
;;   emacs -Q --batch -L payload/yeah-mobile/yeah \
;;     -L payload/yeah-mobile/compat -L payload/yeah-mobile/nerd-icons \
;;     -l tests/check-journal-row-fits-the-window.el
;;
;; Exit 0 -- the row reads the window; 1 -- a FAIL names what merged.

;;; Code:

(require 'cl-lib)
(require 'nerd-icons)
(require 'yeah-journal)
(require 'yeah-ui)

(defvar check-rfit--failures nil)

(defun check-rfit--note (ok what)
  (unless ok
    (setq check-rfit--failures (cons what check-rfit--failures))
    (message "FAIL %s" what)))

(defun check-rfit--view ()
  "Return a view whose mirror row and split row carry long commands."
  (yeah-ui-view
   (list
    ;; The mirror of ACP carries the titled command whole: the record's
    ;; tool already reads «name: arguments», so the summary is the row.
    (list :type "tool-request" :id 1
          :tool "bash: cd /data/data/org.mozilla.fennec/fennec/places.sqlite-wal and the titled command the mirror carries whole on the wire"
          :tool_call_id "call-1")
    (list :type "tool-end" :id 2 :tool "bash" :ok t :payload "ok"
          :duration_ms 1200 :tool_call_id "call-1")
    ;; The kernel road carries the executable and its arguments apart.
    (list :type "tool-request" :id 3 :tool "bash"
          :named_args (list :command "ls -la /data/data/org.mozilla.fennec/fennec/places.sqlite")
          :tool_call_id "call-2")
    (list :type "tool-end" :id 4 :tool "bash" :ok t :payload "file1"
          :duration_ms 900 :tool_call_id "call-2"))))

(defun check-rfit--open (view width)
  "Open VIEW in a journal whose window answers WIDTH columns."
  ;; One render, one buffer: the widths of the three windows must not
  ;; read one erased page.
  (let* ((buffer (generate-new-buffer "*Yeah check row fits*"))
         (journal (yeah-journal--make :buffer buffer :driver nil)))
    (with-current-buffer buffer
      (yeah-journal-mode)
      (let ((inhibit-read-only t))
        (erase-buffer))
      (setq yeah-journal--current journal)
      ;; The window is a stub that answers WIDTH: the fit is the
      ;; subject, and the batch of the check owns the display.
      (cl-letf (((symbol-function 'get-buffer-window)
                 (lambda (&rest _) 'check-rfit--window))
                ((symbol-function 'window-live-p)
                 (lambda (&rest _) t))
                ((symbol-function 'window-width)
                 (lambda (&rest _) width)))
        (yeah-journal-full-render journal view)))
    buffer))

(defun check-rfit--row-width (buffer label-regexp)
  "Return the display width of the row LABEL-REGEXP names in BUFFER.
The row's own text is what the window carries: a status whose glyph
the batch cannot name still occupies its column, and the width of
the whole line is the width the window spends."
  (with-current-buffer buffer
    (goto-char (point-min))
    (when (re-search-forward label-regexp nil t)
      (string-width
       (buffer-substring-no-properties
        (line-beginning-position) (line-end-position))))))

(let ((mirror nil) (narrow nil) (split nil))
  (setq yeah-icons 'always)
  (cl-letf (((symbol-function 'display-multi-font-p) (lambda () t))
            ((symbol-function 'char-displayable-p) (lambda (&rest _) t))
            ((symbol-function 'yeah-faces--android-build-p) (lambda () nil))
            ((symbol-value 'window-system) 'android))
    ;; A wide window reads the titled command far past the old cap.
    (setq mirror (check-rfit--open (check-rfit--view) 100))
    ;; A narrow one still fits the columns it has.
    (setq narrow (check-rfit--open (check-rfit--view) 44))
    (setq split (check-rfit--open (check-rfit--view) 100)))
  (let ((wide-width (check-rfit--row-width mirror "bash: cd"))
        (fit-width (check-rfit--row-width narrow "bash: cd"))
        (split-width (check-rfit--row-width split "ls -la")))
    (check-rfit--note wide-width "the mirror row of the wide window is missing")
    (check-rfit--note fit-width "the mirror row of the narrow window is missing")
    (check-rfit--note split-width "the split row of the wide window is missing")
    (when wide-width
      ;; The old tree cut the titled command at the cap of a name:
      ;; twenty columns whatever the window held.
      (check-rfit--note (>= wide-width 60)
                        (format "the wide window reads only %d columns of the command" wide-width))
      (check-rfit--note (<= wide-width 100)
                        (format "the wide row overflows its own budget: %d" wide-width)))
    (when fit-width
      (check-rfit--note (<= fit-width 44)
                        (format "the narrow row does not fit the window: %d columns" fit-width)))
    (when (and wide-width fit-width)
      (check-rfit--note (/= wide-width fit-width)
                        "the row reads one width whatever the window holds"))
    (when split-width
      (check-rfit--note (>= split-width 50)
                        (format "the split row leaves the wide window's room unused: %d" split-width))))
  ;; A zoom changes the count of columns; the journal renders again.
  (let ((advice-live (and (fboundp 'advice-member-p)
                          (advice-member-p #'yeah-journal--refit-after-zoom
                                           'text-scale-set)))
        (real (symbol-function 'yeah-journal-full-render))
        (renders 0))
    (check-rfit--note advice-live "the zoom road carries no refit of the journal")
    (when advice-live
      (cl-letf (((symbol-function 'yeah-journal-full-render)
                 (lambda (journal &optional view)
                   (setq renders (1+ renders))
                   (funcall real journal view)))
               ((symbol-function 'run-at-time)
                 (lambda (_secs _repeat fn &rest args)
                   ;; A timer answers an object `cancel-timer' may
                   ;; hold; the gesture's render runs at once here.
                   (apply fn args)
                   (timer-create))))
        (with-current-buffer narrow
          (text-scale-set 1)
          (text-scale-set 0))
        (check-rfit--note (>= renders 1)
                          "a zoom in the journal scheduled no fresh render"))))
  (when check-rfit--failures
    (dolist (failure (nreverse check-rfit--failures))
      (message "row fit FAIL: %s" failure))
    (kill-buffer mirror) (kill-buffer narrow) (kill-buffer split)
    ;; The method reads exit codes: 1 is the only word for a failed
    ;; check, and an unhandled `error' would answer 255 -- a code the
    ;; verdict map cannot tell from a broken tool.
    (kill-emacs 1))
  (kill-buffer mirror) (kill-buffer narrow) (kill-buffer split)
  (message "check-journal-row-fits-the-window: the row reads the window"))

(provide 'check-journal-row-fits-the-window)
;;; check-journal-row-fits-the-window.el ends here
