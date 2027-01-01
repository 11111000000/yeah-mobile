;;; yeah-journal-details.el --- lazy details of one journal block -*- lexical-binding: t; -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:
;;
;; The main journal keeps compact rows.  A tap on a row opens this
;; transient read-only buffer and reads the full raw records from the
;; durable JSONL journal by id.  The journal file remains the source of
;; truth; the main UI never keeps every tool result in its live buffer.
;;
;; The unfold of a row reads in the order the person needs (the word
;; of 2027-01-01): the tool and, for a bash call, the command first
;; -- the heading above can scroll off, so the words that name the
;; call ride with the body -- then the service keys in human words
;; (the wait limit, the working directory, the idle reset), the
;; measured exit and size, and the output last.

;;; Code:

(require 'cl-lib)
(require 'json)
(require 'pp)
(require 'subr-x)
(require 'yeah-i18n)
(require 'yeah-secrets)
(require 'yeah-touch)

(declare-function yeah-journal--diffify "yeah-journal" (text))
(declare-function yeah-journal-current-session "yeah-journal" ())
(defvar yeah-journal--last-details-block)
(declare-function yeah-product-session-root "yeah-product" (project-root))
(declare-function yeah-control-session "yeah-control" (control))
(declare-function yeah-session-records "yeah-session" (session))

(defgroup yeah-journal-details nil
  "The details of one journal block: the row in place, the page below."
  :group 'yeah)

(defcustom yeah-journal-details-inline-max-chars 2000
  "Maximum characters of a result the unfolded row shows.
A longer result keeps its head and its tail with a note between
them; the record of the session keeps the whole, and the record
page reads it whole."
  :type 'integer
  :group 'yeah-journal-details)

(defvar-local yeah-journal-details--block nil
  "The compact journal block this details buffer describes.")

(defvar yeah-journal-details--records-cache nil
  "The records the unfolded rows already read, newest first.
Every entry is ((PATH IDS) MTIME RECORDS): a live run rewrites the
file, so an entry that carries another modification time reads
again, and a row that renders again without a new record reads no
file at all.")

(defvar yeah-journal-details--id-separator
  ","
  "Separator used in details buffer names.")

(defun yeah-journal-details--mask (value)
  "Return VALUE with known provider secrets masked."
  (if (fboundp 'yeah-secrets--mask-value)
      (yeah-secrets--mask-value value)
    value))

(defun yeah-journal-details--pretty (value)
  "Return VALUE as printable text with secrets masked."
  (let ((print-length nil)
        (print-level nil)
        (print-circle t))
    (pp-to-string (yeah-journal-details--mask value))))

(defun yeah-journal-details--data-home ()
  "Return the durable data home visible to this buffer."
  (or (and (boundp 'yeah-service-ui--data-home)
           (stringp yeah-service-ui--data-home)
           (not (string-empty-p yeah-service-ui--data-home))
           yeah-service-ui--data-home)
      (and (boundp 'yeah-data-home)
           (stringp yeah-data-home)
           yeah-data-home)
      (expand-file-name
       "yeah/"
       (or (getenv "XDG_DATA_HOME")
           (expand-file-name ".local/share/" (getenv "HOME"))))))

(defun yeah-journal-details--session-path ()
  "Return the durable JSONL path of the current journal, or nil."
  (let* ((session (and (fboundp 'yeah-journal-current-session)
                       (condition-case nil
                           (yeah-journal-current-session)
                         (error nil))))
         (root (or (and (boundp 'yeah-service-ui--root)
                        yeah-service-ui--root)
                   (and (boundp 'yeah-product--root)
                        yeah-product--root)
                   (plist-get session :project)))
         (id (or (and (boundp 'yeah-service-ui--session-id)
                      yeah-service-ui--session-id)
                 (plist-get session :id)))
         (data-home (yeah-journal-details--data-home)))
    (when (and root id)
      (let* ((root (file-truename root))
             (root (if (fboundp 'yeah-product-session-root)
                       (yeah-product-session-root root)
                     (let ((hash (secure-hash
                                  'sha256
                                  (encode-coding-string root 'utf-8))))
                       (expand-file-name
                        (format "projects/%s/" hash) data-home))))
             (file (expand-file-name
                    (concat id ".jsonl")
                    (expand-file-name "sessions" root))))
        (if (file-exists-p file)
            file
          (let ((matches
                 (file-expand-wildcards
                  (expand-file-name
                   (format "projects/*/sessions/%s.jsonl" id)
                   data-home))))
            (when matches
              (car (sort matches
                         (lambda (a b)
                           (time-less-p
                            (file-attribute-modification-time
                             (file-attributes b))
                            (file-attribute-modification-time
                             (file-attributes a)))))))))))))

(defun yeah-journal-details--ids (block)
  "Return the nonempty record ids named by BLOCK."
  (delq nil
        (delete-dups
         (mapcar (lambda (value)
                   (and value (format "%s" value)))
                 (list (plist-get block :id)
                       (plist-get block :event-id)
                       (plist-get block :request-id)
                       (plist-get block :tool-call-id))))))

(defun yeah-journal-details--record-matches-p (record ids)
  "Return non-nil when RECORD names one of IDS."
  (let ((values (list (plist-get record :id)
                      (plist-get record :journal_id)
                      (plist-get record :tool_call_id)
                      (plist-get record :tool-call-id)
                      (plist-get record :request_event_id)
                      (plist-get record :request-event-id)
                      (plist-get record :parent_event_id)
                      (plist-get record :parent-event-id)
                      (plist-get record :decision_id)
                      (plist-get record :decision-id))))
    (cl-some (lambda (value)
               (and value (member (format "%s" value) ids)))
             values)))

(defun yeah-journal-details--read-file (path ids)
  "Read matching raw records from JSONL PATH for IDS."
  (when (and (stringp path) (file-readable-p path))
    (let ((needles (mapcar (lambda (id) (json-encode id)) ids))
          (records nil))
      (with-temp-buffer
        (insert-file-contents path)
        (goto-char (point-min))
        (while (not (eobp))
          (let ((line (buffer-substring-no-properties
                       (line-beginning-position) (line-end-position))))
            (when (and (not (string-empty-p line))
                       (cl-some (lambda (needle)
                                  (string-search needle line))
                                needles))
              (condition-case nil
                  (let ((record (json-parse-string
                                 line
                                 :object-type 'plist
                                 :array-type 'list
                                 :null-object nil
                                 :false-object :false)))
                    (when (and (listp record)
                               (plist-get record :type)
                               (yeah-journal-details--record-matches-p
                                record ids))
                      (push record records)))
                (error nil))))
          (forward-line 1)))
      (nreverse records))))

(defun yeah-journal-details--memory-records (ids)
  "Return matching records from the live service or attached session."
  (let ((records
         (or (and (boundp 'yeah-service-ui--records)
                  yeah-service-ui--records)
             (and (boundp 'yeah-product--control)
                  yeah-product--control
                  (fboundp 'yeah-control-session)
                  (let ((session (yeah-control-session
                                  yeah-product--control)))
                    (and session
                         (fboundp 'yeah-session-records)
                         (yeah-session-records session)))))))
    (cl-remove-if-not
     (lambda (record)
       (yeah-journal-details--record-matches-p record ids))
     records)))

(defun yeah-journal-details--records (block)
  "Return the raw records that describe BLOCK.
The durable JSONL is preferred; the live local projection is the
fallback before the file has flushed."
  (let* ((ids (yeah-journal-details--ids block))
         (path (yeah-journal-details--session-path))
         (file-records (and path (yeah-journal-details--read-file path ids))))
    (or (and file-records
             (sort file-records
                   (lambda (a b)
                     (string< (format "%s" (plist-get a :timestamp))
                              (format "%s" (plist-get b :timestamp))))))
        (yeah-journal-details--memory-records ids))))

(defun yeah-journal-details--cached-records (block)
  "Return the raw records of BLOCK, reading the durable journal once.
A row that renders again without a new record reads no file at all:
the unfold asks for the records, the render of a live tick does not."
  (let* ((path (yeah-journal-details--session-path))
         (ids (yeah-journal-details--ids block))
         (mtime (and path (file-exists-p path)
                     (file-attribute-modification-time
                      (file-attributes path))))
         (key (list path ids))
         (hit (assoc key yeah-journal-details--records-cache #'equal)))
    (if (and hit (equal (cadr hit) mtime))
        (cddr hit)
      (let ((records (yeah-journal-details--records block)))
        (setq yeah-journal-details--records-cache
              (seq-take
               ;; The tail of the entry is the records themselves:
               ;; the cache answers `(cddr hit)' as the record list.
               (cons (append (list key mtime) records)
                     (assoc-delete-all key
                                       yeah-journal-details--records-cache
                                       #'equal))
               8))
        records))))

(defun yeah-journal-details--label (text)
  "Return TEXT as the dimmed label of an unfolded line."
  (propertize (format "%s" text) 'face 'yeah-faces-metadata))

(defun yeah-journal-details--arg-label (key)
  "Return the human words of an argument KEY.
The service keys of a call speak in the person's words -- the
wait limit, the working directory, the idle reset -- and every
other key keeps its raw name (the word of 2027-01-01)."
  (let ((name (string-remove-prefix ":" (format "%s" key))))
    (cond ((string-equal name "timeout") "wait limit")
          ((string-equal name "directory") "working directory")
          ((string-equal name "idle") "idle reset")
          (t name))))

(defun yeah-journal-details--value (value)
  "Return VALUE as the readable text of an unfolded argument.
The text wears the face of output, the face the body of a call
reads in, and a display that cannot carry it keeps the words."
  (let ((text (format "%s" (if (consp value)
                               (yeah-journal-details--pretty value)
                             value))))
    (propertize text 'face 'yeah-faces-output)))

(defun yeah-journal-details--meta (text)
  "Return TEXT as the dimmed measured line of an unfolded row."
  (propertize (concat "· " (format "%s" text))
              'face 'yeah-faces-metadata))

(defun yeah-journal-details--body (result)
  "Return the display body of RESULT within the inline bound.
The body paints as the output of a call: the base face of output,
the block behind it, and the colors of a diff where the record
carries one."
  (let* ((bound yeah-journal-details-inline-max-chars)
         (text
          (if (or (<= bound 0) (<= (length result) bound))
              result
            (let* ((head (max 1 (* 3 (/ bound 4))))
                   (tail (max 0 (- bound head)))
                   (elided (- (length result) head tail)))
              (concat (substring result 0 head)
                      (format "\n... %d characters elided here; the record page keeps the whole"
                              elided)
                      (and (> tail 0)
                           (substring result (- (length result) tail))))))))
    (setq text (yeah-journal--diffify text))
    (add-face-text-property 0 (length text) 'yeah-faces-output t text)
    (add-face-text-property 0 (length text) 'yeah-faces-block t text)
    text))

(defun yeah-journal-details-inline (block &optional prefix)
  "Return the unfolded information of BLOCK as display text.
The tool name and, for a bash call, the command read first -- the
heading above can scroll off, so the words that name the call
ride with the body -- then the arguments one per line, a value in
the face of output and the service keys in human words (the wait
limit, the working directory, the idle reset); the measured exit
and the size of the result follow, and the body of the result
within `yeah-journal-details-inline-max-chars' comes last.  The
answer begins with a newline and indents itself by PREFIX.
Information, not the structure the raw page shows -- the walk of
2026-12-31; the order is the owner's word of 2027-01-01."
  (unless (listp block)
    (user-error "No journal block to unfold"))
  (let* ((prefix (or prefix "   "))
         (records (yeah-journal-details--cached-records block))
         (request (cl-find-if
                   (lambda (record)
                     (equal (plist-get record :type) "tool-request"))
                   records))
         (end (cl-find-if
               (lambda (record)
                 (equal (plist-get record :type) "tool-end"))
               records))
         (args (and request
                    (or (plist-get request :named_args)
                        (plist-get request :args))))
         (result (and end (plist-get end :payload)))
         (tool (plist-get request :tool))
         (command (and (listp args) (plist-get args :command)))
         (text ""))
    (if (not records)
        ;; The record has not reached the durable journal yet: the
        ;; unfold says so instead of showing nothing at all.
        (concat "\n"
                (yeah-journal-details--meta
                 "the record has not reached the journal file yet"))
      (when (or args result (plist-get block :exit-code)
                (plist-get block :result-chars))
      (with-temp-buffer
        (insert "\n")
        ;; The tool and the command first: the person must know what
        ;; ran before any argument or byte of output reads.
        (when tool
          (insert (yeah-journal-details--label "tool:") " "
                  (yeah-journal-details--value tool) "\n"))
        (when command
          (insert (yeah-journal-details--label "command:") " "
                  (yeah-journal-details--value command) "\n"))
        (cond
         ((and (listp args) (keywordp (car args)))
          (cl-loop for (key value) on args by #'cddr
                   unless (and command (eq key :command))
                   do (insert (yeah-journal-details--label
                               (concat (yeah-journal-details--arg-label key) ":"))
                              " "
                              (yeah-journal-details--value value)
                              "\n")))
         (args
          (insert (yeah-journal-details--label "arguments") " "
                  (yeah-journal-details--value args) "\n")))
        (let ((exit (and (plist-get block :exit-code)
                         (format "exit %s" (plist-get block :exit-code))))
              (size (and (plist-get block :result-chars)
                         (format "output %s chars%s"
                                 (plist-get block :result-chars)
                                 (if (plist-get block :result-lines)
                                     (format ", %s lines"
                                             (plist-get block :result-lines))
                                   "")))))
          (when (or exit size)
            (insert (yeah-journal-details--meta
                     (string-join (delq nil (list exit size)) " · "))
                    "\n")))
        (when (and (stringp result) (not (string-empty-p result)))
          (insert (yeah-journal-details--body result)))
        (setq text (buffer-string)))
      (when (string-empty-p (string-trim text))
        (setq text
              (concat "\n"
                      (yeah-journal-details--meta
                       "the record has not reached the journal file yet"))))
      (propertize text 'line-prefix prefix 'wrap-prefix prefix)))))

(defun yeah-journal-details--block-summary (block records)
  "Return a readable summary of BLOCK and RECORDS."
  (let* ((tool (or (plist-get block :summary)
                   (plist-get block :tool)
                   (plist-get block :name)
                   "Journal block"))
         (state (or (plist-get block :state) "unknown"))
         (duration (plist-get block :duration-ms))
         (exit (plist-get block :exit-code))
         (result-chars (plist-get block :result-chars))
         (result-lines (plist-get block :result-lines)))
    (concat
     (format "Tool: %s\nState: %s\n" tool state)
     (when duration
       (format "Duration: %s ms\n" duration))
     (when exit
       (format "Exit code: %s\n" exit))
     (when result-chars
       (format "Result: %s chars, %s lines\n"
               result-chars (or result-lines "?")))
     (format "Records: %d\n" (length records)))))

(defun yeah-journal-details--render (block records)
  "Insert BLOCK and its raw RECORDS into the current buffer."
  (let ((inhibit-read-only t))
    (erase-buffer)
    (insert (propertize "Journal details\n\n"
                        'face '(:height 1.5 :weight bold)
                        'read-only t))
    (insert (yeah-journal-details--block-summary block records))
    (if (null records)
        (insert "\nThe full raw record was not found in the durable journal.\n")
      (dolist (record records)
        (insert "\n"
                (propertize (format "%s\n"
                                    (or (plist-get record :type)
                                        "record"))
                            'face '(:weight bold)
                            'read-only t)
                (yeah-journal-details--pretty record)
                "\n")))
    (goto-char (point-min))))

(defun yeah-journal-details-copy ()
  "Copy the visible details text to the kill ring."
  (interactive)
  (let ((text (buffer-substring-no-properties (point-min) (point-max))))
    (kill-new text)
    (message "Copied journal details")))

(defvar yeah-journal-details-mode-map
  (let ((map (copy-keymap special-mode-map)))
    (define-key map "q" #'yeah-journal-details-close)
    (define-key map "c" #'yeah-journal-details-copy)
    map)
  "Keymap of the journal details buffer.")

(define-derived-mode yeah-journal-details-mode special-mode
  "Yeah-Details"
  "Read-only details of one journal block."
  (setq-local truncate-lines nil)
  (when (fboundp 'visual-line-mode)
    (visual-line-mode 1)))

(defun yeah-journal-details--buffer-name (block)
  "Return a short buffer name for BLOCK."
  (let ((id (or (plist-get block :id)
                (plist-get block :tool)
                "block")))
    (format "*Yeah details: %s*"
            (truncate-string-to-width (format "%s" id) 32 nil nil "…"))))

(defun yeah-journal-details-open (block)
  "Open a read-only details buffer for BLOCK in a window of its own.
The page shows below the journal in a bottom side window: the journal
keeps its window, its buffer and its place, and a page that a tap
opened never replaces the screen it came from (the request of
2026-12-31)."
  (unless (listp block)
    (user-error "No journal block to describe"))
  (let* ((records (yeah-journal-details--cached-records block))
         (buffer (get-buffer-create
                 (yeah-journal-details--buffer-name block)))
         (origin (and (derived-mode-p 'yeah-journal-mode)
                      (selected-window))))
    (with-current-buffer buffer
      (yeah-journal-details-mode)
      (setq-local yeah-journal-details--block block)
      (setq-local header-line-format
                  (concat
                   (propertize (format "Yeah details: %s"
                                       (or (plist-get block :tool)
                                           (plist-get block :id)
                                           "block"))
                               'face 'mode-line-emphasis)
                   (when (fboundp 'yeah-touch--close-button)
                     (yeah-touch--close-button
                      #'yeah-journal-details-close nil 5))))
      (yeah-journal-details--render block records)
      (setq buffer-read-only t))
    (if (bound-and-true-p yeah-layout-compact-mode)
        ;; The compact road: the record page is the one sheet, above
        ;; the dock, as wide as the frame.
        (yeah-layout-show-sheet buffer)
      (display-buffer
       buffer
       '(display-buffer-in-side-window
         (side . bottom) (slot . 1) (window-height . 0.45))))
    ;; The page is a peek: the run goes on where the person reads it.
    (when (window-live-p origin)
      (select-window origin))
    buffer))

(defun yeah-journal-details-close ()
  "Close the record page.
On a window of the compact sheet the close is the sheet's own road
(the band is deleted, a page that the sheet took comes back), and
the page's buffer dies with it; otherwise it is quit-window, as
before."
  (interactive)
  (let* ((window (selected-window))
         (sheet (window-parameter window 'yeah-layout-sheet))
         (buffer (window-buffer window)))
    (if sheet
        (progn
          (yeah-layout-hide-sheet)
          (when (buffer-live-p buffer)
            (kill-buffer buffer)))
      (quit-window))))

(defun yeah-journal-details-open-at-point ()
  "Open the raw record page of the journal row at point.
The row the finger tapped keeps the point, so the header's record
button answers for it; without a row at point the row the person
unfolded last answers.  Nothing here replaces the journal: the page
opens in a window of its own."
  (interactive)
  (let ((block (or (get-text-property (point) 'yeah-journal-block)
                   (and (listp yeah-journal--last-details-block)
                        yeah-journal--last-details-block))))
    (unless (listp block)
      (user-error "No journal block here"))
    (yeah-journal-details-open block)))

(provide 'yeah-journal-details)
;;; yeah-journal-details.el ends here
