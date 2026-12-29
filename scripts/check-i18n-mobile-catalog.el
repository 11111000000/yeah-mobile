;;; check-i18n-mobile-catalog.el --- the phone catalog covers every payload call site -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:
;;
;; The mobile half of the i18n contract (parent waves i298-i300):
;; every user-facing string of the payload goes through `yeah-tr'
;; with a literal English key, and the merged Russian catalog (the
;; kernel data file plus `yeah-i18n-ru-mobile') carries every key the
;; payload names.  The audit reads the payload as Elisp forms.  The
;; dead direction belongs to the catalog this repository owns: a
;; scratch language registered with the mobile entries only, so a
;; kernel entry whose call site a fork dropped is not this repo's
;; dead -- the parent's completeness claim owns the kernel catalog.
;;
;; Control (must answer exit 1):
;;   sed -i '/("Home" . "Домой")/d' payload/yeah-mobile/yeah/yeah-i18n-ru-mobile.el
;;
;; Exit codes: 0 -- the merged catalog covers the payload and the
;; mobile catalog has no dead entry; 1 -- a direction names an item,
;; or the report names no call sites.

;;; Code:

(require 'yeah-i18n)
(require 'yeah-i18n-ru)
(require 'yeah-i18n-ru-mobile)

(let* ((files (directory-files "payload/yeah-mobile/yeah" t "\\.el\\'"))
       (full (yeah-i18n-audit files 'ru))
       (_ (yeah-i18n-register 'ru-mobile-dead-audit
                              yeah-i18n-ru-mobile--catalog))
       (owned (yeah-i18n-audit files 'ru-mobile-dead-audit))
       (failures nil))
  (unless (> (plist-get full :call-sites) 0)
    (push "the audit names no call sites: the empty lists prove nothing"
          failures))
  (dolist (direction '(:missing :specs :dynamic :unreadable))
    (let ((items (plist-get full direction)))
      (when items
        (push (format "%s names %d item(s), first: %S"
                      direction (length items) (car items))
              failures))))
  (let ((dead (plist-get owned :dead)))
    (when dead
      (push (format "the mobile catalog holds %d dead entry(ies), first: %S"
                    (length dead) (car dead))
            failures)))
  (unless (> (hash-table-count (yeah-i18n--catalog 'ru)) 0)
    (push "the merged Russian catalog is empty" failures))
  (dolist (failure failures)
    (message "i18n-mobile-catalog: %s" failure))
  (kill-emacs (if failures 1 0)))

;;; check-i18n-mobile-catalog.el ends here
