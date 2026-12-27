;;; check-stall-record.el --- the stall names what it was -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.
;;
;; Yeah is free software: you can redistribute it and/or modify
;; it under the terms of the Apache License, Version 2.0.

;;; Commentary:
;;
;; The journal of the phone recorded a stall of 1 060 000 ms and could
;; not say what it was: a thread the person watched, a garbage
;; collector, or the system asleep.  Wave (2026-12-27) teaches the
;; record to name the seconds the silence spent in the collector and
;; the seconds the system was up during it -- a gap of 1060 seconds
;; over an uptime of 40 is the system sleeping, not a watched screen.
;;
;; Checked here: the fields of a stall record, for a system asleep, for
;; a collector at work, and the system uptime that answers on this
;; machine or stays out of the record.
;;
;; Exit codes: 0 -- the record names what it was; 1 -- it does not.

;;; Code:

(require 'yeah-product)

(let ((failures nil))
  ;; The system slept most of the silence.
  (let ((fields (yeah-product--stall-fields 1060.0 0.0 40.0)))
    (unless (eq (plist-get fields :duration_ms) 1060000)
      (push (format "the duration reads %S" (plist-get fields :duration_ms))
            failures))
    (unless (equal (plist-get fields :gc_s) 0)
      (push (format "the gc field reads %S" (plist-get fields :gc_s))
            failures))
    (unless (equal (plist-get fields :awake_s) 40)
      (push (format "the awake field reads %S" (plist-get fields :awake_s))
            failures))
    (unless (equal (plist-get fields :sleep_s) 1020)
      (push (format "the sleep field reads %S" (plist-get fields :sleep_s))
            failures)))
  ;; The collector spent the silence, and no uptime rode with the record.
  (let ((fields (yeah-product--stall-fields 27.0 20.0 nil)))
    (unless (equal (plist-get fields :gc_s) 20)
      (push (format "the gc field reads %S" (plist-get fields :gc_s))
            failures))
    (when (plist-get fields :sleep_s)
      (push "a stall without an uptime named a sleep" failures))
    (unless (null (plist-get fields :awake_s))
      (push "a stall without an uptime named an awake time" failures)))
  ;; The uptime of this machine answers, or the record goes without.
  (let ((up (yeah-product--system-uptime)))
    (unless (or (null up) (and (numberp up) (> up 0)))
      (push (format "the system uptime reads %S" up) failures)))
  (dolist (failure failures)
    (message "stall: %s" failure))
  (if failures
      (kill-emacs 1)
    (message "check: the stall names what it was")
    (kill-emacs 0)))

;;; check-stall-record.el ends here
