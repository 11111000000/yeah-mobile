;;; check-actions.el --- semantic icons of the mobile action buttons -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:
;;
;; The owner walk of 2026-12-30 saw the journal's first marks and some
;; buttons dressed in the wrong glyph.  The mobile action registry is
;; the one place that maps a button's semantic action to a codicon; this
;; check holds that every action resolves, that a ready display keeps the
;; icon's own NerdFont face after the button stage is added, and that a
;; compact header keeps the icon alone with the word in its tooltip.

;;; Code:

(require 'cl-lib)
(require 'nerd-icons)
(require 'yeah-actions)
(require 'yeah-faces)
(require 'yeah-look)
(require 'yeah-touch)
(require 'yeah-splash)

(defvar check-actions--failures nil)

(defun check-actions--note (ok what)
  (unless ok
    (setq check-actions--failures (cons what check-actions--failures))
    (message "FAIL %s" what)))

(defun check-actions--pua-p (string)
  (and (stringp string)
       (> (length string) 0)
       (let ((c (aref string 0)))
         (and (>= c #xe000) (<= c #xf8ff)))))

(defun check-actions--has-pua-p (string)
  (and (stringp string)
       (cl-some (lambda (c) (and (>= c #xe000) (<= c #xf8ff)))
                (string-to-list string))))

(defun check-actions--family-p (face)
  "Return non-nil when FACE, or a face in it, names the icon family."
  (cond
   ((and (consp face) (keywordp (car face)))
    (equal (plist-get face :family) "Symbols Nerd Font Mono"))
   ((listp face)
    (cl-some #'check-actions--family-p face))
   (t nil)))

(defun check-actions--inverse-video-p (face)
  "Return non-nil when FACE, or a face in it, carries an inverted stage."
  (cond
   ((eq face 'yeah-faces-press) t)
   ((and (consp face) (keywordp (car face)))
    (or (eq (plist-get face :inverse-video) t)
        (let ((inherit (plist-get face :inherit)))
          (and inherit (check-actions--inverse-video-p inherit)))))
   ((listp face)
    (cl-some #'check-actions--inverse-video-p face))
   (t nil)))

(defun check-actions--unpainted-p (face)
  "Return non-nil when FACE leaves its foreground and background to the button."
  (and (consp face)
       (keywordp (car face))
       (null (plist-get face :foreground))
       (null (plist-get face :background))
       (not (check-actions--inverse-video-p face))))

(defun check-actions--font-ranges (file)
  "Return the codepoint ranges FILE carries, or nil when unreadable."
  (when (and file (file-readable-p file) (executable-find "fc-query"))
    (let ((charset
           (with-temp-buffer
             (call-process "fc-query" nil t nil "--format=%{charset}\\n" file)
             (buffer-string))))
      (delq nil
            (mapcar
             (lambda (part)
               (when (string-match
                      "\\`\\([0-9a-fA-F]+\\)\\(?:-\\([0-9a-fA-F]+\\)\\)?\\'"
                      part)
                 (let ((low (string-to-number (match-string 1 part) 16))
                       (high (if (match-string 2 part)
                                 (string-to-number (match-string 2 part) 16)
                               (string-to-number (match-string 1 part) 16))))
                   (cons low high))))
             (split-string charset "[ \t\n\r]+" t))))))

(cl-letf (((symbol-function 'display-multi-font-p) (lambda () t))
          ((symbol-function 'char-displayable-p) (lambda (&rest _) t))
          ((symbol-function 'yeah-faces--android-build-p) (lambda () nil)))
  (dolist (pair yeah-actions--icons)
    (let ((action (car pair)))
      (check-actions--note
       (check-actions--pua-p (yeah-actions-icon action))
       (format "the action %s has no icon glyph" action))
      (let* ((icon (yeah-actions-icon action))
             (face (and icon (get-text-property 0 'face icon))))
        (check-actions--note
         (and face (check-actions--family-p face))
         (format "the %s action lost the bundled family" action))
        (check-actions--note
         (and face (check-actions--unpainted-p face))
         (format "the %s action paints its own foreground or background"
                 action))
        (check-actions--note
         (and face (not (check-actions--inverse-video-p face)))
         (format "the %s action icon carries an inverted stage" action)))))
  (let ((ranges (check-actions--font-ranges
                 (expand-file-name "branding/fonts/NFM.ttf"
                                   default-directory))))
    (when ranges
      (dolist (pair yeah-actions--icons)
        (let* ((action (car pair))
               (glyph (yeah-actions-icon action))
               (cp (and (stringp glyph) (> (length glyph) 0)
                        (aref glyph 0))))
          (check-actions--note
           (and cp (cl-some (lambda (range)
                              (and (<= (car range) cp) (<= cp (cdr range))))
                            ranges))
           (format "the %s action glyph U+%X is not in NFM.ttf"
                   action (or cp 0))))))
    ;; The kernel's `reasoning' kind names a codicon newer than the
    ;; shipped font; the mobile look layer maps it to a shipped glyph.
    (when ranges
      (unwind-protect
          (progn
            (yeah-look-enable)
            (dolist (entry yeah-faces--kind-specs)
              (when-let ((icon-name (plist-get (cdr entry) :icon)))
                (let* ((glyph (yeah-faces-icon (car entry)
                                               'yeah-faces-metadata))
                       (cp (and (stringp glyph) (> (length glyph) 0)
                                (aref glyph 0))))
                  (check-actions--note
                   (and cp (cl-some (lambda (range)
                                      (and (<= (car range) cp)
                                           (<= cp (cdr range))))
                                    ranges))
                   (format "the kernel icon %s for %s is not in NFM.ttf"
                           icon-name (car entry))))))
        (yeah-look-disable)))))
  ;; The compact form is an icon with the readable label in help-echo;
  ;; the normal form keeps both icon and word.
  (let* ((full (yeah-actions-label 'refresh "Refresh" 'yeah-actions-icon nil))
         (compact (yeah-actions-label 'refresh "Refresh" 'yeah-actions-icon t)))
    (check-actions--note
     (and (string-search "Refresh" full)
          (check-actions--pua-p full))
     "the normal action label lost its icon or word")
    (check-actions--note
     (and (check-actions--pua-p compact)
          (not (string-search "Refresh" compact))
          (equal (get-text-property 0 'help-echo compact) "Refresh"))
     "the compact action label did not keep the icon and the tooltip"))
  ;; The header stage appends its face instead of replacing the icon's
  ;; NerdFont family.
  (let* ((button (yeah-touch--header-action-button
                  'refresh "Refresh" #'ignore nil t))
         (at (and button (string-search
                         (yeah-actions-icon 'refresh) button)))
         (face (and at (get-text-property at 'face button))))
    (check-actions--note
     (and at (check-actions--family-p face))
     "the header button replaced the icon's bundled family")
    (check-actions--note
     (and at (not (check-actions--inverse-video-p face)))
     "the header button kept an inverted icon stage")
    (check-actions--note
     (and at (not (string-search "Refresh" button)))
     "the compact header button kept the word"))
  ;; Splash buttons use the same registry rather than a second glyph
  ;; table.  The semantic icon is visible where the display can draw it
  ;; and disappears cleanly with the fontless fallback.
  (let ((label (yeah-splash--decorate-label "  Save  " 'save)))
    (check-actions--note
     (and (check-actions--has-pua-p label)
          (string-search "Save" label))
     "the splash action button lost its semantic icon or word")))

(if check-actions--failures
    (kill-emacs 1)
  (message "actions: every mobile action resolves to its semantic icon")
  (kill-emacs 0))

;;; check-actions.el ends here
