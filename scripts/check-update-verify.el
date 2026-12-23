;;; check-update-verify.el --- the comparator of the manifest bites -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; The batch check of the pure comparator of yeah-update.el: a
;; manifest that matches passes, one flipped hash fails, and a file
;; that is not in the manifest fails.  The fixture hashes are
;; computed with secure-hash here — the test is not the on-device
;; audit, and the production code keeps its external hasher.
;;
;; Exit codes: 0 — both verdicts hold; 1 — a verdict is wrong.

(let* ((script-dir (file-name-directory load-file-name))
       (root (directory-file-name
              (file-name-directory (directory-file-name script-dir)))))
  (load-file (expand-file-name
              "payload/yeah-mobile/yeah/yeah-update.el" root))

  (defvar yeah--cu-tmp (make-temp-file "check-update-" t))
  (defvar yeah--cu-failures nil)

  (defun yeah--cu-check (name ok)
    (if ok
        (message "check: %s green" name)
      (push name yeah--cu-failures)
      (message "check: %s RED" name)))

  (let* ((a "alpha\n")
         (b "beta\n")
         (ha (secure-hash 'sha256 a))
         (hb (secure-hash 'sha256 b))
         (afile (expand-file-name "a.el" yeah--cu-tmp))
         (manifest (expand-file-name "MANIFEST.sha256" yeah--cu-tmp)))
    (with-temp-file afile (insert a))
    (with-temp-file manifest
      (insert (format "%s  ./a.el\n%s  ./b.el\n" ha hb)))

    ;; the manifest parses: ./ prefix stripped, both entries read
    (let ((entries (yeah-update--manifest-entries manifest)))
      (yeah--cu-check
       "the manifest parses"
       (and (= (length entries) 2)
            (equal (cdr (assoc "a.el" entries #'equal)) ha)
            (equal (cdr (assoc "b.el" entries #'equal)) hb))))

    ;; a matching pair passes
    (yeah--cu-check
     "the matching pair passes"
     (null (yeah-update--manifest-diff
            (yeah-update--manifest-entries manifest)
            (list (cons "a.el" ha) (cons "b.el" hb)))))

    ;; one flipped hash fails and names the file
    (let ((bad (yeah-update--manifest-diff
                (yeah-update--manifest-entries manifest)
                (list (cons "a.el" ha) (cons "b.el" (secure-hash 'sha256 "evil"))))))
      (yeah--cu-check
       "the flipped hash fails and names b.el"
       (and bad (= (length bad) 1)
            (equal (car (car bad)) "b.el"))))

    ;; a file that is not in the manifest fails
    (let ((bad (yeah-update--manifest-diff
                (list (cons "a.el" ha))
                (list (cons "a.el" ha) (cons "c.el" "0")))))
      (yeah--cu-check
       "the unlisted file fails"
       (and bad (= (length bad) 1)
            (equal (car (car bad)) "c.el")))))

  ;; the commits feed parser: the head entry yields the SHA and the
  ;; date; an entryless feed and a headless entry fail honestly
  (let ((feed "<?xml?><feed><updated>d</updated><entry><id>tag:github.com,2008:Grit::Commit/049446dd3ed3c04be74596992e68fc526de4d4e1</id><updated>2026-12-23T12:06:23Z</updated></entry></feed>"))
    (yeah--cu-check
     "the feed head parses"
     (equal (yeah-update--parse-feed feed)
            (cons "049446dd3ed3c04be74596992e68fc526de4d4e1"
                  "2026-12-23T12:06:23Z")))
    (yeah--cu-check
     "an entryless feed fails"
     (null (yeah-update--parse-feed "<feed><updated>d</updated></feed>")))
    (yeah--cu-check
     "a headless entry fails"
     (null (yeah-update--parse-feed
            "<feed><entry><updated>2026-12-23T12:06:23Z</updated></entry></feed>"))))

  (if yeah--cu-failures
      (kill-emacs 1)
    (message "check: the comparator bites on both sides")
    (kill-emacs 0)))
