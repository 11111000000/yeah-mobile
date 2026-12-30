;;; yeah-secrets.el --- the mobile door in front of provider secrets -*- lexical-binding: t; -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.
;;
;; The provider key lives in settings.el on the phone.  The model must
;; never see it in a journal, a tool result, or a directory walk: this
;; module refuses the read/grep/edit road to the settings and secret
;; files, hides them from discovery, and masks every known key at the
;; one result boundary where a tool output reaches the model.  The
;; mask is a safety net for a bash command that prints the file; the
;; path guard is the primary refusal.

;;; Code:

(require 'cl-lib)
(require 'yeah-files)
(require 'yeah-mask)
(require 'yeah-result)

(defvar gptel-api-key nil
  "Active provider key, when the model package is loaded.")
(defvar yeah-mobile-provider-keys nil
  "Provider-id to key map written by the provider wizard.")

(defconst yeah-secrets--file-names
  '("settings.el" "settings.secrets.el" "secrets.el")
  "File names the agent may not read or search.

settings.el carries the provider key; the other names are reserved
for a future separate secret store.  A backup or broken copy keeps
the same stem and is refused too.")

(defun yeah-secrets--sensitive-path-p (path)
  "Return non-nil when PATH names a provider-secret file."
  (and (stringp path)
       (let* ((absolute (expand-file-name path))
              (name (file-name-nondirectory absolute)))
         (or (member name yeah-secrets--file-names)
             (string-prefix-p "settings.el." name)
             (string-prefix-p "settings.secrets.el." name)))))

(defun yeah-secrets--known-keys ()
  "Return the active and remembered provider keys as strings."
  (let ((keys nil))
    (when (and (boundp 'gptel-api-key)
               (stringp gptel-api-key)
               (not (string-empty-p gptel-api-key)))
      (push gptel-api-key keys))
    (when (and (boundp 'yeah-mobile-provider-keys)
               (listp yeah-mobile-provider-keys))
      (dolist (pair yeah-mobile-provider-keys)
        (let ((key (cdr pair)))
          (when (and (stringp key)
                     (not (string-empty-p key))
                     (>= (length key) 4))
            (push key keys)))))
    (delete-dups keys)))

(defun yeah-secrets--mask-text (text)
  "Return TEXT with named and remembered secrets masked."
  (if (not (stringp text))
      text
    (let ((masked (yeah-mask-text text)))
      ;; A provider key may not begin with sk-; the exact strings that
      ;; this process knows are masked as well.  Longer secrets first
      ;; so a shorter key cannot leave a tail of a longer one.
      (dolist (key (sort (copy-sequence (yeah-secrets--known-keys))
                         (lambda (a b) (> (length a) (length b)))))
        (setq masked
              (replace-regexp-in-string
               (regexp-quote key) yeah-mask--replacement masked t t)))
      masked)))

(defun yeah-secrets--mask-value (value)
  "Return VALUE with every string secret masked."
  (cond
   ((stringp value) (yeah-secrets--mask-text value))
   ((consp value) (mapcar #'yeah-secrets--mask-value value))
   ((vectorp value) (vconcat (mapcar #'yeah-secrets--mask-value value)))
   (t value)))

(defun yeah-secrets--refuse (path)
  "Signal a readable refusal when PATH names a secret file."
  (when (yeah-secrets--sensitive-path-p path)
    (user-error
     "this file is protected: it may contain API keys; use the settings screen instead")))

(defun yeah-secrets--canonical-file-advice (original path)
  "Refuse a secret PATH before ORIGINAL canonicalizes it."
  (yeah-secrets--refuse path)
  (let ((canonical (funcall original path)))
    ;; A symlink with an innocent name must not turn into settings.el
    ;; after the first check.
    (yeah-secrets--refuse canonical)
    canonical))

(defun yeah-secrets--discover-advice (original directory)
  "Return ORIGINAL's discovery of DIRECTORY without secret files."
  (let ((result (funcall original directory)))
    (if (listp result)
        (plist-put result :files
                   (cl-remove-if #'yeah-secrets--sensitive-path-p
                                 (plist-get result :files)))
      result)))

(defun yeah-secrets--grep-file-advice (original file pattern on-match)
  "Skip a secret FILE before ORIGINAL searches it."
  (unless (yeah-secrets--sensitive-path-p file)
    (funcall original file pattern on-match)))

(defun yeah-secrets--grep-advice (original pattern &optional directory limit)
  "Refuse a direct grep of a secret DIRECTORY/file, then call ORIGINAL."
  (if (and (stringp directory) (yeah-secrets--sensitive-path-p directory))
      (yeah-result-error
       "yeah-files grep: this file is protected: it may contain API keys; use the settings screen instead")
    (funcall original pattern directory limit)))

(defun yeah-secrets--result-bound-advice (original value limit)
  "Mask the result VALUE before ORIGINAL bounds and stores it."
  (funcall original (yeah-secrets--mask-value value) limit))

(defun yeah-secrets-install ()
  "Install the mobile secret guard on the file and result roads."
  (advice-add 'yeah-files--canonical-file :around
              #'yeah-secrets--canonical-file-advice)
  (advice-add 'yeah-files--discover :around
              #'yeah-secrets--discover-advice)
  (advice-add 'yeah-files--grep-file :around
              #'yeah-secrets--grep-file-advice)
  (advice-add 'yeah-files--grep :around
              #'yeah-secrets--grep-advice)
  (advice-add 'yeah-result-bound :around
              #'yeah-secrets--result-bound-advice))

(yeah-secrets-install)

(provide 'yeah-secrets)
;;; yeah-secrets.el ends here
