;;; yeah-actions.el --- semantic icons of the mobile actions -*- lexical-binding: t; -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.
;;
;; The action registry is the mobile layer's one place that names a
;; glyph for a button.  It extends the kernel icon policy at call time
;; (a temporary kind in `yeah-faces--kind-specs'), so the same
;; `yeah-icons' policy, Android font readiness, faces and advice apply
;; to every action.

;;; Code:

(require 'cl-lib)
(require 'yeah-faces)

(defface yeah-actions-icon
  '((t))
  "Face of an action icon whose stage belongs to its button.
The icon contributes only its font, height and position; its
foreground and background come from the button that holds it.  A
button must not inherit `yeah-faces-press' here: inverse video would
turn the glyph into a separate tile instead of the button's stage.")

(defconst yeah-actions--icons
  '((home . "nf-cod-home")
    (agent . "nf-cod-hubot")
    (sessions . "nf-cod-list_unordered")
    (new-session . "nf-cod-add")
    (settings . "nf-cod-settings_gear")
    (language . "nf-cod-globe")
    (notifications . "nf-cod-bell")
    (long-press . "nf-cod-watch")
    (provider . "nf-cod-server")
    (theme . "nf-cod-paintcan")
    (update . "nf-cod-cloud_download")
    (diagnostics . "nf-cod-pulse")
    (backup . "nf-cod-archive")
    (restore . "nf-cod-history")
    (project . "nf-cod-link_external")
    (model . "nf-cod-server_process")
    (restart . "nf-cod-debug_restart")
    (tests . "nf-cod-beaker")
    (font . "nf-cod-text_size")
    (copy . "nf-cod-copy")
    (save . "nf-cod-save")
    (send . "nf-cod-send")
    (stop . "nf-cod-debug_stop")
    (warning . "nf-cod-warning")
    (error . "nf-cod-error")
    (menu . "nf-cod-menu")
    (permission . "nf-cod-shield")
    (back . "nf-cod-arrow_left")
    (forward . "nf-cod-arrow_right")
    (refresh . "nf-cod-refresh")
    (close . "nf-cod-close")
    (key . "nf-cod-key")
    (write . "nf-cod-edit")
    (logs . "nf-cod-output")
    (record . "nf-cod-open_preview"))
  "Action id to codicon name.
Every name is carried by Symbols Nerd Font Mono in the shipped APK.")

(defun yeah-actions-icon (action &optional face)
  "Return the icon of ACTION in FACE, or nil when the policy refuses.
The action is added as a temporary kind to the kernel registry, so
the one icon policy and the mobile family advice answer for it.  A
pressed-stage face is not inherited: the button already paints that
stage, and the glyph must take the button's own foreground and
background."
  (let* ((name (cdr (assq action yeah-actions--icons)))
         (face (if (or (null face) (eq face 'yeah-faces-press))
                   'yeah-actions-icon
                 face)))
    (when name
      (let* ((kind (intern (format "action-%s" action)))
             (spec (list kind :face face :label (symbol-name action)
                         :icon name)))
        (let ((yeah-faces--kind-specs
               (cons spec yeah-faces--kind-specs)))
          (yeah-faces-icon kind face))))))

(defun yeah-actions-label (action label &optional face compact)
  "Return LABEL decorated with ACTION's icon.
With COMPACT non-nil and an available icon, return the icon alone and
keep LABEL in its `help-echo'; otherwise return icon, a space and the
label.  A fontless display keeps LABEL."
  (let ((icon (yeah-actions-icon action (or face 'yeah-actions-icon))))
    (cond
     ((and icon compact)
      ;; Keep the provider's face on the glyph and make the whole
      ;; compact target self-describing in the header line.
      (propertize icon 'help-echo label))
     (icon
      (propertize (concat icon " " label) 'help-echo label))
     (t label))))

(defun yeah-actions-compact-p ()
  "Return non-nil when the current header-line is narrow."
  (and (eq window-system 'android)
       (display-graphic-p)
       (fboundp 'window-width)
       (numberp (window-width))
       (<= (window-width) 64)))

(provide 'yeah-actions)
;;; yeah-actions.el ends here
