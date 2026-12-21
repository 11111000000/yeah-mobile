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
;; GitHub.  The update asks GitHub for the LATEST RELEASE, pins its
;; commit, downloads payload/yeah-mobile of that pinned commit into
;; a staging tree, and verifies every file against the sha256
;; manifest that travels in the payload (MANIFEST.sha256) with an
;; external hasher -- sha256sum or the busybox applet -- so the
;; digest is not computed by the very Elisp it judges: a file that
;; differs by one byte fails the update, while a size that happens
;; to match proves nothing.  Then lib/ is swapped with one rename
;; and the Elisp is reloaded in place.  settings.el stands outside
;; lib/ and survives
;; every update; a lib.bak of the previous payload stays for manual
;; recovery.  The download is one curl at a time through make-process:
;; nothing here blocks the editor, and a watchdog (yeah-update-timeout)
;; ends a stalled update as a failure, never as a silent pass.

;;; Code:

(require 'cl-lib)
(require 'json)

(defconst yeah-update--repo "11111000000/yeah-mobile"
  "The GitHub repository that publishes the payload.")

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
      (user-error "curl недоступен — обновление невозможно")))

(defun yeah-update--jget (json key)
  "The value of KEY in the JSON object alist JSON.
The builtin parser makes alist keys symbols; a string lookup goes
first so a hash-table parse or another caller stays honest."
  (or (alist-get key json nil nil #'equal)
      (alist-get (intern key) json nil nil #'equal)))

(defun yeah-update--tree-entry (tree name)
  "The entry of the GitHub tree TREE whose path is NAME."
  (cl-find-if (lambda (entry) (equal name (yeah-update--jget entry "path")))
              tree))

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
  (yeah-update--log "Обновление не удалось: %s" reason))

(defun yeah-update--fetch (url file callback)
  "Fetch URL into FILE with curl; CALLBACK receives the exit status."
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

(defun yeah-update--api (path callback)
  "GET the GitHub API PATH and hand the parsed JSON to CALLBACK."
  (let ((url (concat "https://api.github.com/repos/"
                     yeah-update--repo "/" path)))
    (yeah-update--fetch
     url
     (plist-get yeah-update--state :api-file)
     (lambda (status)
       (let ((raw (plist-get yeah-update--state :api-file)))
         (if (/= status 0)
             (yeah-update--fail (format "GitHub не ответил (curl %d)" status))
           (condition-case err
               (let ((json (json-parse-string
                            (with-temp-buffer
                              (insert-file-contents raw)
                              (buffer-string))
                            :object-type 'alist
                            :array-type 'list
                            :null-object nil
                            :false-object nil)))
                 (condition-case err
                     (funcall callback json)
                   (error (yeah-update--fail
                           (format "обработка ответа GitHub: %S" err)))))
             (error (yeah-update--fail
                     (format "GitHub ответил не JSON: %S" err))))))))))

(defun yeah-update--raw-url (rel)
  "The raw URL of the payload file REL at the pinned commit."
  (concat "https://raw.githubusercontent.com/" yeah-update--repo "/"
          (plist-get yeah-update--state :sha) "/payload/yeah-mobile/" rel))

(defun yeah-update--start ()
  "Begin the update: the latest release first, then its commit."
  (let ((home yeah-mobile-home)
        (api-file (make-temp-file "yeah-update-api")))
    (setq yeah-update--state
          (list :home home
                :stage (expand-file-name "update-staging" home)
                :api-file api-file
                :queue nil :total 0 :done 0 :sizes nil))
    (let ((stage (plist-get yeah-update--state :stage)))
      (when (file-directory-p stage)
        (delete-directory stage 'recursive))
      (make-directory (expand-file-name "lib" stage) t))
    (yeah-update--log "Обновление payload: запрашиваю последний релиз GitHub…")
    (yeah-update--api "releases/latest" #'yeah-update--got-release)))

(defun yeah-update--got-release (json)
  "Keep the release tag of JSON, then ask for the commit it names."
  (let ((tag (yeah-update--jget json "tag_name")))
    (if (and (stringp tag) (not (string-empty-p tag)))
        (progn
          (plist-put yeah-update--state :tag tag)
          (yeah-update--api (concat "commits/tags/" tag)
                            #'yeah-update--got-commit))
      (yeah-update--fail "в ответе GitHub нет тега релиза"))))

(defun yeah-update--got-commit (json)
  "Keep the commit SHA and date, then ask for the root tree."
  (let ((sha (yeah-update--jget json "sha")))
    (plist-put yeah-update--state :sha sha)
    (plist-put yeah-update--state :date
               (yeah-update--jget
                (yeah-update--jget
                 (yeah-update--jget json "commit") "committer")
                "date"))
    (yeah-update--api (concat "git/trees/" sha) #'yeah-update--got-root)))

(defun yeah-update--got-root (json)
  "Find the payload tree in the repository root."
  (let ((entry (yeah-update--tree-entry
                (yeah-update--jget json "tree") "payload")))
    (if (and entry (equal (yeah-update--jget entry "type") "tree"))
        (yeah-update--api
         (concat "git/trees/" (yeah-update--jget entry "sha"))
         #'yeah-update--got-payload)
      (yeah-update--fail "в репозитории нет каталога payload"))))

(defun yeah-update--got-payload (json)
  "Find the yeah-mobile tree inside payload/."
  (let ((entry (yeah-update--tree-entry
                (yeah-update--jget json "tree") "yeah-mobile")))
    (if (and entry (equal (yeah-update--jget entry "type") "tree"))
        (yeah-update--api
         (concat "git/trees/" (yeah-update--jget entry "sha") "?recursive=1")
         #'yeah-update--got-files)
      (yeah-update--fail "в payload нет каталога yeah-mobile"))))

(defun yeah-update--got-files (json)
  "Build the download queue out of the tree of payload/yeah-mobile."
  (if (yeah-update--jget json "truncated")
      (yeah-update--fail "GitHub отдал усечённое дерево — обновление отменено")
    (let ((files
           (cl-remove-if-not
           (lambda (e)
              (and (equal (yeah-update--jget e "type") "blob")
                   (numberp (yeah-update--jget e "size"))
                   (> (yeah-update--jget e "size") 0)))
            (yeah-update--jget json "tree"))))
      (if (null files)
          (yeah-update--fail "дерево payload пусто")
        (let ((manifest
               (cl-find "MANIFEST.sha256" files
                        :key (lambda (e) (yeah-update--jget e "path"))
                        :test #'equal))
              (queue
               (mapcar (lambda (e)
                         (list :rel (yeah-update--jget e "path")
                               :size (yeah-update--jget e "size")))
                       files)))
          (if (null manifest)
              (yeah-update--fail "в payload нет MANIFEST.sha256")
            (plist-put yeah-update--state :sizes (copy-sequence queue))
            (plist-put yeah-update--state :queue queue)
            (plist-put yeah-update--state :total (length queue))
            (yeah-update--log
             "Обновление payload %s (релиз %s) от %s: файлов %d"
             (substring (plist-get yeah-update--state :sha) 0 7)
             (plist-get yeah-update--state :tag)
             (plist-get yeah-update--state :date)
             (length queue))
            (yeah-update--next-download)))))))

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
                (format "файл %s не скачался (curl %d)" rel status))
             (let ((done (1+ (plist-get yeah-update--state :done))))
               (plist-put yeah-update--state :done done)
               (when (zerop (mod done 25))
                 (yeah-update--log "Обновление payload: %d/%d"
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
                                  (format "sha256sum не прошёл (%d)"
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
          "не найден sha256sum — проверка целостности невозможна")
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
          (push (list rel "хэш не сходится") bad))))
    (pcase-dolist (`(,rel . ,_) actual)
      (unless (assoc rel expected #'equal)
        (push (list rel "нет в манифесте") bad)))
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
       (format "sha256: не сошлись %d из %d: %s"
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
         (yeah-update--fail (format "замена lib не прошла: %S" err)))))))

(defun yeah-update--finish ()
  "Write the payload marker, reload the Elisp, redraw the splash."
  (let* ((home (plist-get yeah-update--state :home))
         (sha (plist-get yeah-update--state :sha))
         (date (plist-get yeah-update--state :date))
         (tag (plist-get yeah-update--state :tag))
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
         "Payload %s установлен, но не перечитался: %s"
         (substring sha 0 7)
         (mapconcat #'file-name-nondirectory failed ", "))
      (yeah-update--log
       "Payload обновлён до %s (релиз %s) от %s и перечитан"
       (substring sha 0 7) tag date)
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
    (user-error "Обновление уже идёт"))
  (setq yeah-update--timer
        (run-with-timer yeah-update-timeout nil
                        (lambda ()
                          (when (process-live-p yeah-update--busy)
                            (yeah-update--fail
                             (format "лимит %d с истёк" yeah-update-timeout))))))
  (yeah-update--start))

(provide 'yeah-update)
;;; yeah-update.el ends here
