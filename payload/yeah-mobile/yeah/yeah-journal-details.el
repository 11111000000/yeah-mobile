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

;;; Code:

(require 'cl-lib)
(require 'json)
(require 'pp)
(require 'subr-x)
(require 'yeah-i18n)
(require 'yeah-secrets)
(require 'yeah-touch)

(declare-function yeah-journal-current-session "yeah-journal" ())
(declare-function yeah-product-session-root "yeah-product" (project-root))
(declare-function yeah-control-session "yeah-control" (control))
(declare-function yeah-session-records "yeah-session" (session))

(defvar-local yeah-journal-details--block nil
  "The compact journal block this details buffer describes.")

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
    (define-key map "q" #'quit-window)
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
  "Open a read-only details buffer for BLOCK."
  (unless (listp block)
    (user-error "No journal block to describe"))
  (let* ((records (yeah-journal-details--records block))
         (buffer (get-buffer-create
                  (yeah-journal-details--buffer-name block))))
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
                     (yeah-touch--close-button #'quit-window nil 5))))
      (yeah-journal-details--render block records)
      (setq buffer-read-only t))
    (switch-to-buffer buffer)
    buffer))

(provide 'yeah-journal-details)
;;; yeah-journal-details.el ends here
