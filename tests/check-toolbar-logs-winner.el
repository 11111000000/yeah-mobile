;;; check-toolbar-logs-winner.el --- the bar carries logs and the screen history -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.
;;
;; Verifier of the claim `the-bar-carries-logs-and-the-screen-history':
;; the tool bar names one Логи button that opens the three views of
;; the message journal, and the pair of buttons that walks the window
;; history the Android edge gesture will not hand over (the walk of
;; 2026-12-29).  The classifier reads the errors and the warnings out
;; of *Messages* the way the phone's own error reads, and a winner
;; button with an empty history says so in words instead of ringing
;; the bell the phone answers with a vibration.
;;
;;   emacs -Q --batch -L payload/yeah-mobile/yeah \
;;     -l tests/check-toolbar-logs-winner.el
;;
;; Exit codes: 0 -- every law holds; 1 -- a FAIL names what broke.

;;; Code:

(require 'cl-lib)
(require 'yeah-logs)
(require 'yeah-touch)

(defvar check-tlw--failures nil)

(defun check-tlw--assert (ok reason)
  (unless ok
    (push reason check-tlw--failures)
    (message "FAIL %s" reason)))

(defun check-tlw--cell (map key)
  "Return the menu-item cell bound to KEY in MAP, or nil."
  (assq key (cdr map)))

(defun check-tlw--command (cell)
  "Return the command of the menu-item CELL, or nil."
  (and (consp cell) (nth 3 cell)))

(defun check-tlw--label (cell)
  "Return the label of the menu-item CELL, or nil."
  (and (consp cell) (nth 2 cell)))

;; Law one: the bar carries the three new buttons with their commands.
(cl-letf (((symbol-function 'yeah-touch--icon) (lambda (_name) nil)))
  (let ((map (with-temp-buffer
               (setq major-mode 'fundamental-mode)
               (yeah-touch--build-tool-bar-map))))
    (check-tlw--assert
     (eq (check-tlw--command (check-tlw--cell map 'logs))
         'yeah-logs-menu)
     "the bar does not carry the Logs button on its menu command")
    (check-tlw--assert
     (equal (check-tlw--label (check-tlw--cell map 'logs)) (yeah-tr "Logs"))
     "the logs button lost its label")
    (check-tlw--assert
     (eq (check-tlw--command (check-tlw--cell map 'back))
         'yeah-touch--winner-back)
     "the bar does not carry the Back button on the winner road")
    (check-tlw--assert
     (eq (check-tlw--command (check-tlw--cell map 'forward))
         'yeah-touch--winner-forward)
     "the bar does not carry the Forward button on the winner road")))

;; Law two: the classifier reads the phone's own error and a warning
;; out of *Messages*, and a plain note is neither.  The timer line is
;; the exact shape of the 2026-12-29 bug: no severity property, the
;; word Error alone.
(with-temp-buffer
  (rename-buffer "*Messages*" t)
  (let ((inhibit-read-only t)) (erase-buffer))
  (message "Loading init...done")
  (message "Error running timer: (wrong-type-argument windowp #<frame F1>)")
  (display-warning 'compile "unused lexical variable x" :warning)
  (message "void-function: set-frame-buffer"))
(let ((errors (yeah-logs--collect 'errors))
      (warnings (yeah-logs--collect 'warnings))
      (all (yeah-logs--collect 'messages)))
  (check-tlw--assert
   (seq-some (lambda (e) (string-search "Error running timer" e)) errors)
   "the timer error is not read as an error")
  (check-tlw--assert
   (seq-some (lambda (e) (string-search "void-function" e)) errors)
   "a void-function line is not read as an error")
  (check-tlw--assert
   (seq-some (lambda (w) (string-search "Warning" w)) warnings)
   "the display-warning line is not read as a warning")
  (check-tlw--assert
   (not (seq-some (lambda (w) (string-search "Loading init" w)) warnings))
   "a plain note rode the warning view")
  (check-tlw--assert
   (>= (length all) 4)
   "the whole journal view lost its entries"))

;; Law three: an empty window history answers in words, never with a
;; signal -- a signal inside a toolbar tap is the bell the phone
;; vibrates (the walk of 2026-12-29).
(cl-letf (((symbol-function 'winner-undo)
           (lambda () (signal 'error '("No further window configuration back"))))
          ((symbol-function 'winner-redo)
           (lambda () (signal 'error '("No further window configuration forward")))))
  (condition-case err
      (progn (yeah-touch--winner-back)
             (check-tlw--assert t "back"))
    (error
     (check-tlw--assert nil (format "the back button signalled: %S" err))))
  (condition-case err
      (progn (yeah-touch--winner-forward)
             (check-tlw--assert t "forward"))
    (error
     (check-tlw--assert nil (format "the forward button signalled: %S" err)))))

;; Law four: the three icons ship in the payload as real PNGs.
(dolist (name '("yeah-logs" "yeah-back" "yeah-forward"))
  (let ((path (expand-file-name
               (format "payload/yeah-mobile/yeah/icons/%s.png" name)
               default-directory)))
    (check-tlw--assert
     (and (file-exists-p path) (> (file-attribute-size
                                   (file-attributes path)) 100))
     (format "the icon %s is missing or empty" name))))

(if check-tlw--failures
    (progn
      (dolist (failure (nreverse check-tlw--failures))
        (message "FAIL %s" failure))
      (kill-emacs 1))
  (message "toolbar-logs-winner: the bar carries Logs, Back and Forward, and the views read the journal")
  (kill-emacs 0))

;;; check-toolbar-logs-winner.el ends here
