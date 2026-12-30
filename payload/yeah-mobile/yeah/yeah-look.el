;;; yeah-look.el --- the dressed mode line of Yeah Mobile -*- lexical-binding: t; -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.
;;
;; Yeah is free software: you can redistribute it and/or modify
;; it under the terms of the Apache License, Version 2.0.

;;; Commentary:
;;
;; The mode line of the phone (i146).  The kernel keeps its pulse
;; plain on purpose -- the owner's decision of 2026-12-24: a person's
;; Emacs may carry its own mode line, and the core owes no fancy
;; paint -- so the dress lives here and nowhere else.  The left stage
;; carries the pulse (the live indicator, the elapsed time, the
;; state); the right stage carries the model and the usage; the space
;; between them is measured against the width of the window, and a
;; narrow phone drops the model before it ever drops the state or the
;; usage.  Each stage closes with the curved powerline half circle of
;; the bundled NerdFont Mono: the cap keeps the stage's background
;; and paints itself with the background of the mode line, so the
;; stage flows into the bar the way water meets the bank.  A display
;; without the font, or `yeah-look-curved' nil, reads the same words
;; in the same order with plain spaces; `yeah-look-dressed' nil
;; returns the kernel's plain pulse whole.

;;; Code:

(require 'cl-lib)
(require 'subr-x)
(require 'yeah-faces)
(require 'yeah-mode-line)

(declare-function nerd-icons-powerline "nerd-icons" (icon-name &rest args))
(declare-function nerd-icons-set-font "nerd-icons" (&optional font-family frame))
(declare-function yeah-mode-line--state "yeah-mode-line" (state &optional pending blink))
(declare-function yeah-mode-line--state-face "yeah-mode-line" (state))
(declare-function yeah-mode-line--usage "yeah-mode-line" (usage))
(declare-function yeah-mobile-model-picker "yeah-touch" ())

(defgroup yeah-look nil
  "The dressed mode line of Yeah Mobile."
  :group 'yeah)

(defcustom yeah-look-dressed t
  "When Yeah Mobile dresses the mode line of the journal.
The kernel keeps the plain pulse (the owner's decision of
2026-12-24, recorded in the parent's UI-VIEWS): the dress is this
bundle's own layer.  nil returns the kernel's pulse whole."
  :type 'boolean
  :group 'yeah-look)

(defcustom yeah-look-curved t
  "When the stages close with curved caps.
The caps are the half circles of the bundled NerdFont Mono.  A
display without the font, or nil, reads the same words in the same
order with plain spaces."
  :type 'boolean
  :group 'yeah-look)

(defconst yeah-look--font-family "Symbols Nerd Font Mono"
  "The family of the NerdFont Mono the APK carries in its fonts.")

(defconst yeah-look--codicon-fallbacks
  '(("nf-cod-thinking" . "nf-cod-lightbulb"))
  "Codicon names absent from the bundled NFM mapped to shipped glyphs.
The codicon table advances faster than the Symbols Nerd Font Mono
that the APK carries; replacing a missing name at the provider
boundary keeps the semantic face and avoids the hex box on the phone.")

(defconst yeah-look--model-map
  (let ((map (make-sparse-keymap)))
    (define-key map [mode-line mouse-1] 'yeah-mobile-model-picker)
    (define-key map [mode-line mouse-3] 'yeah-mobile-model-picker)
    ;; The Android port can deliver a mode-line tap as the raw touch
    ;; events before the mouse translation.  A press is a no-op and the
    ;; release opens the same picker, matching the touch-button road.
    (define-key map [mode-line touchscreen-begin] #'ignore)
    (define-key map [mode-line touchscreen-end] 'yeah-mobile-model-picker)
    map)
  "Keymap that opens the model picker from the model segment.")

(defface yeah-look-stage
  '((((class color) (background light))
     :background "grey78" :foreground "black")
    (((class color) (background dark))
     :background "grey32" :foreground "white"))
  "The neutral stage of the dressed mode line: a filled segment."
  :group 'yeah-look)

(defface yeah-look-stage-live
  '((((class color) (background light))
     :background "#8fb8e8" :foreground "black")
    (((class color) (background dark))
     :background "#2c4560" :foreground "white"))
  "The stage of a run that is alive or waiting."
  :group 'yeah-look)

(defface yeah-look-stage-ok
  '((((class color) (background light))
     :background "#9fce9f" :foreground "black")
    (((class color) (background dark))
     :background "#2d4a2d" :foreground "white"))
  "The stage of a run that finished well."
  :group 'yeah-look)

(defface yeah-look-stage-warn
  '((((class color) (background light))
     :background "#e8b39a" :foreground "black")
    (((class color) (background dark))
     :background "#5c3a28" :foreground "white"))
  "The stage of a refusal, an interruption or an error."
  :group 'yeah-look)

(defvar yeah-look--icon-font-file nil
  "The bundled decoration font file this Emacs found, or nil.
The probe of the icon regression reads it: the gate of `yeah-faces'
asks the family by name, and a font the port has not registered under
that name leaves the gate closed and every icon silent.")

(defun yeah-look--locate-icon-font ()
  "Return the bundled decoration font file, or nil.
The APK ships it as NFM.ttf in the home fonts directory; the kernel
also names SymbolsNerdFontMono-Regular.ttf.  The search walks from the
library directory up to the home the port scans, so a child Emacs
whose `user-emacs-directory' differs still finds the file the app
carries.  The first name that exists wins."
  (let* ((lib (file-name-directory (or (locate-library "yeah-look") "")))
         (names (list "NFM.ttf" yeah-faces-icon-font))
         (dirs (list (expand-file-name "fonts" (getenv "HOME"))
                     (expand-file-name "../../fonts" lib)
                     (expand-file-name "../fonts" lib)
                     (expand-file-name "fonts" lib))))
    (catch 'found
      (dolist (dir dirs)
        (dolist (name names)
          (let ((file (expand-file-name name dir)))
            (when (and file (file-regular-p file))
              (throw 'found file))))))))

(defun yeah-look--register-font ()
  "Register the bundled NerdFont Mono for the icon codepoints.
The APK copies its fonts into the directory the port scans, and the
fontset still needs the family named for the private-use ranges the
powerline shapes live in.  The bundled file is located and remembered
so the icon probe can name what the app actually carries; the fontset
registration is the same road `nerd-icons-set-font' takes."
  (when (display-graphic-p)
    (setq yeah-look--icon-font-file (yeah-look--locate-icon-font))
    (when (fboundp 'nerd-icons-set-font)
      (ignore-errors
        (require 'nerd-icons nil t)
        (nerd-icons-set-font yeah-look--font-family)))))

(defun yeah-look--powerline (name)
  "Return the bare powerline glyph of NAME, or nil.
The glyph is the character alone: the caller paints the curve with
the faces of the stages it joins."
  (when (and yeah-look-curved (display-graphic-p)
             (fboundp 'nerd-icons-powerline))
    (ignore-errors
      (require 'nerd-icons nil t)
      (let ((glyph (nerd-icons-powerline name)))
        (and (stringp glyph) (substring-no-properties glyph))))))

(defun yeah-look--stage (text face &optional props)
  "Return TEXT as a filled stage with FACE and extra PROPS.
PROPS is a property list carried beside the face."
  ;; Append the stage face instead of replacing the faces a nested
  ;; segment brought with it.  The state icon in TEXT carries the
  ;; bundled decoration family; overwriting its face turns it into the
  ;; glyphless box on the phone.
  (let ((string (concat " " text " ")))
    (add-face-text-property 0 (length string) face t string)
    (when props
      (add-text-properties 0 (length string) props string))
    string))

(defun yeah-look--state-stage-face (state)
  "Return the stage FACE of STATE."
  (cl-case (yeah-mode-line--state-face state)
    (yeah-faces-success 'yeah-look-stage-ok)
    ((yeah-faces-warning yeah-faces-error) 'yeah-look-stage-warn)
    (t 'yeah-look-stage-live)))

(defun yeah-look--background (face)
  "Return the background FACE answers on this frame, or the default."
  (or (face-attribute face :background nil 'default) "unspecified"))

(defun yeah-look--cap-right (face)
  "Return the curved cap that closes the stage of FACE to the right.
The half circle keeps the stage's background and paints itself with
the background of the mode line: the stage flows into the bar.  A
plain space when the curve cannot draw."
  (let ((glyph (yeah-look--powerline "nf-ple-right_half_circle_thick")))
    (if (and glyph (not (string-empty-p glyph)))
        (propertize
         glyph
         'face (list :family yeah-look--font-family
                     :background (yeah-look--background face)
                     :foreground (yeah-look--background 'mode-line)))
      " ")))

(defun yeah-look--cap-left (face)
  "Return the curved cap that opens the stage of FACE from the left."
  (let ((glyph (yeah-look--powerline "nf-ple-left_half_circle_thick")))
    (if (and glyph (not (string-empty-p glyph)))
        (propertize
         glyph
         'face (list :family yeah-look--font-family
                     :background (yeah-look--background 'mode-line)
                     :foreground (yeah-look--background face)))
      " ")))

(defun yeah-look--width (parts)
  "Return the display width of the strings of PARTS."
  (apply #'+ (mapcar (lambda (part)
                       (if (stringp part) (string-width part) 0))
                     parts)))

(defun yeah-look--state-text (state pending)
  "Return the word of STATE, naming PENDING questions when they wait."
  (if (and (eq state 'awaiting-approval)
           (numberp pending) (> pending 0))
      (format "%s·%d" state pending)
    (format "%s" (or state "idle"))))

(defun yeah-look--state-props (state pending)
  "Return the interactive properties of the kernel's state word.
A tap on the stage of a waiting approval raises the view the kernel
wired: the dress keeps the road, not only the paint."
  ;; The kernel's word may ride behind a decoration icon (wave i277
  ;; put the icon of the state ahead of the word, and i281 made the
  ;; gate answer on a phone display), so the property is not at index
  ;; zero any more than the word is.  The dress reads the road from
  ;; wherever the kernel put it: the first position that carries the
  ;; property, the same value the word itself wears (the red of
  ;; 2026-12-29: the fixed index answered nil on a graphic display
  ;; and the dressed approval lost the tap that raises the view).
  (let* ((kernel (ignore-errors
                   (yeah-mode-line--state state pending)))
         (keymap (and kernel (get-text-property 0 'keymap kernel)))
         (help (and kernel (get-text-property 0 'help-echo kernel)))
         (pos (and kernel (if (or (null keymap) (null help)) 1 (length kernel)))))
    (while (and kernel (< pos (length kernel)))
      (when (and (null keymap) (get-text-property pos 'keymap kernel))
        (setq keymap (get-text-property pos 'keymap kernel)))
      (when (and (null help) (get-text-property pos 'help-echo kernel))
        (setq help (get-text-property pos 'help-echo kernel)))
      (setq pos (1+ pos)))
    (append (when keymap (list 'keymap keymap))
            (when help (list 'help-echo help)))))

(defun yeah-look--left (state pending glyph elapsed &optional grants blink)
  "Return the left stage of the pulse.
GRANTS and BLINK are the kernel's pulse arguments (wave i242): the
standing grants the person gave, and the bright phase of the blink
of a waiting word.  A waiting stage alternates between its live
stage and the neutral one, the way the kernel's word alternates, so
the question catches the eye without a second timer."
  (let* ((face (if (and (eq state 'awaiting-approval) blink)
                   'yeah-look-stage
                 (yeah-look--state-stage-face state)))
         (text (concat (when glyph (concat glyph " "))
                       (when elapsed (concat elapsed " "))
                       (yeah-look--state-text state pending)
                       (when (and (numberp grants) (> grants 0))
                         (concat " · grant·" (number-to-string grants))))))
    (list (yeah-look--stage text face (yeah-look--state-props state pending))
          (yeah-look--cap-right face))))

(defun yeah-look--model-segment (model)
  "Return MODEL as the pressable model segment of the mode line."
  (when (and model (not (string-empty-p (format "%s" model))))
    (propertize (format "%s" model)
                'face 'yeah-look-stage
                'keymap yeah-look--model-map
                'mouse-face 'highlight
                'help-echo (yeah-tr "Choose a model"))))

(defun yeah-look--right-text (model usage)
  "Return the text of the right stage: MODEL and USAGE."
  (let ((segment (yeah-look--model-segment model)))
    (if segment
        (concat segment
                (propertize " · " 'face 'yeah-look-stage)
                (propertize usage 'face 'yeah-look-stage))
      (propertize usage 'face 'yeah-look-stage))))

(defun yeah-look--compose (view &optional glyph elapsed grants blink)
  "Return the dressed mode-line format of a journal VIEW, or nil."
  (when yeah-look-dressed
    (let* ((status (or (plist-get view :status) '()))
           (state (plist-get status :state))
           (pending (plist-get status :pending-approval-count))
           (session (or (plist-get view :session) '()))
           (model (plist-get session :model))
           (usage (yeah-mode-line--usage (plist-get view :usage)))
           (width (max 20 (window-width)))
           (left (yeah-look--left state pending glyph elapsed grants blink))
           (right-text (yeah-look--right-text model usage))
           (right (list (yeah-look--cap-left 'yeah-look-stage)
                        (yeah-look--stage right-text 'yeah-look-stage)))
           (left-width (yeah-look--width left))
           (right-width (yeah-look--width right)))
      ;; The narrow phone yields the model first, the live indicator
      ;; second; the state and the usage never yield.
      (when (> (+ left-width right-width) (- width 2))
        ;; Keep a compact, still-pressable model segment while the
        ;; long model name yields its tail.
        (setq right-text
              (yeah-look--right-text
               (and model
                    (truncate-string-to-width
                     (format "%s" model) 14 nil nil "…"))
               usage)
              right (list (yeah-look--cap-left 'yeah-look-stage)
                          (yeah-look--stage right-text 'yeah-look-stage))
              right-width (yeah-look--width right)))
      (when (> (+ left-width right-width) (- width 2))
        (setq left (yeah-look--left state pending nil nil grants blink)
              left-width (yeah-look--width left)))
      ;; If even the compact model cannot fit beside the usage, the
      ;; model yields and the usage keeps its whole word: the model
      ;; remains one tap away in the menu and the header strip.
      (when (> (+ left-width right-width) (- width 2))
        (setq right-text (yeah-look--right-text nil usage)
              right (list (yeah-look--cap-left 'yeah-look-stage)
                          (yeah-look--stage right-text 'yeah-look-stage))
              right-width (yeah-look--width right)))
      ;; The last yield: the stage itself truncates.  The pulse never
      ;; overflows the screen it owes its width to.
      (when (> (+ left-width right-width) (- width 2))
        (let* ((room (max 8 (- width left-width 4)))
               (short (truncate-string-to-width right-text room nil nil "…")))
          (setq right (list (yeah-look--cap-left 'yeah-look-stage)
                            (yeah-look--stage short 'yeah-look-stage))
                right-width (yeah-look--width right))))
      (append
       '("")
       left
       (list (make-string (max 1 (- width left-width right-width 1))
                          ?\s))
       right))))

(defun yeah-look--journal (orig view &optional glyph elapsed grants blink width below)
  "Return the dressed mode line of a journal VIEW, or ORIG's pulse.
The dress takes the kernel's whole pulse -- GRANTS, BLINK, WIDTH and
BELOW ride with it since the NANO and the BELOW waves -- and falls
back to it whole."
  (or (yeah-look--compose view glyph elapsed grants blink)
      (funcall orig view glyph elapsed grants blink width below)))

(defun yeah-look--android-font-ready-p ()
  "Return non-nil when Android carries the bundled decoration family.
The port's `char-displayable-p' refuses private-use glyphs the family
draws, so the mobile layer trusts the family by name when it is ready."
  (and (yeah-faces--android-build-p)
       (yeah-faces--android-font-ready-p)))

(defun yeah-look--android-icon-char-p (char)
  "Return non-nil when CHAR is a private-use glyph of the decoration font.
The bundled family carries the Nerd Font private-use range, but not
ordinary geometric markers such as U+25B8; those keep the kernel's
own displayability answer and fall back to text when absent."
  (and (characterp char)
       (>= char #xe000)
       (<= char #xf8ff)))

(defun yeah-look--android-displayable-p (fallback char &optional display)
  "Ask FALLBACK about CHAR, trusting the bundled family for PUA glyphs."
  (or (and (yeah-look--android-font-ready-p)
           (yeah-look--android-icon-char-p char))
      (funcall fallback char display)))

(defun yeah-look--android-icon (original &rest args)
  "Call ORIGINAL with the bundled Android family trusted for icon glyphs.
The kernel's icon gate still asks `char-displayable-p' after the
family check; on the port that predicate answers nil for the Nerd Font
glyphs, so bind it to t only for the duration of the icon call."
  (if (yeah-look--android-font-ready-p)
      (let ((displayable (symbol-function 'char-displayable-p)))
        (cl-letf (((symbol-function 'char-displayable-p)
                   (lambda (char &optional display)
                     (yeah-look--android-displayable-p
                      displayable char display))))
          (apply original args)))
    (apply original args)))

(defun yeah-look--android-glyph (original glyph &optional fallback)
  "Return GLYPH from ORIGINAL with the Android decoration face attached.
The kernel's `yeah-faces-glyph' is used for display-property markers;
the face must travel on the string or the marker loses the bundled
font and the port draws a hex box.  FALLBACK keeps its plain face."
  (if (yeah-look--android-font-ready-p)
      (let* ((displayable (symbol-function 'char-displayable-p))
             (result (cl-letf (((symbol-function 'char-displayable-p)
                                (lambda (char &optional display)
                                  (yeah-look--android-displayable-p
                                   displayable char display))))
                       (funcall original glyph fallback))))
        (if (and (stringp result)
                 (not (string-empty-p result))
                 (equal result glyph)
                 (yeah-look--android-icon-char-p (string-to-char result)))
            (let ((copy (copy-sequence result)))
              (add-face-text-property
               0 (length copy)
               (list :family yeah-faces--icon-font-family)
               t copy)
              copy)
          result))
    (funcall original glyph fallback)))

(defun yeah-look--codicon-fallback (original name &rest args)
  "Call ORIGINAL for NAME, using the bundled font's shipped fallback."
  (apply original
         (or (cdr (assoc name yeah-look--codicon-fallbacks))
             name)
         args))

(defun yeah-look-enable ()
  "Dress the mode line of every journal of this Emacs."
  (yeah-look--register-font)
  (advice-add 'nerd-icons-codicon :around
              #'yeah-look--codicon-fallback)
  (advice-add 'yeah-faces--icon :around #'yeah-look--android-icon)
  (advice-add 'yeah-faces-glyph :around #'yeah-look--android-glyph)
  (advice-add 'yeah-mode-line-journal :around #'yeah-look--journal))

(defun yeah-look-disable ()
  "Return the plain kernel pulse to every journal."
  (advice-remove 'nerd-icons-codicon #'yeah-look--codicon-fallback)
  (advice-remove 'yeah-mode-line-journal #'yeah-look--journal)
  (advice-remove 'yeah-faces-glyph #'yeah-look--android-glyph)
  (advice-remove 'yeah-faces--icon #'yeah-look--android-icon))

(provide 'yeah-look)
;;; yeah-look.el ends here
