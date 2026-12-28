;;; check-session-list-labels.el --- the Status column speaks short, the tooltip keeps the whole word -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The complaint of 2026-12-28: the Status column of *Yeah Sessions*
;; is fourteen columns wide and the decoration icon rides two of
;; them, so `awaiting-approval' read as `awaitin…' and the phone had
;; no way to ask what the state was.  The fix is a contract in two
;; halves: the printed label is short enough to survive the column
;; whole, and the WHOLE word of the state rides the `help-echo' of
;; the cell -- a shortening, never a loss.  The same law covers every
;; truncating column of the list: Session keeps its whole title in
;; the tooltip, Model and Placement keep their whole values.  This
;; check pins the map, the fit, the tooltip, and the rule that an
;; unnamed state still prints its whole symbol.

;;   emacs -Q --batch -L payload/yeah-mobile/yeah \
;;     -L payload/yeah-mobile/nerd-icons -l tests/check-session-list-labels.el

;; Exit 0 -- the contract holds; 1 -- a FAIL names what broke.

;;; Code:

(require 'cl-lib)
(require 'yeah-session-list)

(defvar check-session-labels--failures nil)

(defun check-session-labels--assert (ok reason)
  (unless ok
    (setq check-session-labels--failures
          (cons reason check-session-labels--failures))
    (message "FAIL %s" reason)))

(defun check-session-labels--cell (status)
  "Return (TEXT . ECHO) of the Status cell the list builds for STATUS."
  (let* ((entry (nth 1 (yeah-session-list--entry
                        (list :id "s1" :title "Test" :status status
                              :mtime nil))))
         (cell (aref entry 2)))
    (cons (substring-no-properties cell)
          (get-text-property 0 'help-echo cell))))

;; The defect named: awaiting-approval prints the short stem, not the
;; hyphenated whole, and the whole word survives in the tooltip.  In
;; the plain batch no icon rides the cell, so the cell IS the label.
(let* ((pair (check-session-labels--cell 'awaiting-approval))
       (text (car pair))
       (echo (cdr pair)))
  (check-session-labels--assert
   (string= text "awaiting")
   (format "the awaiting-approval cell prints `%s', not the short label" text))
  (check-session-labels--assert
   (and (stringp echo) (string-search "awaiting-approval" echo))
   "the awaiting-approval tooltip lost the whole word of the state"))

;; Every mapped label fits the fourteen-column cell beside the icon
;; (the icon and its space ride two columns), and every tooltip names
;; the state by its whole symbol.
(dolist (status (mapcar #'car yeah-session-list--short-status))
  (let* ((pair (check-session-labels--cell status))
         (text (car pair))
         (echo (cdr pair))
         (label (cdr (assq status yeah-session-list--short-status))))
    (check-session-labels--assert
     (string= text label)
     (format "the %s cell prints `%s' instead of the map's `%s'"
             status text label))
    (check-session-labels--assert
     (<= (+ (length text) 3) 14)
     (format "the %s label `%s' still truncates beside the icon"
             status text))
    (check-session-labels--assert
     (and (stringp echo) (string-search (format "%s" status) echo))
     (format "the %s tooltip lost the whole word" status))))

;; An unnamed state is not silenced: it prints its whole symbol and
;; the tooltip agrees.
(let* ((pair (check-session-labels--cell 'waiting))
       (text (car pair))
       (echo (cdr pair)))
  (check-session-labels--assert
   (string= text "waiting")
   (format "an unnamed state printed `%s' instead of its whole symbol" text))
  (check-session-labels--assert
   (and (stringp echo) (string-search "waiting" echo))
   "the tooltip of an unnamed state lost its word"))

;; A nil state -- the index says nothing -- reads `unknown' in the
;; cell and the tooltip, the same word the column header promises.
(let* ((entry (nth 1 (yeah-session-list--entry
                      (list :id "s1" :title "Test" :status nil
                            :mtime nil))))
       (cell (aref entry 2)))
  (check-session-labels--assert
   (string= (substring-no-properties cell) "unknown")
   "the absent state lost the list's own word for absence")
  (check-session-labels--assert
   (string-search "unknown" (or (get-text-property 0 'help-echo cell) ""))
   "the tooltip of the absent state lost its word"))

;; The mid-run warning survived the shortening: running and
;; awaiting-approval still answer that the journal ends mid-run.
(dolist (status '(running awaiting-approval))
  (let ((echo (cdr (check-session-labels--cell status))))
    (check-session-labels--assert
     (and (stringp echo) (string-search "mid-run" echo))
     (format "the %s tooltip lost the mid-run warning" status))))

;; The other columns of the same list carry the same law: the cell
;; clips, the tooltip keeps the whole value.
(let* ((long (make-string 60 ?x))
       (cells (nth 1 (yeah-session-list--entry
                      (list :id "s1" :title long :status 'completed
                            :mtime nil :model long :placement long))))
       (title (aref cells 0))
       (model (aref cells 3))
       (placement (aref cells 4)))
  (check-session-labels--assert
   (string= (get-text-property 0 'help-echo title) long)
   "the truncated title lost its whole value in the tooltip")
  (check-session-labels--assert
   (string= (get-text-property 0 'help-echo model) long)
   "the truncated model lost its whole value in the tooltip")
  (check-session-labels--assert
   (string= (get-text-property 0 'help-echo placement) long)
   "the truncated placement lost its whole value in the tooltip"))

(if check-session-labels--failures
    (kill-emacs 1)
  (message "session-list-labels: short on the column, whole in the tooltip")
  (kill-emacs 0))

;;; check-session-list-labels.el ends here
