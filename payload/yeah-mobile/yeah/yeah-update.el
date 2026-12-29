;;; yeah-update.el --- self-update of the payload from GitHub -*- lexical-binding: t; -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.
;;
;; Yeah is free software: you can redistribute it and/or modify
;; it under the terms of the Apache License, Version 2.0.

;;; Commentary:
;;
;; The Emacs binary and the Java layer ride in the APK and only a new
;; install updates them.  The Elisp payload does not have to wait:
;; it lives in the data directory (lib/yeah, lib/gptel, lib/compat,
;; lib/transient, lib/nerd-icons) and the same files are published on
;; GitHub.  The update follows the FRESH MAIN: it reads the head of
;; the branch from the public commits feed (github.com/…/commits/
;; main.atom -- no api.github.com, whose anonymous quota answered 403
;; to the phones on shared mobile addresses), pins that commit, and
;; downloads payload/yeah-mobile at the pinned SHA into a staging
;; tree.  Every file is verified against the sha256 manifest that
;; travels in the payload (MANIFEST.sha256) with an
;; external hasher -- sha256sum or the busybox applet -- so the
;; digest is not computed by the very Elisp it judges: a file that
;; differs by one byte fails the update, while a size that happens
;; to match proves nothing.  Then lib/ is swapped with one rename
;; and the Elisp is reloaded in place.  settings.el stands outside
;; lib/ and survives every update; a lib.bak of the previous payload
;; stays for manual recovery.  The download is one curl at a time
;; through make-process: nothing here blocks the editor, and a
;; watchdog (yeah-update-timeout) ends a stalled update as a failure,
;; never as a silent pass.

;;; Code:

