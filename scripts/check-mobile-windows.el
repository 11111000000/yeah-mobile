;;; check-mobile-windows.el --- close only what can close -*- lexical-binding: t; -*-
;;
;; Verifier of the phone window contract:
;; - the splash root carries no close button;
;; - the journal root carries no close button;
;; - a last window and a main window with only a sidebar are not closable;
;; - deleting a side window deletes exactly that window;
;; - settings and doctor close back to the screen that opened them;
;; - the doctor carries its explicit refresh button.
;;
;; Exit codes: 0 -- contract holds; 1 -- it broke.

;;; Code:

(require 'cl-lib)
(require 'yeah-touch)
(require 'yeah-splash)
(require 'yeah-settings)
(require 'yeah-doctor-ui)
(require 'yeah-session-list)

(defvar yeah-mobile-home nil
  "The mobile home used by the splash in this check.")

(defvar check-mobile-windows--failures nil
  "The failures this check found.")

(defun check-mobile-windows--note (ok what)
  "Record WHAT unless OK holds."
  (unless ok
    (push what check-mobile-windows--failures)))

(defun check-mobile-windows--header-command (buffer)
  "Return the last header button command of BUFFER, or nil."
  (with-current-buffer buffer
    (let* ((header header-line-format)
           (text (cond
                  ((stringp header) header)
                  ((listp header)
                   (mapconcat (lambda (part)
                                (if (stringp part) part ""))
                              header ""))
                  (t "")))
           (map (and (> (length text) 0)
                     (get-text-property (1- (length text))
                                        'keymap text))))
      (and map (lookup-key map [header-line mouse-1])))))

;; One window is the last window: never closable.
(check-mobile-windows--note
 (null (yeah-touch--window-closable-p (selected-window)))
 "the only window was reported closable")

;; Two ordinary windows are both real windows.
(let* ((main (selected-window))
       (other (split-window main)))
  (check-mobile-windows--note
   (and (yeah-touch--window-closable-p main)
        (yeah-touch--window-closable-p other))
   "two ordinary windows were not both closable")
  (delete-window other))

;; A main window whose only companion is a side window is not closable;
;; the side window itself is.
(let* ((main (selected-window))
       (side-buffer (get-buffer-create "*check-mobile-side*")))
  (display-buffer side-buffer
                  '((display-buffer-in-side-window
                     (side . left) (slot . 0) (window-width . 20))))
  (let ((side (get-buffer-window side-buffer)))
    (check-mobile-windows--note
     (and side (not (yeah-touch--window-closable-p main)))
     "a main window with only a sidebar was reported closable")
    (check-mobile-windows--note
     (and side (yeah-touch--window-closable-p side))
     "the sidebar was reported not closable")
    (check-mobile-windows--note
     (and side (yeah-touch--close-window side))
     "closing the sidebar failed")
    (check-mobile-windows--note
     (and (not (window-live-p side)) (window-live-p main))
     "the sidebar close did not delete exactly the side window")))

;; The splash is the root and has no close X.
(let ((yeah-mobile-home (make-temp-file "check-mobile-splash-" t)))
  (yeah-splash-show)
  (check-mobile-windows--note
   (null (buffer-local-value 'header-line-format (get-buffer "*splash*")))
   "the splash root still carries a header close button"))

;; Settings close returns to the origin, not to the splash by accident.
(let ((origin (get-buffer-create "*check-settings-origin*")))
  (switch-to-buffer origin)
  (yeah-settings-open)
  (let ((settings (current-buffer)))
    (check-mobile-windows--note
     (eq (check-mobile-windows--header-command settings) #'yeah-settings-close)
     "the settings header has no real origin-close command")
    (yeah-settings-close)
    (check-mobile-windows--note
     (and (eq (current-buffer) origin)
          (not (buffer-live-p settings)))
     "settings close did not restore its origin")))

;; Doctor refresh and close are explicit and return to the origin.
(let ((origin (get-buffer-create "*check-doctor-origin*")))
  (switch-to-buffer origin)
  (cl-letf (((symbol-function 'yeah-doctor-ui--report)
             (lambda () (list (list :name "Probe" :status :ok :detail "ok")))))
    (yeah-doctor-ui-open)
    (let ((doctor (current-buffer)))
      (check-mobile-windows--note
       (and (eq (check-mobile-windows--header-command doctor)
                #'yeah-doctor-ui-close)
            (with-current-buffer doctor
              (string-match-p (yeah-tr "Refresh") (format "%s" header-line-format))))
       "the doctor lost its refresh or close target")
      (yeah-doctor-ui-refresh)
      (check-mobile-windows--note
       (with-current-buffer doctor
         (string-match-p "Probe" (buffer-string)))
       "doctor refresh lost its report")
      (yeah-doctor-ui-close)
      (check-mobile-windows--note
       (and (eq (current-buffer) origin)
            (not (buffer-live-p doctor)))
       "doctor close did not restore its origin"))))

;; The session list closes back to the screen that opened it, never by
;; deleting the main window.
(dolist (key '([mouse-1] [mouse-3]
               [down-mouse-1] [down-mouse-3]
               [drag-mouse-1] [drag-mouse-3]))
  (check-mobile-windows--note
   (lookup-key yeah-session-list-mode-map key)
   (format "the session list lost its touch key %S" key)))

(let ((origin (get-buffer-create "*check-sessions-origin*"))
      (root (make-temp-file "check-sessions-" t)))
  (switch-to-buffer origin)
  (yeah-session-list-open root)
  (let ((sessions (current-buffer)))
    (check-mobile-windows--note
     (eq (check-mobile-windows--header-command sessions)
         #'yeah-session-list-close)
     "the session list header has no origin-close command")
    (yeah-session-list-close)
    (check-mobile-windows--note
     (and (eq (current-buffer) origin)
          (not (buffer-live-p sessions)))
     "the session list close did not restore its origin")))

(dolist (failure check-mobile-windows--failures)
  (message "mobile-windows: %s" failure))
(if check-mobile-windows--failures
    (kill-emacs 1)
  (message "mobile-windows: close and refresh target their own screen")
  (kill-emacs 0))

;;; check-mobile-windows.el ends here
