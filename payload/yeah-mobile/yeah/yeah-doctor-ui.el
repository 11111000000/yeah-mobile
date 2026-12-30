;;; yeah-doctor-ui.el --- actionable Yeah diagnostics -*- lexical-binding: t; -*-

;; Copyright (C) 2026  Petr Kosov
;;
;; Part of Yeah.

;;; Commentary:
;;
;; Doctor explains whether Yeah can run and what the person can do next.
;; It never prints a backend object, an API key, or auth-source data.

;;; Code:

(require 'cl-lib)
(require 'yeah-i18n)
(require 'subr-x)
(require 'yeah-faces)
(require 'yeah-gptel)
(require 'yeah-input)
(require 'yeah-layout)
(require 'yeah-result)
(require 'yeah-service)
(require 'yeah-service-ui)
(require 'yeah-touch)
(require 'yeah-selftest)

(defgroup yeah-doctor-ui nil
  "The Yeah diagnostic interface."
  :group 'yeah)

(defun yeah-doctor-ui--data-home ()
  "Return Yeah's durable data directory without printing its contents."
  (if (boundp 'yeah-data-home)
      yeah-data-home
    (expand-file-name "yeah/" user-emacs-directory)))

(defun yeah-doctor-ui--version-ok-p ()
  "Return non-nil when the running Emacs is supported."
  (not (version< emacs-version "30.2")))

(defvar yeah-doctor-ui-cgroup-root "/sys/fs/cgroup"
  "Root of the cgroup v2 filesystem the doctor reads.
The variable names the root so a check can hand the doctor a tree of
fake cgroup files; the default is the root of the host.")

(defvar yeah-doctor-ui-self-cgroup "/proc/self/cgroup"
  "The file that names the cgroup of this Emacs process.
A check hands the doctor a fake file of the same shape.")

(defun yeah-doctor-ui--cgroup-path ()
  "Return the path of the cgroup of this Emacs, or nil when it names none.
The file of cgroup v2 holds lines of the shape ID:KEYWORDS:PATH; the
path of the last line is the cgroup of the process."
  (condition-case nil
      (with-temp-buffer
        (insert-file-contents yeah-doctor-ui-self-cgroup)
        (let* ((lines (split-string (buffer-string) "\n" t))
               (line (and lines (car (last lines)))))
          (when (and line (string-match "\\`[0-9]+:[^:]*:\\(.*\\)\\'" line))
            (let ((path (match-string 1 line)))
              (and (stringp path)
                   (not (string-empty-p path))
                   path)))))
    (error nil)))

(defun yeah-doctor-ui--cgroup-number (path)
  "Return the number stored in the file at PATH, or nil when there is none."
  (condition-case nil
      (with-temp-buffer
        (insert-file-contents path)
        (let ((text (string-trim (buffer-string))))
          (and (string-match-p "\\`[0-9]+\\'" text)
               (string-to-number text))))
    (error nil)))

(defun yeah-doctor-ui--cgroup-gib (bytes)
  "Return BYTES as a Gibibyte number with one decimal."
  (/ bytes 1073741824.0))

(defun yeah-doctor-ui--cgroup-report ()
  "Return the memory report of the cgroup of this Emacs as a plist.
The cgroup of the service is shared with the rest of the orchestrator:
the doctor does not own the memory of the host, it names the room the
harness lives in.  The report carries `:status', `:detail' and, when
the room is near its high bound, an `:action'."
  (let* ((path (yeah-doctor-ui--cgroup-path))
         (directory (and path
                         (not (string-empty-p path))
                         (expand-file-name
                          (string-remove-prefix "/" path)
                          yeah-doctor-ui-cgroup-root)))
         (current (and directory
                       (file-exists-p (expand-file-name "memory.current"
                                                        directory))
                       (yeah-doctor-ui--cgroup-number
                        (expand-file-name "memory.current" directory))))
         (high (and directory
                    (file-exists-p (expand-file-name "memory.high"
                                                     directory))
                    (yeah-doctor-ui--cgroup-number
                     (expand-file-name "memory.high" directory))))
         (max (and directory
                   (file-exists-p (expand-file-name "memory.max"
                                                    directory))
                   (yeah-doctor-ui--cgroup-number
                    (expand-file-name "memory.max" directory)))))
    (cond
     ((not (and path current))
      (list :status :unavailable
            :detail "The cgroup of this Emacs is not readable"))
     ((and (numberp high) (> high 0) (>= current (* 0.9 high)))
      (list :status :action
            :detail (format "Cgroup %s: %.1f GiB of %.1f GiB high (%d%%)"
                            path
                            (yeah-doctor-ui--cgroup-gib current)
                            (yeah-doctor-ui--cgroup-gib high)
                            (round (* 100 (/ current (float high)))))
            :action "The cgroup is near its high bound; other processes share it"))
     (t
      (list :status :ok
            :detail (format "Cgroup %s: %.1f GiB%s%s"
                            path
                            (yeah-doctor-ui--cgroup-gib current)
                            (if (and (numberp high) (> high 0))
                                (format " of %.1f GiB high"
                                        (yeah-doctor-ui--cgroup-gib high))
                              "")
                            (if (and (numberp max) (> max 0))
                                (format ", %.1f GiB max"
                                        (yeah-doctor-ui--cgroup-gib max))
                              "")))))))

(defun yeah-doctor-ui--directory-status (directory)
  "Return the status of DIRECTORY as a plist."
  (cond ((not (stringp directory))
         (list :status :unavailable :detail "Directory is not configured"))
        ((not (file-directory-p directory))
         (list :status :unavailable :detail "Directory does not exist"))
        ((not (file-writable-p directory))
         (list :status :action :detail "Directory is not writable"))
        (t (list :status :ok :detail "Directory is writable"))))

(defun yeah-doctor-ui--report ()
  "Return every diagnostic of the doctor as a list of plists.
Each check has `:name', `:status', `:detail' and optional `:action'."
  (let ((checks nil))
    (cl-labels ((add (name status detail &optional action)
               (push (list :name name :status status :detail detail
                           :action action)
                     checks)))
      (add "Emacs"
           (if (yeah-doctor-ui--version-ok-p) :ok :action)
           (format "Emacs: %s" emacs-version)
           (and (not (yeah-doctor-ui--version-ok-p))
                "Yeah requires Emacs 30.2 or newer"))
      (let ((gptel
             (condition-case err
                 (if (yeah-gptel-check-contract) :ok :action)
               (user-error (error-message-string err)))))
        (add "gptel"
             (if (eq gptel :ok) :ok :action)
             (if (eq gptel :ok)
                 (format "supported gptel %s" gptel-version)
               (format "%s" gptel))
             (and (not (eq gptel :ok))
                  "Configure a supported gptel version, then run M-x yeah-doctor")))
      (add "Model backend"
           (if (and (boundp 'gptel-backend) gptel-backend) :ok :action)
           (if (and (boundp 'gptel-backend) gptel-backend)
               "A backend is configured"
             "No backend is configured")
           "This Emacs serves the attached placement; M-x yeah runs the agent in a clean service Emacs whose model comes from yeah-service-init-file (M-x yeah-configure-model creates one)")
      (add "Model"
           (if (and (boundp 'gptel-model) gptel-model) :ok :action)
           (if (and (boundp 'gptel-model) gptel-model)
               "A model is configured"
             "No model is configured")
           "M-x yeah takes the model from the service init file, not from this Emacs")
      (let* ((file (bound-and-true-p yeah-service-init-file))
             (ok (and (stringp file) (file-exists-p file))))
        (add "Service model init"
             (if ok :ok :action)
             (if ok
                 (format "Service init file: %s" file)
               "No service init file is set: the service starts clean with no model")
             (and (not ok)
                  "Run M-x yeah-configure-model to create one; it sets yeah-service-init-file")))
      (dolist (item
               (list (list "Session data" (yeah-doctor-ui--data-home))
                     (list "Pending input" yeah-input-directory)
                     (list "Output artifacts" yeah-result-artifact-directory)))
        (let ((report (yeah-doctor-ui--directory-status (cadr item))))
          (add (car item)
               (plist-get report :status)
               (plist-get report :detail)
               (and (not (eq (plist-get report :status) :ok))
                    "Choose a writable data directory"))))
      (if (featurep 'android)
          ;; The Android image carries one Emacs, and the placement of
          ;; the phone is the attached one: there is no second Emacs to
          ;; find, and naming its absence as an action confused the
          ;; doctor of the live run of 2026-12-19.
          (add "Service Emacs"
               :na
               "Attached placement: no service Emacs applies on Android")
        (add "Service Emacs"
             (if (and (file-executable-p yeah-service-emacs)
                      (fboundp 'make-network-process))
                 :ok :action)
             (if (file-executable-p yeah-service-emacs)
                 (format "%s is executable" yeah-service-emacs)
               "No executable service Emacs was found")
             (unless (and (file-executable-p yeah-service-emacs)
                          (fboundp 'make-network-process))
               "Set yeah-service-emacs or install Emacs 30.2")))
      (if (featurep 'android)
          ;; Android exposes no cgroup of the process: the memory of the
          ;; app is the OS's business, and the check has no file to read.
          (add "Cgroup memory"
               :na
               "Android manages the memory of the app; no cgroup is exposed")
        (let ((report (yeah-doctor-ui--cgroup-report)))
          (add "Cgroup memory"
               (plist-get report :status)
               (plist-get report :detail)
               (plist-get report :action))))
      ;; The icons check names the real gate on the phone: the journal
      ;; icons draw only when the bundled decoration family registered
      ;; (the owner walk of 2026-12-29).  «Шрифт» opens every gate.
      (let* ((nerd (or (featurep 'nerd-icons) (locate-library "nerd-icons")))
             (ready (ignore-errors (yeah-faces--android-font-ready-p))))
        (add "Icons"
             (if (and (featurep 'android) (not ready)) :warning :ok)
             (format "nerd-icons %s · decoration font %s"
                     (if nerd "available" "absent")
                     (if ready "ready" "not in font-family-list"))
             (and (featurep 'android) (not ready)
                  (yeah-tr "Tap \"Font\" in the header for the full readiness report"))))
      (let* ((map (default-value 'tool-bar-map))
             (items 0))
        (when (keymapp map)
          (map-keymap (lambda (_e _b) (setq items (1+ items))) map))
        (add "Touch activation"
             (if (and (boundp 'yeah-touch--errors) yeah-touch--errors)
                 :warning
               :ok)
             (if (and (boundp 'yeah-touch--errors) yeah-touch--errors)
                 (mapconcat #'identity (reverse yeah-touch--errors) " | ")
               "Every activation step ran clean"))
        (let ((native-on (and (boundp 'tool-bar-mode) tool-bar-mode)))
          (add "Tool bar"
               (if (and native-on (> items 0)) :ok :action)
               (format "mode %s · map items %d"
                       (if native-on "on" "off") items)
               (and (not (and native-on (> items 0)))
                    "The native bar needs its mode on and a map with items")))
        (add "Tool bar frame"
             (if (> (or (frame-parameter nil 'tool-bar-lines) 0) 0)
                 :ok :action)
             (format "mode %s · position %s · frame lines %s · map items %s"
                     (if (and (boundp 'tool-bar-mode) tool-bar-mode)
                         "on" "off")
                     (or (frame-parameter nil 'tool-bar-position) "default")
                     (or (frame-parameter nil 'tool-bar-lines) 0)
                     items)
             "The probe of 2026-12-21: lines 0 with mode on means the frame holds no tool-bar window at all -- the port's rendering side; lines above 0 with an empty screen name a draw that never reaches the pixels"))
      (add "Debrief"
           :ok
           "M-x yeah-debrief reports recent errors and stalls as one copyable report")
      (nreverse checks))))

(defun yeah-doctor-ui--status-label (status)
  "Return a readable label and face for STATUS."
  (pcase status
    (:ok (cons "OK" 'yeah-faces-success))
    (:action (cons "ACTION NEEDED" 'yeah-faces-warning))
    (:unavailable (cons "UNAVAILABLE" 'yeah-faces-metadata))
    (:warning (cons "WARNING" 'yeah-faces-warning))
    (:error (cons "ERROR" 'yeah-faces-error))
    (_ (cons "UNKNOWN" 'yeah-faces-metadata))))

(defun yeah-doctor-ui--render (checks)
  "Return the rendered diagnostic report of the doctor.
CHECKS are the diagnostics that were run."
  (concat
   (propertize "Yeah Doctor\n\n" 'face 'yeah-faces-user-heading)
   "No API keys or secrets are printed.\n\n"
   (mapconcat
    (lambda (check)
      (let* ((status (plist-get check :status))
             (label (yeah-doctor-ui--status-label status))
             (action (plist-get check :action)))
        (concat
         ;; The text leads and the verdict follows: the walk of
         ;; 2026-12-21 read the status before it knew which check
         ;; the status was about.
         (format "%s\n" (plist-get check :name))
         (propertize (format "  — %s\n" (car label)) 'face (cdr label))
         (format "  %s\n" (plist-get check :detail))
         (when action
           (format "  Next: %s\n" action))
         "\n")))
    checks
    "\n")))

(defvar yeah-doctor-ui-mode-map
  (make-sparse-keymap)
  "Keymap for `yeah-doctor-ui-mode'.")

(define-derived-mode yeah-doctor-ui-mode special-mode "Yeah-Doctor"
  "Show Yeah's local diagnostics."
  (setq-local buffer-read-only t)
  (visual-line-mode 1)
  (yeah-faces-adopt))

(defvar yeah-doctor-ui--origin nil
  "The buffer the doctor report was opened over.")

(defun yeah-doctor-ui--render-buffer (buffer)
  "Render the current doctor report into BUFFER."
  (let ((position (with-current-buffer buffer (point))))
    (with-current-buffer buffer
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert (yeah-doctor-ui--render (yeah-doctor-ui--report)))
        (goto-char (min position (point-max)))))))

(defun yeah-doctor-ui-refresh ()
  "Recompute the diagnostic report in the current doctor buffer."
  (interactive)
  (unless (derived-mode-p 'yeah-doctor-ui-mode)
    (user-error "Not in the Yeah Doctor buffer"))
  (yeah-doctor-ui--render-buffer (current-buffer))
  (message (yeah-tr "Diagnostics refreshed")))

(defun yeah-doctor-ui-close ()
  "Return from the doctor report to the screen that opened it."
  (interactive)
  (let ((origin yeah-doctor-ui--origin)
        (self (current-buffer)))
    (if (and (buffer-live-p origin)
             (not (eq origin self)))
        (progn
          (yeah-layout-show origin t)
          (kill-buffer self))
      (message (yeah-tr "Diagnostics opened without a previous screen")))))

;;;###autoload
(defun yeah-doctor-ui-open ()
  "Open Yeah's local diagnostic report."
  (let* ((buffer (get-buffer-create "*Yeah Doctor*"))
         (origin (unless (equal (buffer-name (current-buffer)) "*Yeah Doctor*")
                   (current-buffer))))
    (when origin
      (setq yeah-doctor-ui--origin origin))
    (with-current-buffer buffer
      (yeah-doctor-ui-mode)
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert (yeah-doctor-ui--render (yeah-doctor-ui--report))))
      (let ((closeable (and (buffer-live-p yeah-doctor-ui--origin)
                            (not (eq yeah-doctor-ui--origin buffer)))))
        (setq-local header-line-format
                    (concat
                     (propertize (yeah-tr "Diagnostics") 'face 'mode-line-emphasis)
                     (yeah-touch--header-action-button
                      'refresh (yeah-tr "Refresh")
                      #'yeah-doctor-ui-refresh nil t)
                     ;; The on-device feature probes and the font gate
                     ;; (the owner request of 2026-12-29): a tap runs the
                     ;; battery / the font diagnostic, and the report is
                     ;; copyable into the chat.
                     (yeah-touch--header-action-button
                      'tests (yeah-tr "Tests") #'yeah-selftest-run nil t)
                     (yeah-touch--header-action-button
                      'font (yeah-tr "Font") #'yeah-selftest-font nil t)
                     (when closeable
                       (yeah-touch--close-button
                        #'yeah-doctor-ui-close nil 5)))))
      (goto-char (point-min)))
    ;; the report is read whole: it takes the main window instead of
    ;; sharing it with scratch -- on a 24-row terminal the bottom
    ;; window showed three checks of eleven
    (yeah-layout-show buffer t)
    buffer))

(provide 'yeah-doctor-ui)
;;; yeah-doctor-ui.el ends here