(require 'yeah-i18n)

(defconst yeah-update--repo "11111000000/yeah-mobile"
  "The GitHub repository that publishes the payload.")

(defconst yeah-update--branch "main"
  "The branch the payload update follows.")

(defconst yeah-update--packages
  '("yeah" "gptel" "compat" "transient" "nerd-icons")
  "The payload directories under lib/, in load order.")

(defcustom yeah-update-timeout 300
  "Seconds before a stalled payload update is declared failed."
  :type 'natnum)

(defvar yeah-update--busy nil
  "The live update process, or nil when no update runs.")

(defvar yeah-update--timer nil
  "The watchdog of the running update.")

(defvar yeah-update--state nil
  "The working state of the running update, a plist.")

(defun yeah-update--curl ()
  "Return the curl program; on the device the bootstrap puts it on PATH."
  (or (executable-find "curl")
      (user-error (yeah-tr "curl is unavailable — update impossible"))))

(defun yeah-update--stderr-hint ()
  "The last non-empty line of the curl stderr buffer, or nil."
  (let ((buf (get-buffer "*Yeah update stderr*")))
    (when buf
      (with-current-buffer buf
        (goto-char (point-max))
        (catch 'line
          (while (not (bobp))
            (forward-line -1)
            (let ((s (string-trim (buffer-substring
                                   (line-beginning-position)
                                   (line-end-position)))))
              (when (> (length s) 0) (throw 'line s)))))))))

(defun yeah-update--curl-hint ()
  "The reason of the last curl, for the failure report."
  (let ((hint (yeah-update--stderr-hint)))
    (if hint (format ", %s" hint) "")))

(defun yeah-update--parse-feed (xml)
  "The (SHA . DATE) head of the commits atom feed XML, or nil.
The first entry of the feed names the head commit of the branch."
  (let ((entry (string-search "<entry>" xml)))
    (when entry
      (let ((tail (substring xml entry))
            sha date)
        (when (string-match "[0-9a-f]\\{40\\}" tail)
          (setq sha (match-string 0 tail)))
        (when (string-match "<updated>\\([^<]+\\)" tail)
          (setq date (match-string 1 tail)))
        (when (and sha date) (cons sha date))))))

(defun yeah-update--log (format-string &rest args)
  "Report an update milestone and keep it in the log buffer."
  (let ((msg (apply #'format format-string args)))
    (with-current-buffer (get-buffer-create "*Yeah update*")
      (setq buffer-read-only nil)
      (goto-char (point-max))
      (insert msg "\n")
      (setq buffer-read-only t))
    (message "%s" msg)))

(defun yeah-update--fail (reason)
  "End the running update with REASON: cancel, clean, report."
  (when (process-live-p yeah-update--busy)
    (interrupt-process yeah-update--busy))
  (when yeah-update--timer
    (cancel-timer yeah-update--timer)
    (setq yeah-update--timer nil))
  (let ((stage (plist-get yeah-update--state :stage)))
    (when (and stage (file-directory-p stage))
      (ignore-errors (delete-directory stage 'recursive))))
  (setq yeah-update--busy nil
        yeah-update--state nil)
  (yeah-update--log (yeah-tr "Update failed: %s") reason))

(defun yeah-update--fetch (url file callback)
  "Fetch URL into FILE with curl; CALLBACK receives the exit status."
  (with-current-buffer (get-buffer-create "*Yeah update stderr*")
    (erase-buffer))
  (setq yeah-update--busy
        (make-process
         :name "yeah-update"
         :buffer " *yeah-update curl*"
         :command (list (yeah-update--curl)
                        "-fsSL" "--max-time" "60"
                        "--retry" "3" "--retry-delay" "2"
                        url "-o" file)
         :stderr (get-buffer-create "*Yeah update stderr*")
         :sentinel (lambda (proc _event)
                     (when (memq (process-status proc) '(exit signal))
                       (funcall callback (process-exit-status proc)))))))

(defun yeah-update--feed-url ()
  "The public commits feed of the branch: no api.github.com quota."
  (concat "https://github.com/" yeah-update--repo
          "/commits/" yeah-update--branch ".atom"))

(defun yeah-update--raw-url (rel)
  "The raw URL of the payload file REL at the pinned commit."
  (concat "https://raw.githubusercontent.com/" yeah-update--repo "/"
          (plist-get yeah-update--state :sha) "/payload/yeah-mobile/" rel))

(defun yeah-update--start ()
  "Begin the update: the head of the branch first, pinned by its SHA."
  (let ((home yeah-mobile-home)
        (meta-file (make-temp-file "yeah-update-meta")))
    (setq yeah-update--state
          (list :home home
                :stage (expand-file-name "update-staging" home)
                :meta-file meta-file
                :queue nil :total 0 :done 0 :sizes nil))
    (let ((stage (plist-get yeah-update--state :stage)))
      (when (file-directory-p stage)
        (delete-directory stage 'recursive))
      (make-directory (expand-file-name "lib" stage) t))
    (yeah-update--log (yeah-tr "Payload update: fresh %s, asking for the branch head…")
                      yeah-update--branch)
    (yeah-update--fetch (yeah-update--feed-url)
                        meta-file
                        #'yeah-update--got-feed)))

(defun yeah-update--got-feed (status)
  "Pin the head SHA of the feed, then fetch the manifest at that SHA."
  (if (/= status 0)
      (yeah-update--fail
       (format (yeah-tr "GitHub did not give the head of %s (curl %d%s)")
               yeah-update--branch status (yeah-update--curl-hint)))
    (let ((head (yeah-update--parse-feed
                 (with-temp-buffer
                   (insert-file-contents
                    (plist-get yeah-update--state :meta-file))
                   (buffer-string)))))
      (if (not head)
          (yeah-update--fail (yeah-tr "the commit feed holds no branch head"))
        (setq yeah-update--state
              (plist-put yeah-update--state :sha (car head))
              yeah-update--state
              (plist-put yeah-update--state :date (cdr head)))
        (yeah-update--fetch
         (yeah-update--raw-url "MANIFEST.sha256")
         (expand-file-name
          "lib/MANIFEST.sha256" (plist-get yeah-update--state :stage))
         #'yeah-update--got-manifest)))))

(defun yeah-update--got-manifest (status)
  "Build the download queue of the manifest, then download."
  (if (/= status 0)
      (yeah-update--fail
       (format (yeah-tr "MANIFEST.sha256 did not download (curl %d%s)")
               status (yeah-update--curl-hint)))
    (let ((entries (yeah-update--manifest-entries
                    (expand-file-name
                     "lib/MANIFEST.sha256"
                     (plist-get yeah-update--state :stage)))))
      (if (null entries)
          (yeah-update--fail (yeah-tr "the manifest is empty or unreadable"))
        (let ((queue (mapcar (lambda (e) (list :rel (car e))) entries)))
          (setq yeah-update--state
                (plist-put yeah-update--state :sizes queue)
                yeah-update--state
                (plist-put yeah-update--state :queue queue)
                yeah-update--state
                (plist-put yeah-update--state :total (length queue)))
          (yeah-update--log
           (yeah-tr "Payload update %s (%s) of %s: %d files")
           (substring (plist-get yeah-update--state :sha) 0 7)
           yeah-update--branch
           (plist-get yeah-update--state :date)
           (length queue))
          (yeah-update--next-download))))))

(defun yeah-update--next-download ()
  "Download the next file of the queue, or move to verification."
  (let ((queue (plist-get yeah-update--state :queue)))
    (if (null queue)
        (yeah-update--verify)
      (let* ((head (car queue))
             (rel (plist-get head :rel))
             (target
              (expand-file-name
               (concat "lib/" rel)
               (plist-get yeah-update--state :stage))))
        (make-directory (file-name-directory target) t)
        (plist-put yeah-update--state :queue (cdr queue))
        (yeah-update--fetch
         (yeah-update--raw-url rel)
         target
         (lambda (status)
           (if (/= status 0)
               (yeah-update--fail
                (format (yeah-tr "file %s did not download (curl %d%s)")
                        rel status (yeah-update--curl-hint)))
             (let ((done (1+ (plist-get yeah-update--state :done))))
               (plist-put yeah-update--state :done done)
               (when (zerop (mod done 25))
                 (yeah-update--log (yeah-tr "Payload update: %d/%d")
                                   done (plist-get yeah-update--state :total)))
               (yeah-update--next-download)))))))))

(defun yeah-update--verify ()
  "Hash every staged file and answer the payload manifest."
  (let* ((stage-lib (expand-file-name
                     "lib" (plist-get yeah-update--state :stage)))
         (rels (mapcar (lambda (e) (plist-get e :rel))
                       (plist-get yeah-update--state :sizes)))
         (hash-args (remove "MANIFEST.sha256" rels))
         (argv (yeah-update--hasher)))
    (when argv
      (let ((default-directory (file-name-as-directory stage-lib)))
        (setq yeah-update--busy
              (make-process
               :name "yeah-update-hash"
               :buffer " *yeah-update sha256sum*"
               :command (append argv hash-args)
               :stderr (get-buffer-create "*Yeah update stderr*")
               :sentinel (lambda (proc _event)
                           (when (memq (process-status proc) '(exit signal))
                             (if (/= (process-exit-status proc) 0)
                                 (yeah-update--fail
                                  (format (yeah-tr "sha256sum failed (%d)")
                                          (process-exit-status proc)))
                               (yeah-update--verify-hashes stage-lib))))))))))

(defun yeah-update--hasher ()
  "Return the argv of the external sha256 hasher, or nil (failed)."
  (cond ((executable-find "sha256sum")
         (list (executable-find "sha256sum")))
        ((executable-find "busybox")
         (list (executable-find "busybox") "sha256sum"))
        (t
         (yeah-update--fail
          (yeah-tr "sha256sum not found — integrity check impossible"))
         nil)))

(defun yeah-update--manifest-entries (manifest-file)
  "Return the alist (REL . HASH) of the sha256sum MANIFEST-FILE."
  (with-temp-buffer
    (insert-file-contents manifest-file)
    (goto-char (point-min))
    (let ((alist nil))
      (while (re-search-forward
              "^\\([0-9a-f]\\{64\\}\\)[ *]\\(.+\\)$" nil t)
        (let* ((hash (match-string 1))
               (rel (string-trim (match-string 2))))
          (when (string-prefix-p "./" rel)
            (setq rel (substring rel 2)))
          (push (cons rel hash) alist)))
      (nreverse alist))))

(defun yeah-update--hash-lines ()
  "Return the alist (REL . HASH) of the sha256sum output buffer."
  (with-current-buffer (get-buffer-create " *yeah-update sha256sum*")
    (goto-char (point-min))
    (let ((alist nil))
      (while (re-search-forward
              "^\\([0-9a-f]\\{64\\}\\)[ *]\\(.+\\)$" nil t)
        (let* ((hash (match-string 1))
               (rel (string-trim (match-string 2))))
          (when (string-prefix-p "./" rel)
            (setq rel (substring rel 2)))
          (push (cons rel hash) alist)))
      (nreverse alist))))

(defun yeah-update--manifest-diff (expected actual)
  "Return the mismatches of EXPECTED against ACTUAL: (REL WHY)."
  (let ((bad nil))
    (pcase-dolist (`(,rel . ,hash) expected)
      (let ((found (cdr (assoc rel actual #'equal))))
        (unless (equal found hash)
          (push (list rel (yeah-tr "hash mismatch")) bad))))
    (pcase-dolist (`(,rel . ,_) actual)
      (unless (assoc rel expected #'equal)
        (push (list rel (yeah-tr "not in the manifest")) bad)))
    (nreverse bad)))

(defun yeah-update--verify-hashes (stage-lib)
  "Compare the manifest and the hashes of the staged files."
  (let* ((manifest (expand-file-name "MANIFEST.sha256" stage-lib))
         (expected (yeah-update--manifest-entries manifest))
         (actual (yeah-update--hash-lines))
         (bad (yeah-update--manifest-diff expected actual)))
    (if (null bad)
        (yeah-update--swap)
      (yeah-update--fail
       (format (yeah-tr "sha256: %d of %d mismatched: %s")
               (length bad) (length expected)
               (mapconcat (lambda (b) (car b)) bad ", "))))))

(defun yeah-update--swap ()
  "Swap the staged tree into lib/ with one rename, keep lib.bak."
  (let* ((home (plist-get yeah-update--state :home))
         (lib (expand-file-name "lib" home))
         (bak (expand-file-name "lib.bak" home))
         (stage-lib (expand-file-name "lib" (plist-get yeah-update--state :stage))))
    (if (not (file-directory-p lib))
        ;; a payloadless home: nothing to back up
        (progn
          (rename-file stage-lib lib)
          (yeah-update--finish))
      (condition-case err
          (progn
            (when (file-directory-p bak)
              (delete-directory bak 'recursive))
            ;; version.el is stamped at APK build time and lives
            ;; inside lib/yeah, so one rename erases it and the
            ;; splash falls back to dev -- carry it over to the
            ;; staged tree; the next APK install refreshes it.
            (let ((version (expand-file-name "yeah/version.el" lib)))
              (when (file-exists-p version)
                (copy-file version
                           (expand-file-name "yeah/version.el" stage-lib)
                           t)))
            (rename-file lib bak)
            (rename-file stage-lib lib)
            (yeah-update--finish))
        (error
         ;; put the working payload back before reporting
         (ignore-errors
           (when (and (file-directory-p bak) (not (file-directory-p lib)))
             (rename-file bak lib)))
         (yeah-update--fail (format (yeah-tr "the lib swap failed: %S") err)))))))

(defun yeah-update--finish ()
  "Write the payload marker, reload the Elisp, redraw the splash."
  (let* ((home (plist-get yeah-update--state :home))
         (sha (plist-get yeah-update--state :sha))
         (date (plist-get yeah-update--state :date))
         (failed (yeah-update--reload home)))
    (with-temp-file (expand-file-name "payload-id" home)
      (insert sha " " (or date "") "\n"))
    (let ((stage (plist-get yeah-update--state :stage)))
      (when (file-directory-p stage)
        (ignore-errors (delete-directory stage 'recursive))))
    (when yeah-update--timer
      (cancel-timer yeah-update--timer)
      (setq yeah-update--timer nil))
    (setq yeah-update--busy nil
          yeah-update--state nil)
    (if failed
        (yeah-update--log
         (yeah-tr "Payload %s installed but not reloaded: %s")
         (substring sha 0 7)
         (mapconcat #'file-name-nondirectory failed ", "))
      (yeah-update--log
       (yeah-tr "Payload updated to %s (%s) of %s and reloaded")
       (substring sha 0 7) yeah-update--branch date)
      (when (fboundp 'yeah-splash-show)
        (yeah-splash-show)))))

(defun yeah-update--reload (home)
  "Re-evaluate the payload Elisp from HOME/lib; return failed files."
  (let ((failed nil))
    ;; the device init.el keeps lib/ on the load-path; the reload must
    ;; not depend on it, so the fresh directories go there directly
    (dolist (pkg yeah-update--packages)
      (let ((dir (expand-file-name (concat "lib/" pkg) home)))
        (when (file-directory-p dir)
          (add-to-list 'load-path dir))))
    (when (fboundp 'loaddefs-generate)
      (ignore-errors
        (loaddefs-generate
         (expand-file-name "lib/gptel" home)
         (expand-file-name "lib/gptel/gptel-autoloads.el" home))))
    (ignore-errors
      (load (expand-file-name "lib/gptel/gptel-autoloads.el" home)
            nil t))
    (dolist (pkg yeah-update--packages)
      (let* ((dir (expand-file-name (concat "lib/" pkg) home))
             (root (expand-file-name (concat pkg ".el") dir)))
        (when (file-directory-p dir)
          (if (equal pkg "yeah")
              ;; our own files: all of them, the root first
              (let* ((files (directory-files dir t "\\.el\\'"))
                     (ordered (if (member root files)
                                  (cons root (delete root files))
                                files)))
                (dolist (file ordered)
                  (unless (ignore-errors (load file nil t))
                    (push file failed))))
            ;; a third-party package: the root defines and requires the
            ;; rest; the submodules ride on the autoloads and load from
            ;; the fresh files on demand
            (when (file-exists-p root)
              (unless (ignore-errors (load root nil t))
                (push root failed)))))))
    (nreverse failed)))

(defun yeah-update--installed-id ()
  "The \"SHA DATE\" line of the installed payload, or nil."
  (let ((marker (expand-file-name "payload-id" yeah-mobile-home)))
    (when (file-exists-p marker)
      (with-temp-buffer
        (insert-file-contents marker)
        (string-trim (buffer-string))))))

(defun yeah-update-run ()
  "Update the payload from GitHub and re-read it, without the APK."
  (interactive)
  (when (process-live-p yeah-update--busy)
    (user-error (yeah-tr "An update is already running")))
  (setq yeah-update--timer
        (run-with-timer yeah-update-timeout nil
                        (lambda ()
                          (when (process-live-p yeah-update--busy)
                            (yeah-update--fail
                             (format (yeah-tr "the %d s limit expired") yeah-update-timeout))))))
  (yeah-update--start))

(provide 'yeah-update)
;;; yeah-update.el ends here
