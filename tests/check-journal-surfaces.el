;;; check-journal-surfaces.el --- the journal of the phone carries the surfaces of the kernel -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The journal of the payload is a fork: it owns the Android drift of
;; the journal of the kernel, and the projection owns nothing of it.
;; The kernel of 2026-12-26 (the waves i260-i263 of the parent) gave
;; the journal the copy of a section (`w'), the addresses that open
;; and the word of the lines below; a fork that does not carry them is
;; a second journal, and the phone reads another conversation than the
;; desktop.  This check holds the fork to its kernel and to its
;; drift:
;;
;; - `w' copies the words of a section alone, and a message that
;;   begins with a Markdown bullet keeps its first line;
;; - an address of the chat view wears the one road of a pressed thing
;;   -- RET, the finger (`mouse-1'), the stylus (`mouse-3') and the
;;   guarded drag -- and opens with `browse-url'; the journal view
;;   wears no road;
;; - the mode line counts the lines below the reading place;
;; - on the Android build the rule that separates the turns stays
;;   ASCII, the markers stay stars and the count reads in words: the
;;   build is never trusted with a glyph it draws as a box.
;;
;; Exit codes: 0 -- every invariant holds; 1 -- something does not.

;;; Code:

(require 'cl-lib)
(require 'yeah-journal)
(require 'yeah-ui)
(require 'yeah-faces)

(defvar yeah-check-journal--failures nil)

(defun yeah-check-journal--note (what ok)
  "Note a failure unless OK is non-nil."
  (unless ok
    (push what yeah-check-journal--failures)))

(defun yeah-check-journal--view ()
  "Return a view of two turns, a call, a bullet and an address."
  (yeah-ui-view
   (list (list :type "user-message" :id 1 :payload "first")
         (list :type "tool-request" :id 2 :tool "read"
               :args "(\"/tmp/example\")" :tool_call_id "call-1")
         (list :type "tool-end" :id 3 :tool "read" :ok t :payload "ok"
               :tool_call_id "call-1")
         (list :type "assistant-message" :id 4
               :payload "see https://example.org/x). now")
         (list :type "user-message" :id 5 :payload "* buy milk\n* walk"))))

(defun yeah-check-journal--open ()
  "Open a journal of the view in a buffer of its own and return it."
  (let* ((buffer (get-buffer-create "*Yeah check journal*"))
         (journal (yeah-journal--make :buffer buffer :driver nil)))
    (with-current-buffer buffer
      (yeah-journal-mode)
      (let ((inhibit-read-only t))
        (erase-buffer))
      ;; the buffer names its journal the way `yeah-journal-open' does
      (setq yeah-journal--current journal)
      (yeah-journal-full-render journal (yeah-check-journal--view)))
    buffer))

(defun yeah-check-journal--kill-ring-after (command)
  "Run COMMAND in the current buffer; return what it put in the kill ring."
  (let ((kill-ring nil)
        (kill-ring-yank-pointer nil)
        (inhibit-message t))
    (funcall command)
    (car kill-ring)))

