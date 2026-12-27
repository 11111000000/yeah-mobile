;;; check-agent-presets.el --- the phone ships its agent presets -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.
;;
;; Yeah is free software: you can redistribute it and/or modify
;; it under the terms of the Apache License, Version 2.0.

;;; Commentary:
;;
;; The delegate tool of the phone answered «the agents are: none»: the
;; payload shipped no presets, and the directories the kernel looks in
;; do not exist on the phone (the self-study of 2026-12-27).  The
;; payload now carries its own agents/ directory, and the generated
;; init registers it in `yeah-agent-directories' when it exists.
;;
;; Checked here: the payload carries at least two presets, every preset
;; parses into a header with a name, a description and a tool list, the
;; kernel discovers the presets through `yeah-agent-directories', and
;; the bootstrap patch registers the payload directory.
;;
;; Exit codes: 0 -- the presets ship and are found; 1 -- they do not.

;;; Code:

(require 'yeah-agent)

(let ((failures nil)
      (dir "payload/yeah-mobile/agents"))
  (unless (file-directory-p dir)
    (push "the payload carries no agents/ directory" failures))
  (let* ((files (and (file-directory-p dir)
                     (directory-files dir t "\\.md\\'")))
         (presets (mapcar #'yeah-agent--header files)))
    (unless (>= (length presets) 2)
      (push (format "the payload carries %d presets, not two"
                    (length presets))
            failures))
    (dolist (preset presets)
      (unless (plist-get preset :name)
        (push (format "a preset without a name: %S" preset) failures))
      (unless (plist-get preset :description)
        (push (format "the preset %S names no description"
                      (plist-get preset :name))
              failures))
      (unless (yeah-agent--tool-list (plist-get preset :tools))
        (push (format "the preset %S names no tools"
                      (plist-get preset :name))
              failures))))
  ;; The road the phone takes: the kernel discovers the presets through
  ;; the directory the generated init registers.
  (let ((yeah-agent-directories (list "payload/yeah-mobile/agents")))
    (let ((names (yeah-agent-names)))
      (unless (>= (length names) 2)
        (push (format "yeah-agent-names answers %S, not the presets" names)
              failures))))
  ;; The generated init carries the registration.
  (with-temp-buffer
    (insert-file-contents "patches/EmacsApplication-bootstrap.patch")
    (unless (search-forward "yeah-agent-directories agents" nil t)
      (push "the generated init never registers the payload agents"
            failures)))
  (dolist (failure failures)
    (message "presets: %s" failure))
  (if failures
      (kill-emacs 1)
    (message "check: the phone ships its agent presets")
    (kill-emacs 0)))

;;; check-agent-presets.el ends here
