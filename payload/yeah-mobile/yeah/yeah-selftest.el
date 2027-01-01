;;; yeah-selftest.el --- on-device feature probes of Yeah Mobile -*- lexical-binding: t; -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:
;;
;; The doctor answers "can Yeah run"; this module answers "do the
;; features of the last week actually work on this phone".  Each probe
;; exercises the Elisp road of one recent, significant feature and
;; reports pass / fail / unknown, or names a manual checkpoint the
;; finger must confirm.  The whole report is copyable with one tap so
;; the person can paste it into the chat and the road can be finished
;; from the evidence (the owner request of 2026-12-29).
;;
;; Honest limit: a probe proves the Elisp road, not the glass.  A tap,
;; a fling, a vibration are named as manual checkpoints, never faked
;; green.  The font diagnostic names every gate of the icon policy so a
;; phone that draws no icon says which gate refused.

;;; Code:

(require 'cl-lib)
(require 'subr-x)
(require 'yeah-i18n)
(require 'yeah-faces)
(require 'yeah-layout)
(require 'yeah-touch)

;; The probes read modules that load at runtime on the phone; declare
;; them so the byte-compiler knows they are not free.
(defvar yeah-session-list--root)
(declare-function yeah-session-list-mode "yeah-session-list" ())
(declare-function yeah-session-list--populate "yeah-session-list" (sessions))
(declare-function yeah-look--state-props "yeah-look" (state pending))
(declare-function yeah-look--locate-icon-font "yeah-look" ())
(declare-function yeah-version-file "yeah-version" (path))
(declare-function yeah-journal-profile "yeah-journal" ())

;; Declare the kernel variables as special without giving them a value:
;; these declarations run while `yeah-product' is still being loaded, and
;; a nil initializer would defeat its Android `service' defcustom.
(defvar yeah-data-home)
(defvar yeah-product-placement)
(defvar yeah-journal-bookkeeping)
(defvar yeah-journal-default-view)
(defvar yeah-product-refresh-interval)
(defvar yeah-look--icon-font-file)

(defgroup yeah-selftest nil
  "On-device feature probes of Yeah Mobile."
  :group 'yeah)

(defconst yeah-selftest-ui-report-file "ui-diagnostics.json"
  "File the live UI writes for the agent's display and icon diagnosis.")

(defconst yeah-selftest-ui-report-source "ui"
  "Source marker of a report written by the interactive UI.")

(defconst yeah-selftest-android-package "org.yeah.mobile"
  "Android package whose app-specific external storage carries the UI report.")

;;;; The font diagnostic

(defun yeah-selftest--font-report ()
  "Return the Nerd Font readiness diagnostic as text.
The journal/menu icons ride the bundled decoration family only when
the display carries it by name (`yeah-faces--android-font-ready-p');
this report names every gate so a phone that draws no icon says which
one refused (the owner walk of 2026-12-29)."
  (let* ((fam yeah-faces--icon-font-family)
         (home (and (boundp 'yeah-mobile-home) yeah-mobile-home))
         (p (lambda (fn &rest a) (ignore-errors (apply fn a))))
         (rows
          (list
           (cons "android feature" (featurep 'android))
           (cons "yeah-icons" (and (boundp 'yeah-icons) yeah-icons))
           (cons "graphic-display" (display-graphic-p))
           (cons "multi-font" (display-multi-font-p))
           (cons "android-build-p" (funcall p #'yeah-faces--android-build-p))
           (cons "family in font-family-list"
                 (and (member fam (font-family-list)) t))
           (cons "available-p" (funcall p #'yeah-faces--available-p fam))
           (cons "android-font-ready-p"
                 (funcall p #'yeah-faces--android-font-ready-p))
           (cons "nerd-icons loadable" (and (require 'nerd-icons nil t) t))
           (cons "codicon fn bound" (fboundp 'nerd-icons-codicon))
           (cons "tool icon glyph"
                 (funcall p #'yeah-faces-icon 'tool 'yeah-faces-tool-name))
           (cons "char-displayable-p codicon"
                 (ignore-errors (char-displayable-p #xeab2)))
           (cons "NFM.ttf in home/fonts"
                 (and home (file-exists-p
                            (expand-file-name "fonts/NFM.ttf" home))))
           (cons "agent version"
                 (and home (funcall p #'yeah-version-file
                                    (expand-file-name "lib/yeah/version.el"
                                                      home)))))))
    (concat
     (propertize "Yeah font diagnostic\n\n" 'face 'yeah-faces-user-heading)
     (mapconcat (lambda (r) (format "%-26s %S\n" (car r) (cdr r))) rows "")
     "\nfont-family-list:\n"
     (format "%S\n" (font-family-list)))))

(defun yeah-selftest--data-home ()
  "Return the durable Yeah data directory visible to UI and service."
  (or (and (boundp 'yeah-data-home)
           (stringp yeah-data-home)
           yeah-data-home)
      (expand-file-name
       "yeah/"
       (or (getenv "XDG_DATA_HOME")
           (expand-file-name ".local/share/" (getenv "HOME"))))))

(defun yeah-selftest--ui-report-path ()
  "Return the path of the live UI's diagnostic report."
  (expand-file-name yeah-selftest-ui-report-file
                    (yeah-selftest--data-home)))

(defun yeah-selftest--external-report-path ()
  "Return the ADB-readable mirror path on Android, or nil.
The JSON report belongs in the app's private data home for the service;
the Android app-specific external directory is a second, scoped copy
that an operator can read with `adb shell cat' without making the
package debuggable or exposing the file to other applications."
  (when (and (fboundp 'yeah-faces--android-build-p)
             (yeah-faces--android-build-p))
    (let ((root (getenv "EXTERNAL_STORAGE")))
      (when (and (stringp root) (not (string-empty-p root)))
        (expand-file-name
         (format "Android/data/%s/files/%s"
                 yeah-selftest-android-package
                 yeah-selftest-ui-report-file)
         root)))))

(defun yeah-selftest--json-bool (value)
  "Return VALUE as a JSON boolean or an error string."
  (cond ((eq value t) t)
        ((null value) :false)
        ((stringp value) value)
        (t t)))

(defun yeah-selftest--json-value (value)
  "Return VALUE as a compact JSON value, using null for nil."
  (cond ((null value) :null)
        ((stringp value) (substring-no-properties value))
        ((symbolp value) (format "%s" value))
        (t value)))

(defun yeah-selftest--safe (function &rest args)
  "Call FUNCTION with ARGS and return an error string instead of signalling."
  (condition-case err
      (apply function args)
    (error (format "ERROR: %s" (error-message-string err)))))

(defun yeah-selftest--glyph (kind)
  "Return the printed icon for KIND, or JSON null when none is drawn."
  (let ((glyph (yeah-selftest--safe #'yeah-faces-icon kind
                                    'yeah-faces-metadata)))
    (if (stringp glyph)
        (substring-no-properties glyph)
      (if (null glyph) :null glyph))))

(defun yeah-selftest--frame-geometry ()
  "Return the geometry the windows of the selected frame stand in.
The columns and the lines of the root window, the frame's pixels, and
one row per live window: its buffer, its side, its slot and its size.
The keyboard's share is not measured here: the person runs the report
twice, with the keyboard closed and with it open, and the two reports
name the two states (stage 0 of the windows plan, 2027-01-01)."
  (let ((root (frame-root-window)))
    (list
     (cons 'root_columns (window-total-width root))
     (cons 'root_lines (window-total-height root))
     (cons 'frame_columns (frame-width))
     (cons 'frame_lines (frame-height))
     (cons 'pixel_width (frame-pixel-width))
     (cons 'pixel_height (frame-pixel-height))
     (cons 'windows
           (vconcat
            (mapcar (lambda (window)
                      (list
                       (cons 'buffer
                             (substring-no-properties
                              (buffer-name (window-buffer window))))
                       (cons 'side
                             (or (window-parameter window 'window-side)
                                 :null))
                       (cons 'slot
                             (or (window-parameter window 'window-slot)
                                 :null))
                       (cons 'columns (window-total-width window))
                       (cons 'lines (window-total-height window))))
                    (window-list)))))))

(defun yeah-selftest--ui-diagnostics ()
  "Return the live UI's display, font, icon and renderer state as a plist."
  (require 'yeah-look nil t)
  (let* ((families (condition-case nil
                       (and (display-graphic-p) (font-family-list))
                     (error nil)))
         (family (if (boundp 'yeah-faces--icon-font-family)
                     yeah-faces--icon-font-family
                   "unbound"))
         (located (yeah-selftest--safe #'yeah-look--locate-icon-font))
         (font-file (and (stringp located)
                         (file-name-absolute-p located)
                         located))
         (nerd (cl-remove-if-not
                (lambda (f) (string-match-p "Nerd\\|Symbols\\|NFM" f))
                families))
         (icon-font-file (and (boundp 'yeah-look--icon-font-file)
                              yeah-look--icon-font-file))
         (icon-policy (if (boundp 'yeah-icons)
                          (format "%s" yeah-icons)
                        "unbound")))
    (list
     (cons 'schema_version 1)
     (cons 'source yeah-selftest-ui-report-source)
     (cons 'timestamp (format-time-string "%Y-%m-%dT%H:%M:%SZ" nil t))
     (cons 'report_path (yeah-selftest--ui-report-path))
     (cons 'external_report_path
           (if-let ((external (yeah-selftest--external-report-path)))
               external
             :null))
     (cons 'emacs_version (format "%s" emacs-version))
     (cons 'window_system (format "%s" (or (window-system) "none")))
     (cons 'display_graphic_p (yeah-selftest--json-bool (display-graphic-p)))
     (cons 'display_multi_font_p
           (yeah-selftest--json-bool (display-multi-font-p)))
     (cons 'android_build_p
           (yeah-selftest--json-bool
            (yeah-selftest--safe #'yeah-faces--android-build-p)))
     (cons 'icon_policy icon-policy)
     (cons 'icon_font_family (format "%s" family))
     (cons 'font_family_count (length families))
     (cons 'font_family_in_list (if (member family families) t :false))
     (cons 'nerd_families (vconcat nerd))
     (cons 'font_file (if font-file font-file :null))
     (cons 'font_file_exists (if (and font-file (file-regular-p font-file))
                                 t :false))
     (cons 'font_file_registered
           (yeah-selftest--json-value icon-font-file))
     (cons 'font_ready_p
           (yeah-selftest--json-bool
            (yeah-selftest--safe #'yeah-faces--android-font-ready-p)))
     (cons 'icon_running (yeah-selftest--glyph 'running))
     (cons 'icon_success (yeah-selftest--glyph 'success))
     (cons 'icon_grants (yeah-selftest--glyph 'grants))
     (cons 'char_displayable_e0b4
           (yeah-selftest--json-value
            (yeah-selftest--safe #'char-displayable-p #xe0b4)))
     (cons 'product_placement
           (if (and (boundp 'yeah-product-placement)
                    yeah-product-placement)
               (format "%s" yeah-product-placement)
             "unbound"))
     (cons 'journal_bookkeeping
           (if (and (boundp 'yeah-journal-bookkeeping)
                    yeah-journal-bookkeeping)
               (format "%s" yeah-journal-bookkeeping)
             "unbound"))
     (cons 'journal_default_view
           (if (and (boundp 'yeah-journal-default-view)
                    yeah-journal-default-view)
               (format "%s" yeah-journal-default-view)
             "unbound"))
     (cons 'journal_preset
           (if (and (boundp 'yeah-journal-preset)
                    yeah-journal-preset)
               (format "%s" yeah-journal-preset)
             "unbound"))
     (cons 'journal_profile
           (if (fboundp 'yeah-journal-profile)
               (yeah-journal-profile)
             :null))
     (cons 'product_refresh_interval
           (if (and (boundp 'yeah-product-refresh-interval)
                    (numberp yeah-product-refresh-interval))
               yeah-product-refresh-interval
             :null))
     (cons 'frame_geometry (yeah-selftest--frame-geometry)))))

(defun yeah-selftest-write-ui-diagnostics ()
  "Write the live UI's diagnostic report for the service/agent to read.
The report is written atomically to `ui-diagnostics.json' under
`yeah-data-home' and, on Android, mirrored to the app-specific external
directory for an ADB operator.  The primary path is returned.  This
must run in the UI Emacs: the service is headless and its display/font
state cannot answer for the phone's journal."
  (interactive)
  (require 'json)
  (let* ((path (yeah-selftest--ui-report-path))
         (external (yeah-selftest--external-report-path))
         (report (yeah-selftest--ui-diagnostics))
         (write (lambda (target)
                  (let* ((tmp (concat target ".tmp"))
                         (coding-system-for-write 'utf-8-unix))
                    (make-directory (file-name-directory target) t)
                    (with-temp-file tmp
                      (set-buffer-multibyte nil)
                      (insert (json-serialize report
                                              :null-object :null
                                              :false-object :false))
                      (insert "\n"))
                    (ignore-errors (set-file-modes tmp #o600))
                    (rename-file tmp target t)))))
    (funcall write path)
    (when (and external (not (equal external path)))
      (ignore-errors (funcall write external)))
    (message (yeah-tr "The UI report was saved: %s") path)
    path))

;;;; The probes

(defun yeah-selftest--pass (detail) (list :status 'pass :detail detail))
(defun yeah-selftest--fail (detail) (list :status 'fail :detail detail))
(defun yeah-selftest--unknown (detail) (list :status 'unknown :detail detail))
(defun yeah-selftest--manual (detail) (list :status 'manual :detail detail))

(defun yeah-selftest--probe-menu-window ()
  "The menu opens below the origin and never replaces it."
  (let* ((origin (get-buffer-create "*scratch*"))
         (ow (selected-window)))
    (set-window-buffer ow origin)
    (unwind-protect
        (progn
          (yeah-touch--command-menu-open
           (yeah-tr "Menu")
           (list (cons (yeah-tr "Test") (list (cons (yeah-tr "Probe") #'ignore))))
           origin)
          (let ((menu (get-buffer "*Yeah меню*")))
            (cond
             ((not (buffer-live-p menu))
              (yeah-selftest--fail "menu buffer was not created"))
             ((not (eq (window-buffer ow) origin))
              (yeah-selftest--fail "menu replaced the origin window"))
             ((let ((mw (get-buffer-window menu)))
                (and (window-live-p mw)
                     (eq (window-parameter mw 'window-side) 'bottom)
                     (not (eq mw ow))))
              (yeah-selftest--pass "menu is a bottom side window; origin kept"))
             (t (yeah-selftest--fail "menu is not a bottom side window")))))
      (yeah-touch--menu-close)
      (when (get-buffer "*Yeah меню*") (kill-buffer "*Yeah меню*")))))

(defun yeah-selftest--probe-menu-cross ()
  "The menu header carries one cross bound to the window close."
  (yeah-touch--command-menu-open
   (yeah-tr "Menu")
   (list (cons (yeah-tr "Test") (list (cons (yeah-tr "Probe") #'ignore))))
   nil)
  (unwind-protect
      (let* ((menu (get-buffer "*Yeah меню*"))
             (hs (with-current-buffer menu
                   (if (listp header-line-format)
                       (apply #'concat
                              (mapcar (lambda (p) (if (stringp p) p ""))
                                      header-line-format))
                     header-line-format)))
             (text (substring-no-properties hs))
             (bound nil) (i 0))
        (while (< i (length hs))
          (let ((km (get-text-property i 'keymap hs)))
            (when (and km (keymapp km)
                       (eq (lookup-key km [header-line mouse-1])
                           #'yeah-touch--menu-close))
              (setq bound t)))
          (setq i (1+ i)))
        (cond
         ((string-match-p (yeah-tr "Close") text)
          (yeah-selftest--fail (yeah-tr "header carries the word Close")))
         ((not bound)
          (yeah-selftest--fail "cross is not bound to the menu close"))
         (t (yeah-selftest--pass "one cross, bound to the window close"))))
    (yeah-touch--menu-close)
    (when (get-buffer "*Yeah меню*") (kill-buffer "*Yeah меню*"))))

(defun yeah-selftest--probe-session-list ()
  "The session list creates a session from a body button, not a header plus."
  (require 'yeah-session-list nil t)
  (if (not (fboundp 'yeah-session-list--populate))
      (yeah-selftest--unknown "session list is not loaded")
    (let ((buf (get-buffer-create "*selftest-sessions*"))
          (result nil))
      (with-current-buffer buf
        (yeah-session-list-mode)
        (setq yeah-session-list--root "/tmp")
        (yeah-session-list--populate
         (list (list :id "s" :title "T" :status 'completed :mtime nil)))
        (let ((body (buffer-substring-no-properties (point-min) (point-max)))
              (header (if (listp header-line-format)
                          (mapconcat (lambda (p) (if (stringp p) p ""))
                                     header-line-format "")
                        header-line-format)))
          (setq result
                (cond
                 ((not (string-match-p
                        (yeah-touch--label-key (yeah-tr "New session"))
                        body))
                  (yeah-selftest--fail (yeah-tr "body misses the New session button")))
                 ((string-match-p (yeah-tr "New") header)
                  (yeah-selftest--fail "header still carries the new button"))
                 (t (yeah-selftest--pass
                     "new-session is a body button; header refresh+cross"))))))
      (kill-buffer buf)
      result)))

(defun yeah-selftest--probe-toolbar ()
  (yeah-tr "The bar carries Logs, Back and Forward.")
  (let ((map (yeah-touch--build-tool-bar-map)))
    (if (and (lookup-key map [logs])
             (lookup-key map [back])
             (lookup-key map [forward]))
        (yeah-selftest--pass (yeah-tr "bar carries Logs, Back, Forward"))
      (yeah-selftest--fail (yeah-tr "bar misses one of Logs/Back/Forward")))))

(defun yeah-selftest--probe-logs ()
  (yeah-tr "The logs button opens three views: Messages, Errors, Warnings.")
  (require 'yeah-logs nil t)
  (if (and (fboundp 'yeah-logs--kinds)
           (= 3 (length (yeah-logs--kinds)))
           (fboundp 'yeah-logs-show))
      (yeah-selftest--pass "Messages, Errors, Warnings")
    (yeah-selftest--fail "the three logs views are missing")))

(defun yeah-selftest--probe-scroll-hints ()
  "The hint set names the finger's scroll command; no ghost function."
  (require 'yeah-scroll nil t)
  (cond
   ((not (boundp 'yeah-scroll-hints--scroll-commands))
    (yeah-selftest--unknown "scroll hints are not loaded"))
   ((and (memq 'touch-screen-scroll yeah-scroll-hints--scroll-commands)
         (not (fboundp 'set-frame-buffer)))
    (yeah-selftest--pass "finger scroll named; no ghost set-frame-buffer"))
   (t (yeah-selftest--fail "hint set misses touch-screen-scroll"))))

(defun yeah-selftest--probe-composer ()
  "The composer's Send is a real button inside the field."
  (require 'yeah-compose nil t)
  (let ((send (and (fboundp 'yeah-compose--send-button)
                   (yeah-compose--send-button))))
    (if (and (stringp send) (string-match-p (yeah-tr "Send") send))
        (yeah-selftest--pass "Send is a button in the field")
      (yeah-selftest--fail "composer Send button is missing"))))

(defun yeah-selftest--probe-approval-tap ()
  "The dressed approval state keeps its tap road off index zero."
  (require 'yeah-look nil t)
  (if (not (fboundp 'yeah-look--state-props))
      (yeah-selftest--unknown "the dressed mode line is not loaded")
    (let ((props (ignore-errors (yeah-look--state-props 'awaiting-approval 1))))
      (cond
       ((null props)
        (yeah-selftest--unknown "no live run to read the state from"))
       ((plist-get props 'keymap)
        (yeah-selftest--pass "approval state keeps its tap road"))
       (t (yeah-selftest--fail "approval state lost its keymap"))))))

(defun yeah-selftest--probe-icons ()
  "The decoration font is registered so the journal icons draw."
  (let ((ready (ignore-errors (yeah-faces--android-font-ready-p))))
    (cond
     ((not (featurep 'android))
      (yeah-selftest--unknown "not an Android build"))
     (ready (yeah-selftest--pass "decoration font registered; icons draw"))
     (t (yeah-selftest--fail
         (yeah-tr "font NOT in font-family-list; open \"Font\" for the gates"))))))

(defun yeah-selftest--probe-agents ()
  "The delegate presets ride the payload."
  (require 'yeah-agent nil t)
  (let ((dirs (and (boundp 'yeah-agent-directories) yeah-agent-directories)))
    (if (and dirs (cl-some (lambda (d)
                             (file-directory-p (expand-file-name d)))
                           dirs))
        (yeah-selftest--pass "agent preset directories present")
      (yeah-selftest--unknown "no agent preset directory found"))))

(defun yeah-selftest--probes ()
  "Return the automatic probes: name and probe function.
The names are literal keys of the catalog, translated at render."
  (list (cons (yeah-tr "Menu: bottom window, never replaces the screen") #'yeah-selftest--probe-menu-window)
        (cons (yeah-tr "Menu: one cross, no Close word") #'yeah-selftest--probe-menu-cross)
        (cons (yeah-tr "Session list: New session in the body") #'yeah-selftest--probe-session-list)
        (cons (yeah-tr "Toolbar: Logs, Back, Forward") #'yeah-selftest--probe-toolbar)
        (cons (yeah-tr "Logs: three views") #'yeah-selftest--probe-logs)
        (cons (yeah-tr "Scroll hints: the finger command") #'yeah-selftest--probe-scroll-hints)
        (cons (yeah-tr "Composer: Send in the field") #'yeah-selftest--probe-composer)
        (cons (yeah-tr "Approval: tap from the word") #'yeah-selftest--probe-approval-tap)
        (cons (yeah-tr "Icons: font readiness") #'yeah-selftest--probe-icons)
        (cons (yeah-tr "Delegate: agent presets") #'yeah-selftest--probe-agents)))

(defun yeah-selftest--manual-checks ()
  "Return the manual checks: name and instruction.
The constructor `yeah-selftest--manual' (status plist) keeps its
name; this list is the checks themselves."
  (list (cons (yeah-tr "C-\\ layout and Cyrillic")
              (yeah-tr "Type Russian text in the composer: the first letters must not be dead."))
        (cons (yeah-tr "Fling smoothness")
              (yeah-tr "Make a long swipe across the journal: the window must scroll, without an error."))
        (cons (yeah-tr "Sidebar: no vibration")
              (yeah-tr "Open the session list and move a finger: the phone must not buzz."))))

(defun yeah-selftest--run (fn)
  "Run probe FN, turning any error into a fail with its message."
  (condition-case err
      (funcall fn)
    (error (yeah-selftest--fail
            (format "error: %s" (error-message-string err))))))

(defun yeah-selftest--status-word (status)
  (pcase status
    ('pass "OK  ")
    ('fail "FAIL")
    ('unknown "?   ")
    ('manual (yeah-tr "MAN "))
    (_ "?   ")))

(defun yeah-selftest--report ()
  "Run every probe and return the copyable report text."
  (let ((results (mapcar (lambda (p)
                           (cons (car p) (yeah-selftest--run (cdr p))))
                         (yeah-selftest--probes)))
        (pass 0) (fail 0))
    (dolist (r results)
      (pcase (plist-get (cdr r) :status)
        ('pass (setq pass (1+ pass)))
        ('fail (setq fail (1+ fail)))))
    (concat
     (propertize "Yeah self-test\n" 'face 'yeah-faces-user-heading)
     (format "%s · Emacs %s\n"
             (format-time-string "%Y-%m-%d %H:%M") emacs-version)
     (format (yeah-tr "auto: %d OK, %d FAIL of %d\n\n")
             pass fail (length results))
     (mapconcat
      (lambda (r)
        (format "[%s] %s\n    %s\n"
                (yeah-selftest--status-word (plist-get (cdr r) :status))
                (car r) (plist-get (cdr r) :detail)))
      results "\n")
     (yeah-tr "\nManual checks:\n")
     (mapconcat (lambda (m) (format (yeah-tr "[MAN] %s\n    %s\n") (car m) (cdr m)))
                (yeah-selftest--manual-checks) "\n")
     (yeah-tr "\nPress \"Copy\" and send the report to the chat.\n"))))

;;;; The screens

(defvar-local yeah-selftest--origin nil
  "The buffer a self-test screen was opened over.")

(defun yeah-selftest--render (buffer title refresh insert-fn)
  "Render BUFFER as a read-only screen titled TITLE.
INSERT-FN returns the report text; it runs isolated from the screen's
window and buffer so the probes' window traffic cannot disturb the
screen.  REFRESH re-runs it; a cross returns to the origin."
  (let ((text (save-window-excursion
                (save-current-buffer (funcall insert-fn)))))
    (with-current-buffer buffer
      (special-mode)
      (yeah-faces-adopt)
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert text))
      (setq-local header-line-format
                  (concat
                   (propertize title 'face 'mode-line-emphasis)
                   (yeah-touch--header-action-button
                    'refresh (yeah-tr "Refresh") refresh)
                   (yeah-touch--header-action-button
                    'copy (yeah-tr "Copy") #'yeah-selftest-copy)
                   (yeah-touch--header-action-button
                    'save (yeah-tr "Save")
                    #'yeah-selftest-write-ui-diagnostics)
                   (yeah-touch--close-button #'yeah-selftest-close nil 5)))
      (goto-char (point-min))))
  (yeah-layout-show buffer t)
  buffer)

(defun yeah-selftest-copy ()
  "Copy the current self-test report to the kill ring for the chat."
  (interactive)
  (kill-new (buffer-string))
  (message (yeah-tr "The report is copied — paste it into the chat")))

(defun yeah-selftest-close ()
  "Return from a self-test screen to the screen that opened it."
  (interactive)
  (let ((origin yeah-selftest--origin)
        (self (current-buffer)))
    (if (and (buffer-live-p origin) (not (eq origin self)))
        (progn (yeah-layout-show origin t) (kill-buffer self))
      (bury-buffer))))

(defun yeah-selftest-refresh ()
  "Re-run the probes in the current self-test buffer."
  (interactive)
  (let ((text (save-window-excursion
                (save-current-buffer (yeah-selftest--report)))))
    (let ((inhibit-read-only t))
      (erase-buffer)
      (insert text)
      (goto-char (point-min))))
  (message (yeah-tr "The tests were refreshed")))

;;;###autoload
(defun yeah-selftest-run ()
  "Run the on-device feature probes and show the copyable report."
  (interactive)
  (let* ((buffer (get-buffer-create "*Yeah тесты*"))
         (origin (unless (equal (buffer-name (current-buffer)) "*Yeah тесты*")
                   (current-buffer))))
    (with-current-buffer buffer
      (setq-local yeah-selftest--origin origin))
    (yeah-selftest--render buffer (yeah-tr "Tests") #'yeah-selftest-refresh
                         #'yeah-selftest--report)))

(defun yeah-selftest-font-refresh ()
  "Recompute the font diagnostic in the current buffer."
  (interactive)
  (let ((text (save-window-excursion
                (save-current-buffer (yeah-selftest--font-report)))))
    (let ((inhibit-read-only t))
      (erase-buffer)
      (insert text)
      (goto-char (point-min))))
  (message (yeah-tr "The font diagnostics were refreshed")))

;;;###autoload
(defun yeah-selftest-font ()
  "Open the Nerd Font readiness diagnostic as a tappable screen."
  (interactive)
  (let* ((buffer (get-buffer-create "*Yeah шрифт*"))
         (origin (unless (equal (buffer-name (current-buffer)) "*Yeah шрифт*")
                   (current-buffer))))
    (with-current-buffer buffer
      (setq-local yeah-selftest--origin origin))
    (yeah-selftest--render buffer (yeah-tr "Font") #'yeah-selftest-font-refresh
                         #'yeah-selftest--font-report)))

(provide 'yeah-selftest)
;;; yeah-selftest.el ends here