(defun yeah-check-journal--part-at (text)
  "Put point on the keymap of the address TEXT in the current buffer."
  (goto-char (point-min))
  (search-forward text)
  (get-text-property (1- (point)) 'keymap))

;; the copy: the words alone, the bullet kept
(let* ((buffer (yeah-check-journal--open))
       (inhibit-read-only t))
  (with-current-buffer buffer
    (yeah-check-journal--note
     "w is not the key of the copy in the journal of the phone"
     (eq (lookup-key yeah-journal-mode-map (kbd "w"))
         #'yeah-journal-copy-at-point))
    (goto-char (point-min))
    (search-forward "walk")
    (yeah-check-journal--note
     "a message that begins with a bullet loses its first line in the copy"
     (equal "* buy milk\n* walk"
            (yeah-check-journal--kill-ring-after
             #'yeah-journal-copy-at-point)))
    (goto-char (point-min))
    ;; The compact chat omits tool bodies; the audit view is the surface
    ;; that still exposes the Arguments block for the copy road.
    (yeah-journal-toggle-view)
    (search-forward "Arguments")
    (let ((call (yeah-check-journal--kill-ring-after
                 #'yeah-journal-copy-at-point)))
      (yeah-check-journal--note
       "a call inside an activity does not copy its arguments and result alone"
       (and (string-prefix-p "   Arguments:" call)
            (not (string-match-p "\\*\\*" call))))))
  (kill-buffer buffer))

;; the address: the one road in the chat view, no road in the audit
(let* ((buffer (yeah-check-journal--open))
       (opened nil)
       (inhibit-read-only t))
  (cl-letf (((symbol-function 'browse-url)
             (lambda (url &rest _) (push url opened))))
    (with-current-buffer buffer
      (let ((map (yeah-check-journal--part-at "https://example.org/x")))
        (yeah-check-journal--note "the address of a chat wears no keymap" map)
        (dolist (key (list "\r" [mouse-1] [mouse-3] [drag-mouse-1]
                           [drag-mouse-3]))
          (yeah-check-journal--note
           (format "the address does not answer %s" (key-description key))
           (and map (lookup-key map key))))
        (when map
          (funcall (lookup-key map [mouse-3]))
          (funcall (lookup-key map [drag-mouse-3])
                   (list 'drag-mouse-3
                         (list (selected-window)
                               (save-excursion
                                 (goto-char (point-min))
                                 (search-forward "https://example.org/x")
                                 (1- (point)))))))
        (yeah-check-journal--note
         "the address opens with the bracket and the dot of the sentence"
         (equal (make-list 2 "https://example.org/x") opened)))
      ;; the journal view is the audit and wears no road
      (yeah-journal-toggle-view)
      (yeah-check-journal--note
       "the journal view wears a road on an address"
       (not (yeah-check-journal--part-at "https://example.org/x")))))
  (kill-buffer buffer))

;; the word of the lines below
(let* ((buffer (yeah-check-journal--open))
       (inhibit-read-only t))
  (with-current-buffer buffer
    (goto-char (point-min))
    (search-forward "first")
    (yeah-check-journal--note
     "the journal does not count the lines below the reading place"
     (and (integerp (yeah-journal--below-count))
          (> (yeah-journal--below-count) 0)))
    (goto-char (point-max))
    (yeah-check-journal--note
     "the journal counts lines below the end of the transcript"
     (not (yeah-journal--below-count)))
    (yeah-check-journal--note
     "the word of the lines below has no switch in the presentation"
     (boundp 'yeah-presentation-below)))
  (kill-buffer buffer))

;; the Android build: the drift stays, and no glyph is trusted
(let* ((real-featurep (symbol-function 'featurep))
       (buffer nil)
       (inhibit-read-only t))
  (cl-letf (((symbol-function 'featurep)
             (lambda (feature &rest _)
               (or (eq feature 'android)
                   (funcall real-featurep feature)))))
    (setq buffer (yeah-check-journal--open))
    (with-current-buffer buffer
      (let ((text (buffer-substring-no-properties (point-min)
                                                  (point-max))))
        (yeah-check-journal--note
         "on the Android build the rule between the turns is not ASCII"
         (and (string-match-p "^-\\{10,\\}$" text)
              (not (string-match-p "─" text))))
        (yeah-check-journal--note
         "on the Android build a star of the outline wears a display marker"
         (not (text-property-any (point-min) (point-max) 'display t)))
        (yeah-check-journal--note
         "on the Android build the arrow of the lines below is trusted"
         (not (string-match-p "↓" text))))))
  (when buffer (kill-buffer buffer)))

(if yeah-check-journal--failures
    (progn
      (dolist (failure (nreverse yeah-check-journal--failures))
        (message "journal surfaces FAIL: %s" failure))
      (kill-emacs 1))
  (message "journal surfaces: every invariant holds")
  (kill-emacs 0))

;;; check-journal-surfaces.el ends here
