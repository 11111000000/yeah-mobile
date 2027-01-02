;;; check-journal-inline-details.el --- the tap unfolds in place -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The walk of 2026-12-31: a tap on a journal row opened a separate
;; page that replaced the journal.  The tap now unfolds the row in
;; place -- the arguments, the measured state and the body of the
;; result formatted for reading, information and not the structure
;; of the raw page -- and the compact row folds it back; the unfold
;; survives the updates of a live run.  The unfolded body is text a
;; finger scrolls: it carries no keymap, no mouse face and no click
;; help, because a body that answers a tap is a screen-sized button
;; that eats the scroll (the walk of 2027-01-02).  The raw page moved
;; to the header's record button, and it opens as the one sheet of
;; the compact layout -- as wide as the frame, above the dock
;; the journal, never instead of it.
;;
;;   emacs -Q --batch -L payload/yeah-mobile/yeah \
;;     -L payload/yeah-mobile/nerd-icons -l tests/check-journal-inline-details.el
;;
;; Exit 0 -- the tap unfolds and the page stays in its own window;
;; 1 -- a FAIL names what broke.

;;; Code:

(require 'cl-lib)
(require 'json)
(require 'nerd-icons)
(require 'yeah-journal)
(require 'yeah-ui)
(require 'yeah-journal-details)
(require 'yeah-touch)

(defvar check-inline--failures nil)

(defun check-inline--note (ok what)
  (unless ok
    (setq check-inline--failures (cons what check-inline--failures))
    (message "FAIL %s" what)))

(defun check-inline--fixture ()
  "Write the durable records of one call into a temporary JSONL."
  (let ((path (make-temp-file "yeah-inline-check-" nil ".jsonl")))
    (with-temp-file path
      (insert (json-encode
               (list :type "tool-request" :id 1 :tool "bash"
                     :args "(\"ls -la /data\")"
                     :named_args (list :command "ls -la /data"
                                       :timeout 30 :directory "/tmp"
                                       :idle 20)
                     :tool_call_id "call-1"))
              "\n"
              (json-encode
               (list :type "tool-end" :id 2 :tool "bash" :ok t
                     :payload "file1\nfile2\nfile3"
                     :duration_ms 1200
                     :tool_call_id "call-1"))
              "\n"))
    path))

(defun check-inline--view (extra)
  "Return a view of one bash call; EXTRA appends one more call."
  (yeah-ui-view
   (append
    (list (list :type "tool-request" :id 10 :tool "bash"
                :named_args (list :command "ls -la /data"
                                  :timeout 30 :directory "/tmp"
                                  :idle 20)
                :tool_call_id "call-1")
          (list :type "tool-end" :id 11 :tool "bash" :ok t
                :payload "file1" :tool_call_id "call-1"))
    (when extra
      (list (list :type "tool-request" :id 12 :tool "grep"
                  :args "(\"file1\")" :tool_call_id "call-2")
            (list :type "tool-end" :id 13 :tool "grep" :ok t
                  :payload "file1" :tool_call_id "call-2"))))))

(defun check-inline--open ()
  "Open a compact journal of one bash call and return the buffer."
  (let* ((buffer (get-buffer-create "*Yeah check inline details*"))
         (journal (yeah-journal--make :buffer buffer :driver nil)))
    (with-current-buffer buffer
      (yeah-journal-mode)
      (let ((inhibit-read-only t))
        (erase-buffer))
      (setq yeah-journal--current journal)
      (setq yeah-journal--view-level 'chat)
      (yeah-journal-full-render journal (check-inline--view nil)))
    buffer))

(defun check-inline--row-block (buffer)
  "Return the block plist of the bash row of BUFFER, after point."
  (with-current-buffer buffer
    (goto-char (point-min))
    (and (search-forward "bash" nil t)
         (get-text-property (point) 'yeah-journal-block))))

(defun check-inline--buffer-text (buffer)
  (with-current-buffer buffer
    (buffer-substring-no-properties (point-min) (point-max))))

(let* ((fixture (check-inline--fixture))
       (journal-buffer nil)
       (journal nil)
       (real-session-path (symbol-function 'yeah-journal-details--session-path)))
  (setq yeah-journal-details--records-cache nil)
  (cl-letf (((symbol-function 'yeah-journal-details--session-path)
             (lambda () fixture)))
    (setq journal-buffer (check-inline--open))
    ;; The person reads the journal: the tap runs where the journal is.
    (switch-to-buffer journal-buffer)
    (setq journal (with-current-buffer journal-buffer yeah-journal--current))
    ;; The tap unfolds the row in place.
    (let ((block (check-inline--row-block journal-buffer)))
      (check-inline--note (listp block) "the compact row carries no block")
      (when (listp block)
        (with-current-buffer journal-buffer
          (goto-char (point-min))
          (search-forward "bash")
          (beginning-of-line)
          (check-inline--note
           (get-text-property (point) 'keymap)
           "the compact row does not answer the tap that unfolds it")
          (setq block (get-text-property (point) 'yeah-journal-block)))
        (with-current-buffer journal-buffer
          (yeah-journal--toggle-details block))
        (let ((text (check-inline--buffer-text journal-buffer)))
          (check-inline--note
           (and (string-match-p "command: ls -la /data" text)
                (string-match-p "file1" text))
           "the unfolded row does not carry the record's information")
          ;; The order is the word of 2027-01-01: the tool and the
          ;; command first -- the heading scrolls off, so the words
          ;; that name the call ride with the body -- then the
          ;; service keys in human words.
          (let ((at-tool (string-search "tool: bash" text))
                (at-command (string-search "command: ls -la /data" text))
                (at-wait (string-search "wait limit: 30" text))
                (at-directory (string-search "working directory: /tmp" text))
                (at-idle (string-search "idle reset: 20" text)))
            (check-inline--note
             (and at-tool at-command at-wait at-directory at-idle
                  (< at-tool at-command at-wait at-directory at-idle))
             (format "the unfold does not read tool, command, wait limit, working directory, idle reset in order (at %S %S %S %S %S)"
                     at-tool at-command at-wait at-directory at-idle)))
          (check-inline--note
           (eq (window-buffer (selected-window)) journal-buffer)
           "the unfold moved the screen to another buffer")
          (check-inline--note
           (with-current-buffer journal-buffer
             (let ((body (progn (goto-char (point-min))
                                (search-forward "command:" nil t)
                                (match-beginning 0))))
               (and (not (get-text-property body 'keymap))
                    (not (get-text-property body 'mouse-face))
                    (not (get-text-property body 'help-echo)))))
           "the unfolded body is a button instead of scrollable text")
          (check-inline--note
           (with-current-buffer journal-buffer
             (let ((found nil))
               (goto-char (point-min))
               (while (and (not found)
                           (search-forward "Close" nil t))
                 (let* ((start (match-beginning 0))
                        (map (get-text-property start 'keymap)))
                   (when (and map
                              (eq (lookup-key map [mouse-1])
                                  #'yeah-journal--toggle-details-at-point))
                     (setq found t))))
               found))
           "the unfolded row carries no small control that folds it back")
          ;; A second tap folds it back.
          (with-current-buffer journal-buffer
            (yeah-journal--toggle-details block))
          (check-inline--note
           (not (string-match-p "command:" (check-inline--buffer-text
                                           journal-buffer)))
           "the second tap did not fold the row back")
          ;; The unfold survives the updates of a live run.
          (with-current-buffer journal-buffer
            (yeah-journal--toggle-details block))
          (yeah-journal-update journal (check-inline--view t))
          (yeah-journal--flush-pending journal)
          (check-inline--note
           (string-match-p "command: ls -la /data"
                           (check-inline--buffer-text journal-buffer))
           "the unfold did not survive the update of a live run")))
      ;; The header's record button opens the raw page in its own
      ;; window, and the journal keeps its screen.
      (with-current-buffer journal-buffer
        (goto-char (point-min))
        (search-forward "bash"))
      ;; The record page is the one sheet of the compact layout: as
      ;; wide as the frame, above the dock, and the journal keeps its
      ;; screen.  The close is the sheet's own road, and the page's
      ;; buffer dies with it.
      (let ((buffer-before (window-buffer (selected-window)))
            (sheet-window nil))
        (yeah-journal-details-open-at-point)
        (setq sheet-window (cl-find-if
                            (lambda (w)
                              (window-parameter w 'yeah-layout-sheet))
                            (window-list)))
        (check-inline--note
         (window-live-p sheet-window)
         "the record button opened no sheet")
        (when (window-live-p sheet-window)
          (check-inline--note
           (buffer-live-p (window-buffer sheet-window))
           "the record page is not a live buffer")
          (check-inline--note
           (= (window-total-width sheet-window)
              (window-total-width (frame-root-window)))
           "the record page is not as wide as the frame")
          (check-inline--note
           (eq (window-buffer (selected-window)) buffer-before)
           "the record page replaced the journal on the screen")
          (let ((page (check-inline--buffer-text
                       (window-buffer sheet-window))))
            (check-inline--note
             (and page (string-match-p "tool-request" page))
             "the record page does not carry the raw records")))
        ;; the close: the sheet's own road; the page's buffer with it
        (let ((page-buffer (and (window-live-p sheet-window)
                                (window-buffer sheet-window))))
          (when (window-live-p sheet-window)
            (with-selected-window sheet-window
              (yeah-journal-details-close)))
          (check-inline--note
           (or (not (window-live-p sheet-window))
               (not (eq (window-buffer sheet-window) page-buffer)))
           "the record sheet survived its close")
          (check-inline--note
           (eq (window-buffer (selected-window)) buffer-before)
           "the close replaced the journal on the screen"))))
    ;; The strip carries the record button.
    (with-current-buffer journal-buffer
      (let* ((strip (yeah-touch--header-strip))
             (found nil))
        (dotimes (i (length strip))
          (let ((map (get-text-property i 'keymap strip)))
            (when (and map
                       (eq (lookup-key map [header-line mouse-1])
                           #'yeah-journal-details-open-at-point))
              (setq found t))))
        (check-inline--note
         found "the header strip carries no record button")))
    (setq yeah-journal-details--records-cache nil)
    (delete-file fixture))
  (when (buffer-live-p journal-buffer)
    (kill-buffer journal-buffer)))

(if check-inline--failures
    (progn
      (dolist (failure (nreverse check-inline--failures))
        (message "inline details FAIL: %s" failure))
      (kill-emacs 1))
  (message "inline details: the tap unfolds in place, the page has its own window")
  (kill-emacs 0))

;;; check-journal-inline-details.el ends here
