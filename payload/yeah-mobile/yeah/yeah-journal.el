;;; yeah-journal.el --- the shared Yeah session journal -*- lexical-binding: t; -*-

;; Copyright (C) 2026  Petr Kosov
;;
;; Part of Yeah.
;;
;; Yeah is free software: you can redistribute it and/or modify it under
;; the terms of the Apache License, Version 2.0.

;;; Commentary:
;;
;; The person-facing journal is shared by every placement.  This module
;; renders the pure view from `yeah-ui' and delegates actions to a driver;
;; it does not know whether the run lives in this Emacs or in a service.
;;
;; The transcript is read-only.  Updates replace only the block whose
;; content changed, preserve the place a person is reading, and follow new
;; output only when the window was already at the end.

;;; Code:

(require 'cl-lib)
(require 'outline)
(require 'transient)
(require 'yeah-compose)
(require 'yeah-faces)
(require 'yeah-layout)
(require 'yeah-perm)
(require 'yeah-presentation)
(require 'yeah-presentation-typography)
(require 'yeah-mode-line)
(require 'yeah-approval-ui)
(require 'yeah-markdown)
(require 'yeah-sidebar)

(declare-function yeah-journal-details-inline "yeah-journal-details"
                  (block &optional prefix))
(declare-function yeah-mobile--journal-buffer "yeah-touch" ())

(defgroup yeah-journal nil
  "The shared Yeah session journal."
  :group 'yeah)

(defconst yeah-journal--update-delay 0.05
  "Seconds used to coalesce consecutive journal updates.")

(defcustom yeah-journal-default-view 'chat
  "The view a journal buffer opens in.
`chat' keeps the conversation and folds the machinery of the run into
quiet lines; `journal' shows every block the projection holds.  `v'
flips a buffer between the views; see `docs/UI-VIEWS.md'."
  :type '(choice (const :tag "Chat - the conversation" chat)
                 (const :tag "Journal - every block" journal))
  :group 'yeah-journal)

(defcustom yeah-journal-preset 'minimal
  "How much of the run the chat journal keeps visible.
`minimal' keeps the conversation, compact tool rows, approvals and
errors; `conversation' also keeps dim bookkeeping and reasoning
previews; `audit' opens the complete journal with inline details.
The raw JSONL journal is never reduced by this choice."
  :type '(choice (const :tag "Minimal" minimal)
                 (const :tag "Conversation" conversation)
                 (const :tag "Audit" audit))
  :group 'yeah-journal)

(defcustom yeah-journal-bookkeeping 'dim
  "How the bookkeeping of a run shows in the chat view.
`dim' keeps it as quiet grey lines (`· turn started'); `hide' shows the
bookkeeping only in the journal view.  The journal view always shows it."
  :type '(choice (const :tag "Dim lines" dim)
                 (const :tag "Hide in chat" hide))
  :group 'yeah-journal)

(defcustom yeah-journal-fontify t
  "Fontify the Markdown of assistant answers in the chat view.
The journal view stays raw: it is the audit of what was recorded."
  :type 'boolean
  :group 'yeah-journal)

(defcustom yeah-journal-links t
  "Make the web addresses of a conversation open in a browser.
In the chat view an address in the words of the person or of Yeah is
a button: RET on it, or a click on one, opens it with `browse-url'.
The journal view keeps the audit as it was recorded and draws no
button.  The address wears the face of a Yeah button, so a thing that
opens looks like it opens."
  :type 'boolean
  :group 'yeah-journal)

(defcustom yeah-journal-tool-result-max-chars 65536
  "Maximum characters of one tool result the journal block displays.
A result past the bound is shown as its head and its tail with a note
between them; the record of the session keeps the whole result, and
`journal-query' reads it.  The report of 2026-12-11 from Igor Bykov
froze an interactive session on the read of a half-megabyte diff: the
display carried every byte of every result of every refresh, and the
screen of the person is not a store -- the record is."
  :type 'integer
  :group 'yeah-journal)

(defcustom yeah-journal-spinner t
  "Show an animated indicator and the elapsed time while the run works.
The indicator lives in the header line and stops when the run stops.
It is a display, not a poll: no process is watched and no log is read."
  :type 'boolean
  :group 'yeah-journal)

(defconst yeah-journal--live-states '("running" "pending" "awaiting-approval")
  "Projection states during which the run is alive on the screen.
Waiting for the person's answer is alive too: the run is working
under the question, the clock of the pulse keeps counting, and the
word of the state blinks until the question is answered.")

(defconst yeah-journal--spinner-frames
  '("⠋" "⠙" "⠹" "⠸" "⠼" "⠴" "⠦" "⠧" "⠇" "⠏")
  "The frames of the live indicator, tried in order.")

(defconst yeah-journal--spinner-ascii-frames '("/" "-" "\\" "|")
  "Frames for a display that cannot show the braille spinner.")

(defvar-local yeah-journal--spinner-timer nil
  "The timer that moves the live indicator, or nil.")

(defvar-local yeah-journal--below-cached nil
  "The last answer of `yeah-journal--below-count', as ((TICK . PLACE) . LINES).")

(defvar-local yeah-journal--spinner-frame 0
  "The index of the current live-indicator frame.")

(defvar-local yeah-journal--spinner-start nil
  "The float time the live run was first seen, or nil.")

(defvar-local yeah-journal--spinner-row nil
  "The overlay of the live indicator at the end of the transcript.
The mode line carries the pulse, and the row the journal writes to
carries it too: the run speaks at the end of what it wrote (the
request of 2026-12-31).")

(defvar-local yeah-journal--view-level nil
  "The view of this journal buffer: `chat' or `journal'.
Nil means `yeah-journal-default-view' applies.")

(defvar-local yeah-journal--last-update-ms nil
  "Milliseconds of the last journal view application, or nil.")

(defvar-local yeah-journal--last-update-gc 0
  "Garbage collections during the last journal view application.")

(defvar-local yeah-journal--last-update-gc-seconds 0.0
  "Seconds spent in garbage collection during the last view application.")

(cl-defstruct (yeah-journal (:constructor yeah-journal--make))
  "One rendered journal.

BUFFER is the transcript buffer.  DRIVER is the plist of action callbacks.
VIEW is the last pure view rendered.  BLOCKS maps a block id to its text and
markers.  PENDING is the newest view waiting to be applied.  TIMER coalesces
updates.  SOURCES maps a block id to the (INDEX . BLOCK) that was last
rendered for it, so a block whose source and place are unchanged is not
rendered again: the expensive prose typography runs only for what moved.
UI-CACHE is the incremental projection cache of `yeah-ui-view-cached'."
  (buffer nil)
  (driver nil)
  (view nil)
  (blocks nil)
  (pending nil)
  (timer nil)
  (sources (make-hash-table :test 'equal))
  (ui-cache (make-hash-table :test 'eq)))

(defvar-local yeah-journal--current nil
  "The `yeah-journal' shown in the current buffer.")

;;;; Rendering one record

(defun yeah-journal--block-id (block index)
  "Return the stable id of BLOCK, falling back to INDEX."
  (or (plist-get block :id)
      (plist-get block :event-id)
      (format "block-%d" index)))

(defun yeah-journal--plain (text)
  "Return TEXT without text properties."
  (if (stringp text) (substring-no-properties text) (format "%s" text)))

(defun yeah-journal--state-name (state)
  "Return the name of a projection STATE as a lowercase string."
  (and state (downcase (format "%s" state))))

(defun yeah-journal--state-live-p (state)
  "Return non-nil when STATE names a run that is still working."
  (member (yeah-journal--state-name state) yeah-journal--live-states))

(defun yeah-journal--clock (timestamp)
  "Return the clock an ISO record TIMESTAMP carries, or nil.
The transcript keeps the clock the journal wrote: no timezone is
converted, so what is shown is what the record says."
  (when (and (stringp timestamp)
             (string-match
              "\\`[0-9]\\{4\\}-[0-9]\\{2\\}-[0-9]\\{2\\}T\\([0-9]\\{2\\}:[0-9]\\{2\\}\\)"
              timestamp))
    (match-string 1 timestamp)))

(defun yeah-journal--duration (duration-ms)
  "Return a readable duration for DURATION-MS, or nil when absent."
  (cond ((not (numberp duration-ms)) nil)
        ((< duration-ms 1000) (format "%dms" duration-ms))
        (t (format "%.1fs" (/ duration-ms 1000.0)))))

(defun yeah-journal--outline-icon (kind face)
  "Return the semantic Android icon for a journal heading KIND, or nil.
The icon replaces the redundant outline marker on the phone; the
heading text then suppresses its own second icon.  Off Android, or
without the bundled family, the presentation marker keeps its own
fallback."
  (when (and (eq window-system 'android)
             (fboundp 'yeah-faces-icon))
    (yeah-faces-icon kind face)))

(defun yeah-journal--outline-stars (level face kind &optional machine)
  "Return the outline stars of a heading at LEVEL with FACE.
KIND names the semantic kind of the heading: the presentation layer
may replace the stars on the display with a semantic marker, while
the text keeps the stars the outline needs.  MACHINE marks the
heading as part of the machinery of the run."
  (let ((stars (make-string level ?*)))
    (put-text-property 0 (length stars) 'face face stars)
    ;; The tag says this line opens a heading the journal drew: a
    ;; bullet the person typed opens nothing, whatever its shape.
    (put-text-property 0 (length stars) 'yeah-journal-heading level stars)
    (when machine
      (put-text-property 0 (length stars) 'yeah-journal-machine t stars))
    (let* ((icon (yeah-journal--outline-icon kind face))
           (marker (or (and icon
                            (if (> level 1)
                                (concat (make-string (1- level) ?\s) icon)
                              icon))
                       (yeah-presentation-marker kind level))))
      (when marker
        (put-text-property 0 (length stars) 'display marker stars)))
    stars))

(defun yeah-journal--heading-icon-p (kind level face)
  "Return non-nil when the outline of KIND at LEVEL draws its own glyph.
The Android outline icon and the presentation marker both replace the
stars with a glyph on the display; the label then draws no second
glyph beside it -- one heading, one mark (the walk of 2026-12-31)."
  (or (and (fboundp 'yeah-journal--outline-icon)
           (yeah-journal--outline-icon kind face))
      (yeah-presentation-marker kind level)))

(defun yeah-journal--heading-line (level face kind label &optional clock machine)
  "Return an outline heading at LEVEL for a journal block.
FACE colors the outline stars, KIND carries the semantic icon and face,
LABEL is the heading text, CLOCK is the record's own clock, shown
dimmed, and MACHINE marks the heading as the machinery of the run.
The text stays readable without an icon package: the label is
the fallback of `yeah-faces-label'."
  (concat (yeah-journal--outline-stars level face kind machine)
          " "
          (yeah-faces-label
           kind label
           (and (yeah-journal--heading-icon-p kind level face) 'never))
          (when (and clock (not (string-empty-p clock)))
          (concat " " (yeah-faces-metadata clock)))))

(defun yeah-journal--preview (text)
  "Return the dimmed one-line preview of TEXT for a folded heading.
The preview is the first line of the body, truncated to the width a
phone shows whole; the body itself stays behind the fold."
  (let* ((first (string-trim (or (car (split-string (or text "")
                                                      "\n"))
                                 "")))
         (short (truncate-string-to-width first 48 nil nil "…")))
    (unless (string-empty-p short)
      (concat " " (propertize short 'face 'yeah-faces-metadata)))))

(defun yeah-journal--body (text)
  "Return the body TEXT of a message block with a hanging indent.
The wrapped lines and the lines that follow align under the body, not
under the heading: the prefixes are display-only, and the text a person
copies keeps its own shape."
  (propertize text 'wrap-prefix "  " 'line-prefix "  "))

(defvar yeah-journal--prose-p nil
  "Non-nil while the renderer types the prose of a message.
`yeah-journal--apply-view' binds it around the render of a message of
the chat view.  The journal view leaves it nil: the audit shows the
words as they were recorded, in the type they were recorded in.")

(defun yeah-journal--prose (text)
  "Return the body TEXT of a message with a hanging indent and its type.
In the chat view the words take the typography of prose
\(`yeah-presentation-typography'): the pitch, the headings, the
quotations and the code.  The prefixes are display-only, and the text
a person copies keeps its own shape."
  (if (not yeah-journal--prose-p)
      (yeah-journal--body text)
    ;; The typography answers a copy, so the prefixes land on the copy
    ;; and never on the text the projection holds.
    (let ((body (yeah-presentation-typography-body text)))
      (add-text-properties 0 (length body)
                           (list 'wrap-prefix "  " 'line-prefix "  ")
                           body)
      body)))

(defun yeah-journal--turn-rule ()
  "Return the dim rule that separates one turn from the next.
The rule stays ASCII on Android: the system font lacks the
box-drawing glyph, and a line of tofu is not a rule (the live run of
2026-12-19)."
  (propertize (make-string 64 (if (featurep 'android) ?- ?─))
              'face 'yeah-faces-metadata))

(defun yeah-journal--details-inline-p (&optional journal)
  "Return non-nil when JOURNAL renders full block bodies.
The compact chat presets keep the tool body out of the main buffer;
the audit view and the details view ask for the full record instead.
JOURNAL, when given, is the journal whose view level decides.  Outside
that buffer the default view of the preset is the fallback."
  (or (eq yeah-journal-preset 'audit)
      (let* ((journal
              (or journal
                  (and (derived-mode-p 'yeah-journal-mode)
                       (bound-and-true-p yeah-journal--current))))
             (level
              (if (and journal
                       (buffer-live-p (yeah-journal-buffer journal)))
                  (with-current-buffer (yeah-journal-buffer journal)
                    (yeah-journal--view-level))
                (if (eq yeah-journal-preset 'audit)
                    'journal
                  yeah-journal-default-view))))
        (eq level 'journal))))

(defun yeah-journal--status-compact (state)
  "Return the status of STATE as an icon when the font is ready.
The readable word remains the fallback for a fontless display; a
compact tool row must never turn a missing glyph into a tofu box."
  (let* ((normalized (yeah-faces--normalize-kind state))
         (kind (or (cdr (assq normalized yeah-faces--status-kinds))
                   'metadata))
         (spec (yeah-faces--kind-spec kind))
         (icon (and (eq window-system 'android)
                    (fboundp 'yeah-faces-icon)
                    (yeah-faces-icon kind (plist-get spec :face)))))
    (if icon
        (propertize icon
                    'help-echo
                    (format "State: %s"
                            (yeah-faces--humanize normalized "Unknown")))
      (yeah-faces-status state))))

(defvar yeah-journal--details-keymap
  (yeah-faces-press-keymap #'yeah-journal--toggle-details-at-point)
  "The shared keymap of a clickable journal block.")

(defun yeah-journal--details-close (tool)
  "Return the small road that folds the details of TOOL.
The body of an unfolded row is text a finger scrolls, not a button:
a screen-sized stage eats the scroll.  The control is the one small
thing that answers a tap, and it carries the row's own block."
  (yeah-faces-pressable
   (if (fboundp 'yeah-tr) (yeah-tr "Close") "Close")
   #'yeah-journal--toggle-details-at-point
   'yeah-faces-press
   'yeah-journal-block tool))

(defun yeah-journal--details-press-properties (pressable name)
  "Return the properties of a details press zone.
PRESSABLE non-nil names the small road that opens or folds a row.
Nil is the glass of the unfolded body: the finger scrolls it, so the
zone carries neither a keymap, nor a mouse face, nor a click help.
NAME is the tool the help names."
  (when pressable
    (list 'keymap yeah-journal--details-keymap
          'mouse-face 'highlight
          'help-echo (format "Details: %s" name))))

(defvar-local yeah-journal--details-open-set nil
  "The rows of this journal a person unfolded, as a hash of ids.
The key is the row's block id and the value the block plist it came
from; the last unfolded row is the one the header's record button
answers for.")

(defvar-local yeah-journal--last-details-block nil
  "The block plist of the row a person unfolded last, or nil.")

(defvar yeah-journal--details-open nil
  "The unfolded rows of the journal being rendered.
`yeah-journal--apply-view' binds it to the journal's own set around
the render, so the renderer folds the records' information into the
rows without knowing which journal it serves.")

(defun yeah-journal--toggle-details-at-point ()
  "Fold or unfold the record's information of the row at point.
A tap on a row unfolds the row in place -- the arguments, the
measured state and the body of the result formatted for reading, no
page and no window changed -- and a second tap folds it back.  The
raw record page is the header's record button (the walk of
2026-12-31 replaced the tap road of the page)."
  (interactive)
  (let ((position
         (condition-case nil
             (and (consp last-input-event)
                  (posn-point (event-end last-input-event)))
           (error nil))))
    (when (integerp position)
      (goto-char (min (point-max) (max (point-min) position)))))
  (let ((block (get-text-property (point) 'yeah-journal-block)))
    (unless (listp block)
      (user-error "No journal block here"))
    (yeah-journal--toggle-details block)))

(defun yeah-journal--toggle-details (block)
  "Fold or unfold the record's information of BLOCK in this journal."
  (unless yeah-journal--current
    (user-error "No Yeah journal here"))
  (let ((id (yeah-journal--block-id block 0)))
    (unless yeah-journal--details-open-set
      (setq yeah-journal--details-open-set (make-hash-table :test 'equal)))
    (if (gethash id yeah-journal--details-open-set)
        (remhash id yeah-journal--details-open-set)
      (puthash id block yeah-journal--details-open-set))
    (setq yeah-journal--last-details-block block)
    ;; The rendered unit that carries this row renders again whole:
    ;; the row lives inside its text, and the cache must not answer
    ;; for a text it has not seen.
    (when-let* ((owner (yeah-journal--block-id-at-point)))
      (remhash owner (yeah-journal-sources yeah-journal--current)))
    (yeah-journal--apply-view yeah-journal--current
                              (yeah-journal-view yeah-journal--current))
    block))

(defun yeah-journal--block-id-at-point ()
  "Return the id of the rendered block that owns the row at point.
The spans of the rendered blocks do not overlap, and where two meet
-- the end of one block on the first character of the next -- the
block that begins there wins, as `yeah-journal--block-entry-at-point'
reads them.  Nil when point is outside every block."
  (let ((found nil)
        (latest nil))
    (when yeah-journal--current
      (maphash (lambda (id entry)
                 (let ((start (marker-position (nth 1 entry)))
                       (end (marker-position (nth 2 entry))))
                   (when (and start end
                              (<= start (point)) (<= (point) end)
                              (or (null latest) (< latest start)))
                     (setq latest start
                           found id))))
               (yeah-journal-blocks yeah-journal--current)))
    found))

(defun yeah-journal--open-ids (block)
  "Return the sorted ids of BLOCK's rows that stand unfolded.
The list rides the incremental cache: a fold or an unfold changes
it, and the unit renders again whole."
  (let ((open nil))
    (when (hash-table-p yeah-journal--details-open)
      (let ((id (yeah-journal--block-id block 0)))
        (when (gethash id yeah-journal--details-open)
          (push (format "%s" id) open)))
      (dolist (child (plist-get block :children))
        (let ((id (yeah-journal--block-id child 0)))
          (when (gethash id yeah-journal--details-open)
            (push (format "%s" id) open)))))
    (sort open #'string<)))

(defun yeah-journal--render-tool (tool &optional level)
  "Return the rendered text of TOOL as an outline heading at LEVEL.
The compact chat row keeps one icon, a short command, the state and
the measured duration, and the row reads apart: the icon dimmed, the
name in the tool's own face, the arguments in the face of output --
three parts, three faces (the walk of 2026-12-31).  The audit view
adds the arguments and the result, folded by default in the chat
view.  A tap on the row folds or unfolds the record's information in
place; the header's record button opens the raw page in a window of
its own."
  (require 'yeah-journal-details nil t)
  (let* ((level (or level 2))
         (name (or (plist-get tool :tool) (plist-get tool :name) "tool"))
         (state (or (plist-get tool :state) "unknown"))
         (compact (not (yeah-journal--details-inline-p)))
         (summary (or (plist-get tool :summary) name))
         (args (plist-get tool :args))
         (result (plist-get tool :result))
         (duration (yeah-journal--duration (plist-get tool :duration-ms)))
         (prefix (make-string (1+ level) ?\s))
         (outline-icon (yeah-journal--outline-icon
                        'tool 'yeah-faces-metadata))
         (unfolded (and (hash-table-p yeah-journal--details-open)
                        (gethash (yeah-journal--block-id tool 0)
                                 yeah-journal--details-open)))
         (name-text
          (if compact
              (yeah-journal--row-name summary name level)
            (yeah-faces-label 'tool name (and outline-icon 'never))))
         (status-text
          (if compact
              (yeah-journal--status-compact state)
            (yeah-faces-status state nil yeah-presentation-chips)))
         (count (and (not compact)
                     (yeah-journal--result-count result)))
         (heading-core
          (concat
           (yeah-journal--outline-stars
            level 'yeah-faces-metadata 'tool t)
           " "
           name-text
           "  "
           status-text
           (when duration
             (concat " " (yeah-faces-metadata duration)))
           (when count
             (concat " " (yeah-faces-metadata count)))))
         (heading (concat heading-core
                          (when unfolded
                            (concat " "
                                    (yeah-journal--details-close tool)))))
         (body
          (concat
           (unless compact
             (concat
              (if args
                  (format "\n%sArguments: %S" prefix args)
                "")
              (if (and result (not (equal result "")))
                  (format "\n%s%s" prefix
                          (yeah-journal--diffify
                           (yeah-journal--display-result result prefix)))
                "")))
           ;; The unfolded row carries the records' information in
           ;; place: the arguments, the measured state and the body of
           ;; the result, formatted for reading -- information, not
           ;; the structure the raw page shows (the walk of 2026-12-31).
           (when unfolded
             (if (fboundp 'yeah-journal-details-inline)
                 (yeah-journal-details-inline tool prefix)
               "")))))
    (setq body (if (and body (not (string-empty-p body)))
                      body
                    ""))
    (when (and (not compact) (not (string-empty-p body)))
      ;; The base faces ride ahead of the line faces the diff
      ;; painted: the block keeps its background, the output
      ;; keeps its pitch, and the added or removed line keeps
      ;; its color.  The unfolded inline text paints its own.
      (add-face-text-property
       0 (length body) 'yeah-faces-output t body)
      (when yeah-presentation-blocks
        (add-face-text-property
       0 (length body) 'yeah-faces-block t body)))
    (let ((text (concat heading body)))
      ;; Every character of the row knows its block, but only the
      ;; compact row -- before it opened -- is a tap target of its own.
      ;; The unfolded body stays glass: the finger scrolls it, and the
      ;; small Close control carries the fold road.
      (add-text-properties
       0 (length text) (list 'yeah-journal-block tool) text)
      (when (and compact (not unfolded))
        (add-text-properties
         0 (length heading-core)
         (yeah-journal--details-press-properties t name)
         text))
      (add-text-properties
       (length heading) (length text)
       (yeah-journal--details-press-properties nil name)
       text)
      text)))

(defun yeah-journal--row-budget (&optional level)
  "Return the columns a compact tool row at LEVEL may use.
The budget follows the window that shows the journal: a zoom that
changes the font changes the count of columns, and the row refits
at the next render instead of holding a width some other display
had.  Overhead counts the indent, the icon, the status and the room
the duration reads in.  A render without a window -- a batch, a
check -- keeps the honest 60."
  (let* ((level (or level 2))
         (window (and (fboundp 'get-buffer-window)
                      (get-buffer-window (current-buffer) t)))
         (width (if (and (window-live-p window)
                         (fboundp 'window-width))
                    (window-width window)
                  60)))
    (max 24 (- width (+ level 12)))))

(defun yeah-journal--row-name (summary name &optional level)
  "Return the compact row text of SUMMARY whose tool is NAME.
The projection's summary reads «name: arguments», so the row keeps
the name in the tool's own face and the arguments after it in the
face of output; the whole summary stays in the help echo.  A summary
that does not continue the name -- the mirror of ACP often carries
the titled command whole -- keeps its whole text as the name and
takes the row's budget whole, not the short cap of a name.  The
budget is the window's (`yeah-journal--row-budget'): the row uses
the columns the display really has, whatever the zoom left."
  (let* ((plain (replace-regexp-in-string
                 "[[:space:]]+" " " (format "%s" summary)))
         (tool (format "%s" name))
         (parts (if (and (not (string-empty-p tool))
                         (string-prefix-p tool plain)
                         (> (length plain) (length tool))
                         (string-prefix-p ": " (substring plain (length tool))))
                    (cons tool (substring plain (length tool)))
                  (cons plain "")))
         (budget (yeah-journal--row-budget level))
         (whole (equal (cdr parts) ""))
         (shown (truncate-string-to-width
                 (car parts) (if whole budget (min 20 budget))
                 nil nil "…"))
         (args-width (max 8 (- budget (string-width shown)))))
    (concat
     (propertize shown 'face 'yeah-faces-tool-name 'help-echo plain)
     (if (equal (cdr parts) "") ""
       (propertize
        (truncate-string-to-width (cdr parts) args-width nil nil "…")
        'face 'yeah-faces-output
        'help-echo plain)))))

(defun yeah-journal--diff-p (text)
  "Return non-nil when TEXT carries the structure of a unified diff.
A hunk header or a diff command names the result a diff: lines that
merely begin with a plus or a minus keep the plain output face,
because a log that talks about additions is not an addition."
  (and (stringp text)
       (string-match-p "^\\(@@ -\\|diff --git\\)" text)))

(defun yeah-journal--diffify (text)
  "Return TEXT with the faces of a unified diff on its lines.
Added, removed and hunk lines take their semantic faces; the file
headers and the context lines keep the face they were given.  TEXT is
returned unchanged when it is no diff.  The answer is a copy: the
string of the record is shared with the projection, and paint
belongs to the display, not to the record."
  (if (not (and yeah-presentation-diffs (yeah-journal--diff-p text)))
      text
    (let ((copy (copy-sequence text))
          (pos 0))
      (while (< pos (length copy))
        (let* ((end (or (string-search "\n" copy pos) (length copy)))
               (line (substring copy pos end))
               (face (cond
                      ((string-prefix-p "@@ -" line)
                       'yeah-faces-diff-hunk)
                      ((string-prefix-p "+++" line) nil)
                      ((string-prefix-p "---" line) nil)
                      ((string-prefix-p "+" line)
                       'yeah-faces-diff-added)
                      ((string-prefix-p "-" line)
                       'yeah-faces-diff-removed))))
          (when face
            (add-face-text-property pos end face 'append copy))
          (setq pos (1+ end))))
      copy)))

(defun yeah-journal--result-count (result)
  "Return the dim count of the lines of RESULT, or nil.
The count is the record's own count: the display truncates a long
result, the record keeps it whole, and the folded summary says how
much is behind the fold.  Off with `yeah-presentation-counters'."
  (when (and yeah-presentation-counters
             (stringp result)
             (not (string-empty-p result)))
    (let ((lines (length (split-string result "\n" t))))
      (format "· %d line%s" lines (if (= lines 1) "" "s")))))

(defun yeah-journal--display-result (result prefix)
  "Return the display text of a tool RESULT at PREFIX indentation.
A result past `yeah-journal-tool-result-max-chars' keeps its head and
its tail, and a note between them names what the session record keeps
whole: the display holds what the person looks at, the record holds
what the truth is."
  (if (or (<= yeah-journal-tool-result-max-chars 0)
          (<= (length result) yeah-journal-tool-result-max-chars))
      result
    (let* ((head (max 1 (* 3 (/ yeah-journal-tool-result-max-chars 4))))
           (tail (max 0 (- yeah-journal-tool-result-max-chars head)))
           (elided (- (length result) head tail))
           (note (format "\n%s... %d characters elided here; the record of the session keeps the whole result and `journal-query' reads it"
                         prefix elided)))
      (concat (substring result 0 head)
              note
              (and (> tail 0)
                   (substring result (- (length result) tail)))))))

(defun yeah-journal--render-approval (approval &optional level)
  "Return the rendered text of APPROVAL as an outline heading at LEVEL."
  (let* ((level (or level 2))
         (action (or (plist-get approval :action) "tool"))
         (resource (or (plist-get approval :resource) ""))
         (state (or (plist-get approval :state) "pending"))
         (args (plist-get approval :arguments))
         (prefix (make-string (1+ level) ?\s))
         (outline-icon (yeah-journal--outline-icon
                        'approval 'yeah-faces-pending))
         (text (format "%s  %s\n%sResource: %s%s"
                       (yeah-faces-label 'approval action)
                       (yeah-faces-status state)
                       prefix resource
                       (if args (format "\n%sArguments: %S" prefix args) ""))))
    (concat
     (yeah-journal--outline-stars
      level 'yeah-faces-pending 'approval t)
     " "
     (yeah-faces-label 'pending "Approval"
                       (and outline-icon 'never))
     "\n"
     (propertize text 'face 'yeah-faces-pending))))

(defun yeah-journal--render-activity (activity)
  "Return the rendered text of ACTIVITY and its children."
  (let* ((children (plist-get activity :children))
         (text
          (if children
              (concat
               (mapconcat
                (lambda (child)
                  (if (equal (plist-get child :kind) :approval)
                      (yeah-journal--render-approval child 2)
                    (yeah-journal--render-tool child 2)))
                children "\n")
               "\n")
            "")))
    ;; The auto grant closes the activity in the projection.  Once the
    ;; next call continues the same activity, its heading is already
    ;; above the grant and the continued calls ride beneath it.
    (if (plist-get activity :continued)
        text
      (concat
       ;; The heading rides the one road of every heading, so the
       ;; outline glyph and the label's own glyph do not double (the
       ;; walk of 2026-12-31 saw the pulse twice on the phone).
       (yeah-journal--heading-line
        1 'yeah-faces-metadata 'activity "Activity" nil t)
       (if (equal text "") "" (concat "\n" text))))))

(defun yeah-journal--event-kind (event-type)
  "Return the semantic kind of the quiet line for EVENT-TYPE.
The bookkeeping of a run names its own acts, and each act wears the
icon of its kind when the display can draw it: a permission allowed
without a question is a grant, a boundary of a turn is the run's pulse,
a todo is a checklist, a death or a stall is a warning.  An event the
map does not name keeps the generic event kind, so a new record still
reads with a mark beside its words (wave i277)."
  (pcase event-type
    ("permission-auto" 'grants)
    ("input-queued" 'pending)
    ("input-recovered" 'pending)
    ("input-taken" 'running)
    ("turn-start" 'running)
    ("turn-end" 'done)
    ("todo" 'todo)
    ("service-exit" 'warning)
    ("session-orphaned" 'warning)
    ("turn-orphaned" 'warning)
    ("main-thread-stall" 'warning)
    (_ 'event)))

(defun yeah-journal--quiet-line (event-type text)
  "Return the quiet one-line TEXT of EVENT-TYPE, iconed when possible.
The dot stays in the text so copying keeps its words and the copy road
strips the same prefix it always did; the icon of the event's kind
rides the `display' property of the dot, the way the outline stars
carry their marker, and a display that cannot draw it keeps the dot.
The line stays dimmed: the icon decorates the note, it does not shout
it (wave i277)."
  (let ((line (propertize (concat "· " text) 'face 'yeah-faces-metadata))
        (icon (yeah-faces-icon (yeah-journal--event-kind event-type)
                               'yeah-faces-metadata)))
    (when icon
      (put-text-property 0 2 'display
                         ;; Keep the provider's face on the glyph: without
                         ;; it the display property draws the default font
                         ;; and the port boxes the private-use codepoint.
                         (concat icon " ")
                         line))
    line))

(defun yeah-journal--render-block (block index)
  "Return the rendered text of BLOCK at INDEX."
  (let ((kind (plist-get block :kind)))
    (pcase kind
      (:user
       (concat
        (when (> index 0)
          (concat (yeah-journal--turn-rule) "\n"))
        (yeah-journal--heading-line 1 'yeah-faces-user-heading 'user "User"
                                    (yeah-journal--clock
                                     (plist-get block :timestamp)))
        (format "\n%s" (yeah-journal--prose
                        (or (plist-get block :text) "")))))
      (:assistant
       (concat
        (yeah-journal--heading-line
         1 'yeah-faces-assistant-heading 'assistant "Yeah"
         (yeah-journal--clock (plist-get block :timestamp)))
        (format "\n%s" (yeah-journal--prose
                        (or (plist-get block :text) "")))))
      (:reasoning
       (concat
        (yeah-journal--heading-line
         2 'yeah-faces-dimmed 'reasoning "Reasoning"
         (yeah-journal--clock (plist-get block :timestamp)))
        (yeah-journal--preview (plist-get block :text))
        (when (yeah-journal--details-inline-p)
          (format "\n%s" (yeah-journal--body
                          (or (plist-get block :text) ""))))))
      (:activity (yeah-journal--render-activity block))
      (:tool (yeah-journal--render-tool block))
      (:approval (yeah-journal--render-approval block))
      (:finish
       (concat
        (yeah-journal--heading-line
         1 'yeah-faces-success 'success "Finished"
         (yeah-journal--clock (plist-get block :timestamp)))
        (format "\n%s" (or (plist-get block :summary) (plist-get block :text) ""))))
      (:error
       (concat
        (yeah-journal--heading-line
         1 'yeah-faces-error 'error "Error"
         (yeah-journal--clock (plist-get block :timestamp)))
        (format "\n%s" (or (plist-get block :text) (plist-get block :payload) ""))))
      (:cancel
       (concat
        (yeah-journal--heading-line
         1 'yeah-faces-warning 'warning "Cancelled"
         (yeah-journal--clock (plist-get block :timestamp)))
        (format "\n%s" (or (plist-get block :text) (plist-get block :payload) ""))))
      (:compaction
       (concat
        (yeah-journal--heading-line
         2 'yeah-faces-metadata 'metadata "Compaction"
         (yeah-journal--clock (plist-get block :timestamp)))
        (yeah-journal--preview (or (plist-get block :summary)
                                    (plist-get block :text)))
        (format "\n%s" (or (plist-get block :summary) (plist-get block :text) ""))))
      (:pruning
       (concat
        (yeah-journal--heading-line
         2 'yeah-faces-metadata 'metadata "Pruning"
         (yeah-journal--clock (plist-get block :timestamp)))
        (yeah-journal--preview (plist-get block :text))
        (format "\n%s" (or (plist-get block :text) ""))))
      (:steering
       (concat
        (yeah-journal--heading-line
         1 'yeah-faces-metadata 'metadata "Steering"
         (yeah-journal--clock (plist-get block :timestamp)))
        (format "\n%s" (or (plist-get block :text) (plist-get block :payload) ""))))
      (:nudge
       (concat
        (yeah-journal--heading-line
         2 'yeah-faces-warning 'warning "Completion nudge"
         (yeah-journal--clock (plist-get block :timestamp)))
        (yeah-journal--preview (or (plist-get block :text)
                                    (plist-get block :payload)))
        (format "\n%s" (or (plist-get block :text) (plist-get block :payload) ""))))
      (:unfinished
       (concat
        (yeah-journal--heading-line
         1 'yeah-faces-warning 'warning "Not finished"
         (yeah-journal--clock (plist-get block :timestamp)))
        (format "\n%s" (or (plist-get block :text)
                           (plist-get block :payload)
                           ""))
        (when (plist-get block :reason)
          (format "\n(%s)" (plist-get block :reason)))))
      (:spawn
       (concat
        (yeah-journal--heading-line
         2 'yeah-faces-metadata 'metadata "Child started"
         (yeah-journal--clock (plist-get block :timestamp)))
        (yeah-journal--preview (or (plist-get block :text)
                                    (plist-get block :child)))
        (format "\n%s" (or (plist-get block :text) (plist-get block :child) ""))))
      (:child-end
       (concat
        (yeah-journal--heading-line
         2 'yeah-faces-metadata 'metadata "Child finished"
         (yeah-journal--clock (plist-get block :timestamp)))
        (yeah-journal--preview (or (plist-get block :text)
                                    (plist-get block :summary)))
        (format "\n%s" (or (plist-get block :text) (plist-get block :summary) ""))))
      (:input-withdrawn
       (concat
        (yeah-journal--heading-line
         2 'yeah-faces-warning 'warning "Input withdrawn"
         (yeah-journal--clock (plist-get block :timestamp)))
        (yeah-journal--preview (or (plist-get block :text)
                                    (plist-get block :reason)))
        (format "\n%s" (or (plist-get block :text) (plist-get block :reason) ""))))
      (:bookkeeping
       (yeah-journal--quiet-line (plist-get block :event-type)
                                 (or (plist-get block :text) "")))
      (_
       ;; Unknown and uncorrelatable records stay visible, but no renderer
       ;; prints a raw record at the person: the quiet line names the event,
       ;; and `v' (the journal view) keeps the same honesty in words.
       (yeah-journal--quiet-line (plist-get block :event-type)
                                 (or (plist-get block :text)
                                     (format "%s event"
                                             (capitalize (or (plist-get block :event-type)
                                                             "unknown")))))))))

;;;; The view of the buffer

(defun yeah-journal--view-blocks (view)
  "Return the top-level blocks of VIEW."
  (plist-get view :blocks))

(defun yeah-journal--view-level ()
  "Return the view level of the current buffer."
  (or yeah-journal--view-level
      (if (eq yeah-journal-preset 'audit)
          'journal
        yeah-journal-default-view)))

(defun yeah-journal--block-visible-p (block)
  "Return non-nil when BLOCK is visible at the view level."
  (let ((kind (plist-get block :kind)))
    (cond
     ((yeah-journal--details-inline-p) t)
     ;; An approval the rules allowed without a question (`:auto') is a
     ;; grant, not a conversation: the chat view hides it as machinery,
     ;; the journal view keeps it.  A question a person answered stays.
     ((eq kind :approval)
      (not (plist-get block :auto)))
     ;; The minimal preset keeps the service machinery out of the chat.
     ;; The conversation preset keeps the old dim lines as an option.
     ((eq kind :bookkeeping)
      (and (eq yeah-journal-preset 'conversation)
           (eq yeah-journal-bookkeeping 'dim)))
     ((and (eq kind :reasoning)
           (eq yeah-journal-preset 'minimal))
      nil)
     (t t))))

(defun yeah-journal--coalesce-activities (blocks)
  "Merge continued activity blocks into the first visible activity.
The projection closes an activity at every auto grant so the grant
keeps its place in the audit view.  In the compact chat the grants
are hidden, and the interrupted calls are one road: merge their
child lists back into the activity that opened the road.  The result
keeps one activity heading and one set of tool rows."
  (let ((out nil)
        (last-activity nil))
    (dolist (block blocks)
      (if (and (eq (plist-get block :kind) :activity)
               (plist-get block :continued)
               last-activity
               (car out))
          (let* ((previous (car out))
                 (merged (copy-sequence previous)))
            (setf (plist-get merged :children)
                  (append (plist-get previous :children)
                          (plist-get block :children))
                  (plist-get merged :state)
                  (plist-get block :state))
            (setcar out merged))
        (push block out)
        (setq last-activity
              (and (eq (plist-get block :kind) :activity)
                   block)))
      (unless (eq (plist-get block :kind) :activity)
        (setq last-activity nil)))
    (nreverse out)))

(defun yeah-journal--visible-blocks (view)
  "Return the blocks of VIEW visible at the current view level."
  (let ((blocks
         (cl-remove-if-not #'yeah-journal--block-visible-p
                           (yeah-journal--view-blocks view))))
    (if (yeah-journal--details-inline-p)
        blocks
      (yeah-journal--coalesce-activities blocks))))

(defun yeah-journal--refresh-view (journal &optional clear-cache)
  "Rebuild JOURNAL's view from its driver and render it.
CLEAR-CACHE discards the incremental projection cache, as the detail
level of the projection changed."
  (when (and clear-cache journal)
    (clrhash (yeah-journal-ui-cache journal)))
  (let* ((buffer (yeah-journal-buffer journal))
         (driver (yeah-journal-driver journal))
         (view (and (buffer-live-p buffer)
                    (with-current-buffer buffer
                      (let ((callback (plist-get driver :view)))
                        (and (functionp callback)
                             (funcall callback)))))))
    (when view
      (setf (yeah-journal-view journal) view))
    (yeah-journal-full-render journal (or view (yeah-journal-view journal)))))

(defun yeah-journal-set-preset (preset)
  "Set the chat journal PRESET and refresh the current journal."
  (interactive
   (list (intern (completing-read
                  "Journal preset: "
                  '("minimal" "conversation" "audit")
                  nil t))))
  (setq yeah-journal-preset preset)
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer
      (when (and (derived-mode-p 'yeah-journal-mode)
                 yeah-journal--current)
        (setq yeah-journal--view-level
              (if (eq preset 'audit) 'journal 'chat))
        (yeah-journal--refresh-view yeah-journal--current t))))
  preset)

(defun yeah-journal-toggle-view ()
  "Switch this journal between the chat and the journal view.
Both views render the same journal; the chat view folds the bookkeeping
of the run into quiet lines, the journal view shows every block."
  (interactive)
  (if (eq (yeah-journal--view-level) 'journal)
      (progn
        (setq yeah-journal--view-level 'chat)
        (when (eq yeah-journal-preset 'audit)
          (setq yeah-journal-preset 'minimal)))
    (setq yeah-journal--view-level 'journal))
  (yeah-journal--refresh-view (yeah-journal--current) t)
  (message "Yeah view: %s" (yeah-journal--view-level)))

(defun yeah-journal--compact (text width face)
  "Return TEXT shortened to WIDTH columns with FACE and the full help text."
  (let* ((full (format "%s" (or text "")))
         (shown (truncate-string-to-width full width nil nil "…")))
    (propertize shown 'face face 'help-echo full)))

(defvar yeah-journal--default-header-width 80
  "The width a header built without a window still owes.
A journal rendered in batch has no window to measure, and a header
that only fits an unmeasured infinity is a header that fits nothing.")

(defun yeah-journal--header-width ()
  "Return the width the header of the selected journal window fits."
  (if (and (fboundp 'window-width) (window-live-p (selected-window)))
      (max 20 (window-width))
    yeah-journal--default-header-width))

(defun yeah-journal--header (view &optional width)
  "Return a header-line format for VIEW within WIDTH columns.
WIDTH defaults to the honest 80 of a batch render.  The identity of
the session -- the brand, the title, the current view -- and the hint
that opens the menu survive every usable width; the full key hints
and the length of the title yield before they do.  The metadata the
old header printed as columns rides in the tooltip of the title."
  (let* ((session (plist-get view :session))
         (title (or (plist-get session :title) "Yeah"))
         (project (or (plist-get session :project) ""))
         (placement (or (plist-get session :placement) ""))
         ;; the id travels lowercase over the wire; a person reads a
         ;; name, so the tooltip names it the way the modes table does
         (profile (let ((id (plist-get session :profile)))
                    (if (and id (not (string-empty-p id)))
                        (capitalize id)
                      "")))
         (model (or (plist-get session :model) ""))
         (width (or width yeah-journal--default-header-width))
         (view-name (symbol-name (yeah-journal--view-level)))
         (full-hints "a ask · s steer · c stop · v view · w copy · ? menu")
         (touch-strip
          (and (eq window-system 'android)
               (fboundp 'yeah-touch--header-strip)
               (yeah-touch--header-strip)))
         (touch-width
          (if (and (stringp touch-strip)
                   (not (string-empty-p touch-strip)))
              (+ 2 (string-width touch-strip))
            0))
         (short-hints (if (and (stringp touch-strip)
                               (not (string-empty-p touch-strip)))
                          ""
                        "? menu"))
         (brand (propertize "Yeah" 'face 'mode-line-emphasis))
         (view-part (propertize view-name 'face 'mode-line-emphasis))
         (fixed (+ (string-width "Yeah") 2
                   (string-width view-name) 2
                   (string-width short-hints) 2
                   touch-width))
         (title-budget (max 4 (min 36 (- width fixed))))
         (title-part (yeah-journal--compact title title-budget 'bold))
         (title-help
          (string-join
           (cl-remove-if
            #'string-empty-p
            (list (format "title: %s" title)
                  (format "project: %s" project)
                  (format "placement: %s" placement)
                  (format "profile: %s" profile)
                  (format "model: %s" model)))
           "\n"))
         (hints
          (if (string-empty-p short-hints)
              ""
            (propertize
             (if (<= (+ fixed (string-width title-part)
                        (- (string-width full-hints)
                           (string-width short-hints)))
                     width)
                 full-hints
               short-hints)
             'face 'shadow))))
    (add-text-properties 0 (length title-part)
                         (list 'help-echo title-help)
                         title-part)
    (append
     (list
      brand "  " title-part "  " view-part "  ")
     (list hints)
     (when (and (stringp touch-strip)
                (not (string-empty-p touch-strip)))
       (list "  " touch-strip)))))

(defun yeah-journal--save-window-state (buffer)
  "Return a saved point/window state for BUFFER.
The state carries the tail of the buffer before the change and the
reading place of every window: a window whose point stood at that
tail was following the output, and the restore takes it back to the
new tail even when the buffer point sat elsewhere (wave i290)."
  (with-current-buffer buffer
    (list :point (point)
          :tail (1- (point-max))
          :windows
          (mapcar (lambda (window)
                    (list window (window-start window) (window-point window)
                          (yeah-journal--window-at-end window)))
                  (get-buffer-window-list buffer nil t)))))

(defun yeah-journal--window-at-end (window)
  "Return non-nil when WINDOW shows the end of its journal.
The end is what the window displays, not where its point stands: the
precision scroll of a finger carries the point to the window's first
row while the last row of the transcript stays on the screen (the
walk of 2026-12-31).  The follow is remembered, not inferred: the
journal's own pin arms it on the window, and the pin is a watermark
-- it rides the start the display really keeps (the rows an
iterator counts drift from the rows the typography draws), it never
walks down while the window follows, and a drag that puts the start
under it -- one pixel of a finger, one line of a wheel -- disarms
the follow until the view comes back to the end or a jump arms it
again.  A point the person or a jump parked on the end reads as the
end too -- the road of the keyboard and of the hint."
  (and (window-live-p window)
       (with-current-buffer (window-buffer window)
         (and (> (point-max) (point-min))
       (let* ((following (window-parameter window 'yeah-journal-following))
              (pinned (window-parameter window 'yeah-journal-following-start))
              (start (window-start window)))
         (when (and (numberp pinned) (> pinned (point-max)))
           ;; The transcript shrank under the watermark: the pin names
           ;; a position the buffer no longer has (pruning).
           (setq pinned nil)
           (set-window-parameter window 'yeah-journal-following-start nil))
         (cond
          ;; The finger walked toward the beginning: the person reads,
          ;; whatever the point and the display do -- a drag of a few
          ;; pixels can leave the point on the end it left behind.
          ((and following (numberp pinned) (< start pinned))
           (set-window-parameter window 'yeah-journal-following nil)
           nil)
          ;; Armed: the watermark rides the start the display keeps.
          (following
           (set-window-parameter window 'yeah-journal-following-start
                                 (if (numberp pinned) (max pinned start) start))
           t)
          ;; The view came back to the end the pin kept: follow again.
          ((and (numberp pinned)
                (>= start pinned)
                (pos-visible-in-window-p (1- (point-max)) window))
           (set-window-parameter window 'yeah-journal-following t)
           (set-window-parameter window 'yeah-journal-following-start start)
           t)
          ;; A point the person or a jump parked on the end reads as
          ;; the end too -- the road of the keyboard and of the hint.
          ((>= (window-point window) (1- (point-max)))
           (when (numberp pinned)
             (set-window-parameter window 'yeah-journal-following-start
                                   (max pinned start)))
           t)
          (t nil)))))))

(defun yeah-journal--scroll-window-to-end (window)
  "Show the end of WINDOW's buffer on the window's last row.
The end counts the rows as they display, wraps included: the pin
measures the rows from the end with the display engine itself, and
clears the pixel vscroll a gesture left.  The iterator's rows drift
from the rows the typography draws, so the pin lets the display
settle once and keeps the start the display really shows -- the end
on the last row, never the centering that put the end of the
journal in the middle of the window with the bottom half blank (the
walk of 2026-12-31, the phone of 2027-01-02).  The pin arms the
follow of the window: a drag toward the beginning disarms it.
WINDOW keeps its unselected state in spirit: the reading place of a
window that stood at the end follows the streaming output on its
own, and the window the person is reading is not touched (wave
i290)."
  (when (window-live-p window)
    (with-selected-window window
      (set-window-point window (point-max))
      (set-window-vscroll window 0 t)
      (set-window-start
       window
       (max (point-min)
            (save-excursion
              (goto-char (point-max))
              (vertical-motion (- (1- (window-text-height window))))
              (point)))
       t)
      ;; The iterator's rows drift from the drawn ones: let the
      ;; display clamp the start and keep what it really shows.  The
      ;; watermark the disarm reads must name the start the person
      ;; sees, or a drag of a few pixels cannot cross it.
      (redisplay)
      ;; The point parks on the start row the display keeps, never on
      ;; the end: a point parked on the end is a point the display
      ;; engine drags every later start back to -- the fight that ate
      ;; every drag the finger made while the output streamed (the
      ;; phone of 2027-01-02).  The end is what the window shows, not
      ;; where its point stands.
      (set-window-point window (window-start window))
      (set-window-parameter window 'yeah-journal-following t)
      (set-window-parameter window 'yeah-journal-following-start
                            (window-start window)))))

(defun yeah-journal--pin-following-windows (journal)
  "Put the end of JOURNAL on the last row of every window that reads it.
The live row of the indicator moved with the end, so the windows
that follow pin once more after it."
  (let ((buffer (yeah-journal-buffer journal)))
    (when (buffer-live-p buffer)
      (dolist (window (get-buffer-window-list buffer nil t))
        (when (yeah-journal--window-at-end window)
          (yeah-journal--scroll-window-to-end window))))))

(defun yeah-journal--restore-window-state (buffer state following)
  "Restore BUFFER's point/window state from STATE.
FOLLOWING means output was at the end and should remain there.  When
it is nil the saved state still decides, place by place: the buffer
point returns to its saved spot unless it stood at the saved tail,
and a window whose reading place stood at that tail — focused or not
— follows the new one, because after wave i282 the growing answer
of a live run is a replaced block and the append's FOLLOWING never
reaches it.  A window scrolled into the transcript keeps the line
it was reading (wave i290)."
  (when state
    (with-current-buffer buffer
      (let ((tail (plist-get state :tail)))
        (if (or following (and tail (>= (plist-get state :point) tail)))
            (goto-char (point-max))
          (goto-char (min (point-max) (plist-get state :point))))
        (dolist (entry (plist-get state :windows))
          (let ((window (car entry)))
            (when (window-live-p window)
              (cond
               ;; A window that read the end follows, whatever the
               ;; finger did with its point afterwards.
               ((nth 3 entry)
                (yeah-journal--scroll-window-to-end window))
               (t
                (set-window-point window (min (point-max) (nth 2 entry)))
                (set-window-start window (min (point-max) (nth 1 entry)) t))))))))))

(defun yeah-journal--fold-machinery (start end)
  "Fold the machinery entries between START and END.
The `**' tool and approval lines fold their bodies; the activity
heading itself stays visible, and a message body is never touched."
  (save-excursion
    (let ((inhibit-read-only t))
      (goto-char start)
      (while (re-search-forward "^\\*\\* " end t)
        (outline-hide-entry)
        ;; step past the heading so the search cannot rematch it
        (goto-char (line-end-position))))))

(defconst yeah-journal--url-regexp
  "\\(https?://[^[:space:]<>\"[:cntrl:]]+\\)"
  "The shape of a web address in the words of a conversation.
The address runs to the next space, angle bracket, quote or control
character; the punctuation that closes a sentence is cut from it by
`yeah-journal--address'.")

(defun yeah-journal--address (candidate)
  "Return the address inside CANDIDATE, or nil when none is left.
CANDIDATE is what the shape of an address matched.  The punctuation
that closes a sentence ends the address instead of joining it: a
dot, a comma, a quote.  A closing parenthesis leaves too when the
address opened none.  Nil when nothing but the scheme is left: a
scheme without a host opens nothing."
  (let ((address (replace-regexp-in-string
                  "[.,;:!?\"'’”]+\\'" "" candidate)))
    (while (and (string-suffix-p ")" address)
                (> (cl-count ?\) address) (cl-count ?\( address)))
      (setq address (substring address 0 (1- (length address)))))
    (when (string-match-p "\\`https?://[[:alnum:]\[]" address) address)))

(defun yeah-journal--buttonize-links (start end)
  "Make the web addresses between START and END things a person presses.
RET on an address, a click on one, the finger and the stylus of a
phone all open it with `browse-url', through the one road of a
pressed thing (`yeah-faces-press-keymap'); a swipe that only began on
the address opens nothing.  The address wears the face of a Yeah
button and the words stay what they were; the punctuation that
closes a sentence is not part of the address and stays plain."
  (save-excursion
    (goto-char start)
    (while (re-search-forward yeah-journal--url-regexp end t)
      (let* ((begin (match-beginning 1))
             (address (yeah-journal--address
                       (match-string-no-properties 1))))
        (when address
          (let ((finish (+ begin (length address)))
                (map (yeah-faces-press-keymap
                      (lambda () (browse-url address)))))
            (add-face-text-property begin finish 'yeah-faces-button 'append)
            (make-text-button
             begin finish
             'mouse-face 'highlight
             'help-echo address
             'keymap map)))
        (goto-char (match-end 0))))))

(defun yeah-journal--replace-block (journal id text &optional fontify fold buttonize)
  "Replace the block ID in JOURNAL with TEXT.
FONTIFY runs the optional Markdown fontification over the new text;
FOLD hides the body of the machinery heading that begins it;
BUTTONIZE makes the web addresses of the new text buttons."
  (let ((buffer (yeah-journal-buffer journal)))
    ;; The journal of record is the file on the disk; a display buffer
    ;; the person closed takes no paint and answers no signal (the
    ;; live report of 2026-12-22 04:41).
    (if (not (buffer-live-p buffer))
        journal
      (let* ((entry (gethash id (yeah-journal-blocks journal)))
             (state (yeah-journal--save-window-state buffer)))
    (with-current-buffer buffer
      (let ((inhibit-read-only t))
        (if entry
            (let* ((start-marker (car (cdr entry)))
                   (end-marker (car (cdr (cdr entry))))
                   (start (marker-position start-marker))
                   (end (marker-position end-marker)))
              (delete-region start end)
              (goto-char start)
              (insert text)
              (when fontify
                (yeah-markdown-fontify-region start (point))
                ;; The adapter painted last; a heading this journal
                ;; typed keeps its own height.
                (yeah-presentation-typography-settle-region start (point)))
              (when buttonize
                (yeah-journal--buttonize-links start (point)))
              (when fold
                (yeah-journal--fold-machinery start (point)))
              ;; The entry carries the text the buffer holds now: the
              ;; copy road and the fold of a row read the entry, and a
              ;; stale text answers for a row that is not on the
              ;; screen (the fold of 2026-12-31).
              (setcar entry text)
              (set-marker start-marker start)
              (set-marker end-marker (point)))
          (goto-char (point-max))
          (unless (bolp) (insert "\n"))
          (let ((start (point)))
            (insert text)
            (let ((start-marker (copy-marker start))
                  (end-marker (copy-marker (point))))
              (puthash id (list text start-marker end-marker)
                       (yeah-journal-blocks journal)))))))
    (yeah-journal--restore-window-state buffer state nil)
    journal))))

(defun yeah-journal--append-block (journal id text &optional fontify fold buttonize)
  "Append TEXT as block ID in JOURNAL.
FONTIFY runs the optional Markdown fontification over the new text;
FOLD hides the body of the machinery heading that begins it;
BUTTONIZE makes the web addresses of the new text buttons."
  (let ((buffer (yeah-journal-buffer journal)))
    (if (not (buffer-live-p buffer))
        journal
      (let* ((state (yeah-journal--save-window-state buffer))
             (following
              (with-current-buffer buffer
                (>= (point) (1- (point-max))))))
    (with-current-buffer buffer
      (let ((inhibit-read-only t))
        (goto-char (point-max))
        (unless (bolp) (insert "\n"))
        (let ((start (point)))
          (insert text)
          (when fontify
            (yeah-markdown-fontify-region start (point))
            ;; The adapter painted last; a heading this journal
            ;; typed keeps its own height.
            (yeah-presentation-typography-settle-region start (point)))
          (when buttonize
            (yeah-journal--buttonize-links start (point)))
          (when fold
            (yeah-journal--fold-machinery start (point)))
          (let ((start-marker (copy-marker start))
                (end-marker (copy-marker (point))))
            (puthash id (list text start-marker end-marker)
                     (yeah-journal-blocks journal))))))
    (yeah-journal--restore-window-state buffer state following)
    journal))))

(defun yeah-journal--apply-view (journal view)
  "Apply VIEW to JOURNAL immediately.
A display buffer the person closed takes no paint and answers no
signal: the journal of record is the file on the disk (the live
report of 2026-12-22 04:41)."
  (if (not (buffer-live-p (yeah-journal-buffer journal)))
      journal
  (let* ((started (float-time))
         (g0 gcs-done)
         (gc0 gc-elapsed)
         (blocks (yeah-journal--visible-blocks view))
         ;; The unfolded rows of this journal ride the render: the
         ;; renderer runs outside the journal's buffer, so the set
         ;; travels the same road `yeah-journal--prose-p' does.
         (yeah-journal--details-open
          (with-current-buffer (yeah-journal-buffer journal)
            yeah-journal--details-open-set))
         (view-chat
          (with-current-buffer (yeah-journal-buffer journal)
            (eq (yeah-journal--view-level) 'chat))))
    (cl-labels ((apply-block (block index)
                  (let* ((id (yeah-journal--block-id block index))
                         (kind (plist-get block :kind))
                        (entry (gethash id (yeah-journal-blocks journal)))
                        (sources (yeah-journal-sources journal))
                        (cached (gethash id sources))
                        (open (yeah-journal--open-ids block)))
                    ;; A block whose source and place are unchanged already
                    ;; stands rendered in the buffer: skip the render whole.
                    ;; The prose typography of a message is the expensive part
                    ;; of a tick, and on a live run one block moves while the
                    ;; rest stand still (the responsiveness probe of
                    ;; 2026-12-29: a full re-render of a 1 MB journal cost
                    ;; ~55 ms every 0.5 s).  `equal' compares the source data,
                    ;; whose big strings are shared with the records, so the
                    ;; test is cheap and never guesses by hash.
                    (unless (and entry cached
                                 (= (car cached) index)
                                 (equal (cadr cached) block)
                                 (equal (cddr cached) open))
                      (let* (;; The chat view types the prose of a message;
                             ;; the journal view is the audit and types
                             ;; nothing.
                             (text (let ((yeah-journal--prose-p
                                          (and view-chat
                                               (memq kind '(:user :assistant)))))
                                     (yeah-journal--render-block block index)))
                             (fontify (and yeah-journal-fontify
                                           view-chat
                                           (eq kind :assistant)))
                             (fold (and view-chat
                                        (yeah-journal--details-inline-p)
                                        (memq kind '(:tool :approval :activity
                                                     :reasoning :nudge
                                                     :compaction :pruning
                                                     :spawn :child-end
                                                     :input-withdrawn))))
                             ;; The words of a conversation carry its
                             ;; addresses; the audit keeps them as text.
                             (buttonize (and yeah-journal-links
                                             view-chat
                                             (memq kind '(:user :assistant)))))
                        (if (and entry (not (equal (car entry) text)))
                            (yeah-journal--replace-block
                             journal id text fontify fold buttonize)
                          (unless entry
                            (yeah-journal--append-block
                             journal id text fontify fold buttonize)))
                        (puthash id (append (list index block) open)
                                 sources))))))
      (cl-loop for block in blocks
               for index from 0
               do (apply-block block index)))
    (setf (yeah-journal-view journal) view)
    (with-current-buffer (yeah-journal-buffer journal)
      (setq header-line-format
            '(:eval (yeah-journal--header
                     (yeah-journal-view (yeah-journal--current))
                     (yeah-journal--header-width))))
      (setq yeah-journal--last-update-ms
            (* 1000 (- (float-time) started))
            yeah-journal--last-update-gc (- gcs-done g0)
            yeah-journal--last-update-gc-seconds (- gc-elapsed gc0))
      (force-mode-line-update))
    (yeah-journal--spinner-sync journal)
    (yeah-journal--pin-following-windows journal)
    journal)))

(defun yeah-journal--flush-pending (journal)
  "Apply JOURNAL's pending view, if any."
  (when (yeah-journal-timer journal)
    (cancel-timer (yeah-journal-timer journal))
    (setf (yeah-journal-timer journal) nil))
  (when (yeah-journal-pending journal)
    (let ((view (yeah-journal-pending journal)))
      (setf (yeah-journal-pending journal) nil)
      (yeah-journal--apply-view journal view)))
  journal)

(defun yeah-journal-update (journal view)
  "Schedule VIEW as the newest projection of JOURNAL."
  (setf (yeah-journal-pending journal) view)
  (unless (yeah-journal-timer journal)
    (setf (yeah-journal-timer journal)
          (run-at-time yeah-journal--update-delay nil
                       (lambda ()
                         (when (buffer-live-p (yeah-journal-buffer journal))
                           (yeah-journal--flush-pending journal))))))
  journal)

(defun yeah-journal--spinner-glyph ()
  "Return the live-indicator frame displayable on this screen."
  (let ((index (% yeah-journal--spinner-frame
                  (length yeah-journal--spinner-frames))))
    (or (condition-case nil
            (and (char-displayable-p
                  (aref (nth index yeah-journal--spinner-frames) 0))
                 (nth index yeah-journal--spinner-frames))
          (error nil))
        (nth (% yeah-journal--spinner-frame
                (length yeah-journal--spinner-ascii-frames))
             yeah-journal--spinner-ascii-frames))))

(defun yeah-journal--spinner-elapsed ()
  "Return the elapsed time of the live run as m:ss, or nil."
  (when yeah-journal--spinner-start
    (let* ((seconds (max 0 (floor (- (float-time)
                                     yeah-journal--spinner-start))))
           (minutes (/ seconds 60)))
      (format "%d:%02d" minutes (% seconds 60)))))

(defun yeah-journal--spinner-tick (journal)
  "Move the live indicator of JOURNAL one frame, or stop it."
  (let ((buffer (yeah-journal-buffer journal)))
    (when (buffer-live-p buffer)
      (with-current-buffer buffer
        (if (or (not yeah-journal-spinner)
                (not (yeah-journal--state-live-p
                      (plist-get (plist-get (yeah-journal-view journal)
                                            :status)
                                 :state))))
            (yeah-journal--spinner-stop journal)
         (setq yeah-journal--spinner-frame
                (1+ yeah-journal--spinner-frame))
         (when (overlayp yeah-journal--spinner-row)
           (overlay-put yeah-journal--spinner-row 'after-string
                        (yeah-journal--spinner-row-text)))
         (force-mode-line-update))))))

(defun yeah-journal--spinner-row-text ()
  "Return the text of the transcript's live row.
The frame and the elapsed time, dimmed, on a row of their own: the
row stands where the journal writes, and a window that follows pins
it to the bottom of the screen."
  (let ((bolp (save-excursion (goto-char (point-max)) (bolp))))
    (propertize
     (concat (if bolp "" "\n")
             (yeah-journal--spinner-glyph)
             (when-let* ((elapsed (yeah-journal--spinner-elapsed)))
               (concat " " elapsed)))
     'face 'yeah-faces-metadata)))

(defun yeah-journal--spinner-row-sync ()
  "Move the live row of this journal to the end of its transcript.
The overlay anchors before the last character, so an append that
grows the journal leaves the row behind: every application moves it
to the new end, and a stopped run takes it away."
  (if (and yeah-journal--spinner-timer (> (point-max) (point-min)))
      (progn
        (unless (overlayp yeah-journal--spinner-row)
          (setq yeah-journal--spinner-row (make-overlay 1 1 nil t)))
        (move-overlay yeah-journal--spinner-row
                      (1- (point-max)) (point-max))
        (overlay-put yeah-journal--spinner-row
                     'after-string (yeah-journal--spinner-row-text)))
    (when (overlayp yeah-journal--spinner-row)
      (delete-overlay yeah-journal--spinner-row)
      (setq yeah-journal--spinner-row nil))))

(defun yeah-journal--below-count ()
  "Return the lines of the transcript below the reading place.
The reading place is the point of the journal, the place the follow
of a new output reads.  Nil when it stands at the end of the
transcript, where the journal follows the output on its own.  The
count is taken once per change of the buffer and of the place: the
mode line asks on every redisplay and on every tick of the live
indicator, and a long journal must not be walked that often.  The
count is the lines that begin after the line of the reading place;
the empty line a trailing newline opens is no line to read and is
not counted."
  (let ((place (cons (buffer-chars-modified-tick) (point)))
        (end (point-max)))
    (when (and (> end (point-min))
               (eq ?\n (char-before end)))
      (setq end (1- end)))
    (unless (and yeah-journal--below-cached
                 (equal (car yeah-journal--below-cached) place))
      (setq yeah-journal--below-cached
            (cons place (when (> end (point))
                          (- (line-number-at-pos end)
                             (line-number-at-pos (point)))))))
    (let ((lines (cdr yeah-journal--below-cached)))
      (and lines (> lines 0) lines))))

(defun yeah-journal--mode-line ()
  "Return the mode-line format of this journal buffer.
The pulse of the run: the live indicator and its elapsed time while
the run is alive, then the state, the model and the human usage; and
how far below the reading place the transcript goes on.
The eval cannot raise: an error inside the pulse would stand as an
empty mode line -- the silence the person reads as a broken app (the
phone run of 2026-12-27, v0.66).  The refusal is named in the line
itself, and the message rides to *Messages* for the journal of the
trouble."
  (let ((journal yeah-journal--current))
    (condition-case err
        (if journal
            (yeah-mode-line-journal
             (yeah-journal-view journal)
             ;; the live indicator, while the run is alive
             (when yeah-journal--spinner-timer
               (yeah-journal--spinner-glyph))
             (when (and yeah-journal--spinner-timer
                        yeah-journal--spinner-start)
               (yeah-journal--spinner-elapsed))
             (yeah-perm-grants-count)
             yeah-approval-ui--blink
             ;; The width composes the line: the metrics stand at the right
             ;; edge while the person keeps the NANO composition on.
             (when yeah-presentation-mode-line
               (yeah-journal--header-width))
             ;; The arguments are positional: a new one rides last, and
             ;; `yeah-mode-line-journal' says what each place means.
             (when yeah-presentation-below
               (yeah-journal--below-count)))
          (yeah-mode-line-plain "journal"))
      (error
       (let ((reason (error-message-string err)))
         (message "yeah-journal mode line refused: %s" reason)
         (yeah-mode-line-plain
          (format "journal refused the pulse: %.70s" reason)))))))

(defun yeah-journal--spinner-stop (journal)
  "Stop the live indicator of JOURNAL."
  (let ((buffer (yeah-journal-buffer journal))
        timer)
    (when (buffer-live-p buffer)
      (with-current-buffer buffer
        (setq timer yeah-journal--spinner-timer
              yeah-journal--spinner-timer nil
              yeah-journal--spinner-start nil)
        (yeah-journal--spinner-row-sync)
        (force-mode-line-update)))
    (when (timerp timer)
      (cancel-timer timer))))

(defun yeah-journal--spinner-sync (journal)
  "Start or stop the live indicator of JOURNAL from its view's state."
  (if (not (buffer-live-p (yeah-journal-buffer journal)))
      journal
  (with-current-buffer (yeah-journal-buffer journal)
    (let ((live (and yeah-journal-spinner
                     (not noninteractive)
                     (yeah-journal--state-live-p
                      (plist-get (plist-get (yeah-journal-view journal)
                                            :status)
                                 :state)))))
      (cond
       ((and live yeah-journal--spinner-timer)
        (force-mode-line-update))
       (live
        (unless yeah-journal--spinner-start
          (setq yeah-journal--spinner-start (float-time)))
        (setq yeah-journal--spinner-timer
              (run-at-time 1 1 #'yeah-journal--spinner-tick journal)))
       (yeah-journal--spinner-timer
        (yeah-journal--spinner-stop journal))))
    (yeah-journal--spinner-row-sync)
    journal)))

(defun yeah-journal-full-render (journal &optional view)
  "Render VIEW, or the current view, from scratch in JOURNAL."
  (let* ((buffer (yeah-journal-buffer journal))
         (view (or view (yeah-journal-view journal))))
    (if (not (buffer-live-p buffer))
        journal
      (let ((state (yeah-journal--save-window-state buffer)))
    (with-current-buffer buffer
      (let ((inhibit-read-only t))
        (erase-buffer)
        (setf (yeah-journal-blocks journal) (make-hash-table :test 'equal))
        (setf (yeah-journal-sources journal) (make-hash-table :test 'equal))
        (insert "# Yeah session\n\n")
        (setf (yeah-journal-view journal) view)
        (setq header-line-format
              '(:eval (yeah-journal--header
                       (yeah-journal-view (yeah-journal--current))
                       (yeah-journal--header-width))))
        (force-mode-line-update)))
    (yeah-journal--apply-view journal view)
    (yeah-journal--restore-window-state buffer state nil)
    (yeah-journal--apply-margins)
    journal))))

;;;; The driver of the buffer

(defun yeah-journal--driver (journal)
  "Return JOURNAL's driver."
  (yeah-journal-driver journal))

(defun yeah-journal-capability-p (journal capability)
  "Return non-nil when JOURNAL supports CAPABILITY."
  (memq capability (plist-get (yeah-journal--driver journal) :capabilities)))

(defun yeah-journal--call-driver (journal capability &rest arguments)
  "Call JOURNAL's CAPABILITY callback with ARGUMENTS.
Signal `user-error' when the capability is unavailable."
  (unless (yeah-journal-capability-p journal capability)
    (signal 'user-error
            (list (format "yeah: %s is not available in this session" capability))))
  (let ((callback (plist-get (yeah-journal--driver journal) capability)))
    (unless (functionp callback)
      (signal 'user-error
              (list (format "yeah: %s has no callback" capability))))
    (apply callback arguments)))

(defun yeah-journal-submit (journal text &optional context)
  "Submit TEXT and optional CONTEXT to JOURNAL's driver."
  (unless (stringp text)
    (signal 'user-error "yeah: the prompt is not text"))
  (when (string-empty-p (string-trim text))
    (signal 'user-error "yeah: the prompt is empty"))
  (yeah-journal--call-driver journal :ask text context nil))

(defun yeah-journal-submit-steering (journal text &optional context)
  "Submit steering TEXT and optional CONTEXT to JOURNAL's driver."
  (unless (stringp text)
    (signal 'user-error "yeah: the steering is not text"))
  (when (string-empty-p (string-trim text))
    (signal 'user-error "yeah: the steering is empty"))
  (yeah-journal--call-driver journal :steer text context nil))

(defun yeah-journal-ask (journal &optional prompt)
  "Ask JOURNAL, optionally using PROMPT, through its driver."
  (yeah-journal-submit journal (or prompt (read-string "Yeah ask: "))))

(defun yeah-journal-steer (journal &optional prompt)
  "Steer JOURNAL, optionally using PROMPT, through its driver."
  (yeah-journal-submit-steering
   journal (or prompt (read-string "Yeah steering: "))))

(defun yeah-journal-cancel (journal)
  "Cancel the active work of JOURNAL."
  (yeah-journal--call-driver journal :cancel nil))

(defun yeah-journal-ask-command ()
  "Compose a new prompt for the current journal.
The composer belongs to the session: an unsent draft of that
session keeps its words while the session is current, and the
composer shows in the narrow bottom window of the layout."
  (interactive)
  (let* ((journal (yeah-journal--current))
         (session (plist-get (yeah-journal-view journal) :session))
         (id (plist-get session :id)))
    (yeah-compose-open
     (lambda (text context)
       (yeah-journal-submit journal text context))
     :ask nil id (current-buffer))))

(defun yeah-journal-steer-command ()
  "Compose steering for the current journal.
The steering composer belongs to the session like the ask
composer, and shows in the same bottom window of the layout."
  (interactive)
  (let* ((journal (yeah-journal--current))
         (session (plist-get (yeah-journal-view journal) :session))
         (id (plist-get session :id)))
    (yeah-compose-open
     (lambda (text context)
       (yeah-journal-submit-steering journal text context))
     :steering nil id (current-buffer))))

(defun yeah-journal-open-composer-command ()
  "Open or focus the composer of the current journal.
The composer follows the journal on the screen; closing it is the
job of the composer's own ✕, never of a global toggle."
  (interactive)
  (yeah-journal-ask-command))

(defun yeah-journal-toggle-composer-command ()
  "Legacy toggle of the current journal's composer.
The phone's «Написать» opens or focuses the composer and its own
✕ closes it; this command stays for keyboard callers."
  (interactive)
  (if (yeah-layout-hide-composer)
      nil
    (yeah-journal-ask-command)))

(defun yeah-journal-cancel-command ()
  "Cancel the current journal through its driver."
  (interactive)
  (yeah-journal-cancel (yeah-journal--current)))

;;;; The life of a session in the buffer

(defun yeah-journal--current ()
  "Return the journal in the current buffer, or signal an error."
  (unless (derived-mode-p 'yeah-journal-mode)
    (signal 'user-error "yeah: current buffer is not a Yeah journal"))
  (unless yeah-journal--current
    (signal 'user-error "yeah: current buffer has no Yeah journal"))
  yeah-journal--current)

(defun yeah-journal-current ()
  "Return the journal in the current buffer."
  (yeah-journal--current))

(defun yeah-journal-current-session ()
  "Return the session metadata of the current journal."
  (plist-get (yeah-journal-view (yeah-journal--current)) :session))

(defun yeah-journal-close (journal)
  "Close JOURNAL, cancelling its pending update."
  (when (yeah-journal-timer journal)
    (cancel-timer (yeah-journal-timer journal))
    (setf (yeah-journal-timer journal) nil))
  (setf (yeah-journal-pending journal) nil)
  (yeah-journal--spinner-stop journal)
  (when-let* ((callback (plist-get (yeah-journal--driver journal) :close)))
    (funcall callback))
  (when (buffer-live-p (yeah-journal-buffer journal))
    (with-current-buffer (yeah-journal-buffer journal)
      (setq yeah-journal--current nil)))
  journal)

(defun yeah-journal-open (driver &optional view buffer-name)
  "Open a journal for DRIVER, rendering VIEW.
BUFFER-NAME names the transcript buffer.  Return the journal."
  (let* ((name (or buffer-name "*Yeah*"))
         (buffer (generate-new-buffer name))
         (journal (yeah-journal--make
                   :buffer buffer
                   :driver driver
                   :blocks (make-hash-table :test 'equal))))
    (with-current-buffer buffer
      (yeah-journal-mode)
      (setq yeah-journal--current journal)
      (setq yeah-journal--view-level
            (if (eq yeah-journal-preset 'audit)
                'journal
              yeah-journal-default-view))
      (setq buffer-read-only nil))
    (when view
      (setf (yeah-journal-view journal) view)
      (yeah-journal-full-render journal view))
    (when-let* ((session (and view (plist-get view :session))))
      (yeah-sidebar-note-current
       (plist-get session :project) (plist-get session :id)))
    (with-current-buffer buffer
      (setq buffer-read-only t))
    journal))

;;;; Navigation and commands

(defun yeah-journal--next-block (journal direction)
  "Move to the next block in DIRECTION within the JOURNAL buffer."
  (let* ((buffer (yeah-journal-buffer journal))
         (entries (sort (copy-sequence (hash-table-values (yeah-journal-blocks journal)))
                        (lambda (left right)
                          (< (marker-position (car (cdr left)))
                             (marker-position (car (cdr right)))))))
         (positions (mapcar (lambda (entry) (marker-position (car (cdr entry)))) entries))
         (current (with-current-buffer buffer (point)))
         (target (cond
                  ((> direction 0)
                   (or (seq-find (lambda (position) (> position current)) positions)
                       (car positions)))
                  (t
                   (or (seq-find (lambda (position) (< position current))
                                 (reverse positions))
                       (car (reverse positions)))))))
    (when target
      (with-current-buffer buffer
        (goto-char (min (point-max) target))))))

(defun yeah-journal-goto-next ()
  "Go to the next journal block."
  (interactive)
  (yeah-journal--next-block (yeah-journal--current) 1))

(defun yeah-journal-goto-previous ()
  "Go to the previous journal block."
  (interactive)
  (yeah-journal--next-block (yeah-journal--current) -1))

(defun yeah-journal--entry-hidden-p ()
  "Return non-nil when the body of the heading at point is hidden."
  (save-excursion
    (outline-back-to-heading)
    (outline-end-of-heading)
    (and (< (point) (point-max))
         (get-char-property (point) 'invisible))))

(defun yeah-journal--subtree-hidden-p ()
  "Return non-nil when the first heading below point is hidden."
  (save-excursion
    (and (outline-next-heading)
         (get-char-property (point) 'invisible))))

(defun yeah-journal-toggle-fold ()
  "Toggle the fold of the journal block at point.
The machinery of the run (tool and approval lines, the activity) folds
its details and its children; a message heading keeps the outline
children toggle."
  (interactive)
  (when (save-excursion (beginning-of-line) (outline-on-heading-p t))
    (save-excursion
      (beginning-of-line)
      (cond
       ((>= (funcall outline-level) 2)
        (if (yeah-journal--entry-hidden-p)
            (outline-show-entry)
          (let ((inhibit-read-only t))
            (outline-hide-entry))))
       ((get-text-property (point) 'yeah-journal-machine)
        (if (yeah-journal--subtree-hidden-p)
            (outline-show-subtree)
          (let ((inhibit-read-only t))
            (outline-hide-subtree))))
       (t
        (outline-toggle-children))))))

(defun yeah-journal-refresh ()
  "Render the current journal again from its view."
  (interactive)
  (yeah-journal--refresh-view (yeah-journal--current)))

(defvar yeah-journal-profile-scroll-last nil
  "The last bounded scroll sample, as an alist, or nil.")

(defun yeah-journal-profile ()
  "Return a compact performance profile of the current journal.
The answer is an alist of scalar values suitable for JSON: buffer
size, block counts, the last view-application time and the last
explicit scroll sample.  It reads state; it does not change the
journal."
  (let ((buffer
         (or (and (derived-mode-p 'yeah-journal-mode)
                  yeah-journal--current
                  (current-buffer))
             (and (fboundp 'yeah-mobile--journal-buffer)
                  (yeah-mobile--journal-buffer)))))
    (when (buffer-live-p buffer)
      (with-current-buffer buffer
        (when yeah-journal--current
          (let* ((view (yeah-journal-view yeah-journal--current))
                 (blocks (plist-get view :blocks))
                 (visible (yeah-journal--visible-blocks view))
                 (kind-count
                  (lambda (kind source)
                    (cl-count-if (lambda (block)
                                   (eq (plist-get block :kind) kind))
                                 source))))
            (append
       (list
        (cons 'buffer_chars (buffer-size))
        (cons 'buffer_lines (line-number-at-pos (point-max)))
        (cons 'buffer_overlays
              (length (overlays-in (point-min) (point-max))))
        (cons 'blocks (length blocks))
        (cons 'visible_blocks (length visible))
        (cons 'bookkeeping
              (funcall kind-count :bookkeeping blocks))
        (cons 'activities
              (funcall kind-count :activity blocks))
        (cons 'tool_blocks
              (cl-loop for block in blocks
                       when (eq (plist-get block :kind) :activity)
                       sum (cl-count-if
                            (lambda (child)
                              (eq (plist-get child :kind) :tool))
                            (plist-get block :children))))
        (cons 'preset (format "%s" (or yeah-journal-preset 'minimal)))
        (cons 'view_level
              (format "%s" (yeah-journal--view-level)))
        (cons 'last_update_ms
              (or yeah-journal--last-update-ms :null))
        (cons 'last_update_gcs
              (or yeah-journal--last-update-gc 0))
        (cons 'last_update_gc_seconds
              (or yeah-journal--last-update-gc-seconds 0.0))
        (cons 'service_view_ms
              (if (bound-and-true-p yeah-service-ui--last-view-ms)
                  yeah-service-ui--last-view-ms
                :null))
        (cons 'service_view_gcs
              (if (bound-and-true-p yeah-service-ui--last-view-gc)
                  yeah-service-ui--last-view-gc
                0))
        (cons 'scroll_last
              (or yeah-journal-profile-scroll-last :null))))))))))

(defun yeah-journal-profile-scroll (&optional steps)
  "Measure STEPS pixel scroll steps in the current journal window.
STEPS defaults to 20; each step is 20 pixels.  The original window
start and point are restored after the sample.  The answer is saved
in `yeah-journal-profile-scroll-last' and returned as an alist."
  (interactive "p")
  (let* ((steps (max 1 (or steps 20)))
         (window (get-buffer-window (current-buffer)))
         (buffer (current-buffer)))
    (unless window
      (user-error "No visible window shows this journal"))
    (unless (fboundp 'pixel-scroll-precision-scroll-down)
      (user-error "Pixel scrolling is not available"))
    (let ((start (window-start window))
          (point (window-point window))
          (started (float-time))
          (g0 gcs-done)
          (gc0 gc-elapsed))
      (save-selected-window
        (select-window window)
        (unwind-protect
            (progn
              (dotimes (_ steps)
                (pixel-scroll-precision-scroll-down 20))
              (set-window-start window start)
              (set-window-point window point)
              (redisplay t))
          (set-window-start window start)
          (set-window-point window point)
          (redisplay t)))
      (with-current-buffer buffer
        (setq yeah-journal-profile-scroll-last
              (list
               (cons 'steps steps)
               (cons 'pixel_step 20)
               (cons 'ms (* 1000 (- (float-time) started)))
               (cons 'gcs (- gcs-done g0))
               (cons 'gc_seconds (- gc-elapsed gc0))))))))

(defun yeah-journal-bury ()
  "Bury the current journal buffer."
  (interactive)
  (bury-buffer))

(defun yeah-journal-export ()
  "Export the current journal through its driver."
  (interactive)
  (yeah-journal--call-driver (yeah-journal--current) :export nil))

(defun yeah-journal-diff ()
  "Show a diff through the current journal's driver."
  (interactive)
  (yeah-journal--call-driver (yeah-journal--current) :diff nil))

(defun yeah-journal--open-current-block ()
  "Open the journal block at point through its driver."
  (interactive)
  (yeah-journal--call-driver (yeah-journal--current) :open nil))

(defun yeah-journal--block-entry-at-point ()
  "Return the entry of the rendered block around point, or nil.
An entry is (TEXT START END): the text the projection rendered and
the markers of its span.  The spans do not overlap, and where two
meet -- the end of one block on the first character of the next --
the block that begins there wins: the cursor stands on its line.
Nil when point is outside every block, on the title line of the
session for example."
  (let ((found nil)
        (latest nil))
    (when yeah-journal--current
      (maphash (lambda (_id entry)
                 (let ((start (marker-position (nth 1 entry)))
                       (end (marker-position (nth 2 entry))))
                   (when (and start end
                              (<= start (point)) (<= (point) end)
                              (or (null latest) (< latest start)))
                     (setq latest start
                           found entry))))
               (yeah-journal-blocks yeah-journal--current)))
    found))

(defun yeah-journal--row-starts (text)
  "Return the offsets of the first characters of the rows of TEXT."
  (let ((starts (list 0))
        (pos 0))
    (while (setq pos (string-search "\n" text pos))
      (push (1+ pos) starts)
      (setq pos (1+ pos)))
    (vconcat (nreverse starts))))

(defun yeah-journal--row-at (starts offset)
  "Return the index of the row at OFFSET.
STARTS are the offsets of the first characters of the rows of one
text; OFFSET counts the characters before it.  An OFFSET past the
text reads as its last row."
  (let ((index 0))
    (while (and (< (1+ index) (length starts))
                (>= offset (aref starts (1+ index))))
      (setq index (1+ index)))
    index))

(defun yeah-journal--block-body (text offset)
  "Return the body, without properties, of the section of TEXT at OFFSET.
The section is the innermost heading at or above the row of OFFSET;
a heading is a line whose stars carry `yeah-journal-heading', the tag
the renderer puts on the headings it draws, so a bullet the person
typed opens nothing.  The body is the text under that heading up to
the next heading that is not deeper.  The rule that separates one
turn from the next and every heading line are chrome and stay out.
A block that opens no heading -- a quiet one-line event -- is its own
body, and the dot that marks the line stays behind."
  (let* ((plain (yeah-journal--plain text))
         (starts (yeah-journal--row-starts plain))
         (index (yeah-journal--row-at starts offset))
         (level (get-text-property (aref starts index)
                                   'yeah-journal-heading text)))
    (while (and (not level) (> index 0))
      (setq index (1- index)
            level (get-text-property (aref starts index)
                                     'yeah-journal-heading text)))
    (if (not level)
        (string-remove-prefix "· " plain)
      (let ((end (1+ index)))
        (while (and (< end (length starts))
                    (let ((other (get-text-property (aref starts end)
                                                    'yeah-journal-heading
                                                    text)))
                      (or (not other) (> other level))))
          (setq end (1+ end)))
        (substring plain
                   (aref starts (1+ index))
                   (if (< end (length starts))
                       (1- (aref starts end))
                     (length plain)))))))

(defun yeah-journal-copy-at-point ()
  "Copy the body of the journal section at point.
The section is the innermost heading at or above point: a message, a
call, the whole of an activity, a quiet line.  The body is the text
under that heading up to the next heading that is not deeper -- the
words the person said, the words the run answered, the arguments and
the result of a call.  The heading line, the markers and every text
property stay behind: the words reach the kill ring as they were
recorded, ready to paste.  Outside every block, or on a section
without a body, the command says so and copies nothing."
  (interactive)
  (let* ((entry (yeah-journal--block-entry-at-point))
         (body (and entry
                    (string-trim
                     (yeah-journal--block-body
                      (car entry)
                      (- (point) (marker-position (nth 1 entry))))
                     "\n"))))
    (cond
     ((not entry) (user-error "No Yeah block at point"))
     ((string-blank-p body) (user-error "The block at point carries no body"))
     (t (kill-new body)
        (message "Yeah: copied the body of the block (%d characters)"
                 (length body))))))

(transient-define-prefix yeah-journal-menu ()
  "Transient menu for a Yeah journal."
  [["Session"]
   ("Ask" yeah-journal-ask-command :transient t)
   ("Write" yeah-journal-open-composer-command :transient t)
   ("Steer" yeah-journal-steer-command :transient t)
   ("Cancel" yeah-journal-cancel-command :transient t)]
  [["View"]
   ("Next" yeah-journal-goto-next :transient t)
   ("Previous" yeah-journal-goto-previous :transient t)
   ("w" "Copy body" yeah-journal-copy-at-point :transient t)
   ("Refresh" yeah-journal-refresh :transient t)
   ("Toggle view" yeah-journal-toggle-view :transient t)
   ("Export" yeah-journal-export :transient t)]
  [["Other"]
   ("Diff" yeah-journal-diff :transient t)
   ("Bury" yeah-journal-bury :transient t)])

(defvar yeah-journal-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "a") #'yeah-journal-ask-command)
    (define-key map (kbd "i") #'yeah-journal-open-composer-command)
    (define-key map (kbd "s") #'yeah-journal-steer-command)
    (define-key map (kbd "c") #'yeah-journal-cancel-command)
    (define-key map (kbd "d") #'yeah-journal-diff)
    (define-key map (kbd "e") #'yeah-journal-export)
    (define-key map (kbd "g") #'yeah-journal-refresh)
    (define-key map (kbd "q") #'yeah-journal-bury)
    (define-key map (kbd "v") #'yeah-journal-toggle-view)
    (define-key map (kbd "w") #'yeah-journal-copy-at-point)
    (define-key map (kbd "n") #'yeah-journal-goto-next)
    (define-key map (kbd "p") #'yeah-journal-goto-previous)
    (define-key map (kbd "TAB") #'yeah-journal-toggle-fold)
    (define-key map (kbd "RET") #'yeah-journal--open-current-block)
    (define-key map (kbd "?") #'yeah-journal-menu)
    (define-key map (kbd "l") #'yeah-sidebar-toggle)
    map)
  "Keymap for `yeah-journal-mode'.")

(easy-menu-define yeah-journal-menu-bar yeah-journal-mode-map
  "Menu for the Yeah journal."
  '("Yeah"
    ["Ask" yeah-journal-ask-command]
    ["Write" yeah-journal-open-composer-command]
    ["Steer" yeah-journal-steer-command]
    ["Cancel" yeah-journal-cancel-command]
    "-"
    ["Next block" yeah-journal-goto-next]
    ["Previous block" yeah-journal-goto-previous]
    ["Copy body of block" yeah-journal-copy-at-point]
    ["Refresh" yeah-journal-refresh]
    ["Toggle chat/journal view" yeah-journal-toggle-view]
    ["Export" yeah-journal-export]
    ["Sidebar" yeah-sidebar-toggle]
    "-"
    ["Diff" yeah-journal-diff]
    ["Bury" yeah-journal-bury]))

(defun yeah-journal--apply-margins ()
  "Center the transcript of this journal in its window.
The margins live on the windows that show the journal and only on a
graphic display wide enough to spare the body; the phone and the
narrow window read the text edge to edge."
  (when (window-live-p (selected-window))
    (if (and yeah-presentation-margins (display-graphic-p))
        (yeah-layout-center (selected-window)
                            yeah-presentation-body-width)
      (set-window-margins (selected-window) 0 0))
    ;; Thin lines between the windows while the switch is on; off puts
    ;; the dividers of the frame back to what they carried.
    (if yeah-presentation-dividers
        (yeah-layout-thin-dividers (window-frame (selected-window)))
      (yeah-layout-thin-dividers-reset (window-frame (selected-window))))))

(define-derived-mode yeah-journal-mode special-mode "Yeah"
  "A read-only journal of one Yeah session."
  (require 'yeah-mode-line)
  (setq-local mode-line-format '(:eval (yeah-journal--mode-line)))
  ;; The journal never asks redisplay to center the reading place: a
  ;; point the display engine would center is the end of the journal
  ;; in the middle of the window, the bottom half blank (the walk of
  ;; 2026-12-31).  Conservative scrolling brings a point that left
  ;; the window back by whole lines; the pin of the live output pins
  ;; by `recenter', which holds its ground whatever the value.
  (setq-local scroll-conservatively 101)
  (setq-local outline-regexp "^\\*+ ")
  (outline-minor-mode 1)
  (visual-line-mode 1)
  ;; The lines breathe where the display has pixels to spare.
  (when-let* ((spacing (yeah-presentation-typography-line-spacing)))
    (setq-local line-spacing spacing))
  (yeah-faces-adopt)
  (add-hook 'window-configuration-change-hook
            #'yeah-journal--apply-margins nil t)
  (yeah-journal--apply-margins)
  (add-hook 'kill-buffer-hook
            (lambda ()
              (when yeah-journal--spinner-timer
                (cancel-timer yeah-journal--spinner-timer)
                (setq yeah-journal--spinner-timer nil))
              (when yeah-journal--current
                (yeah-journal-close yeah-journal--current)))
            nil t))

(defvar yeah-journal--refit-timer nil
  "The pending re-render a zoom asked for.
A pinch of the finger crosses many steps of `text-scale-set'; the
render waits for the gesture to settle instead of running beside
every step.")

(defun yeah-journal--refit-after-zoom (&rest _)
  "Schedule a fresh render of the journal after a zoom.
The rows fit the window they show in: a zoom that changes the font
changes the count of columns, and a row fitted to the old count
keeps a width the window no longer has -- the space the zoom freed
stands empty until the row is drawn again.  The schedule rides a
short timer, so a pinch that crosses many steps renders once."
  (let ((journal (and (boundp 'yeah-journal--current)
                      yeah-journal--current)))
    (when (and journal (buffer-live-p (yeah-journal-buffer journal)))
      (when yeah-journal--refit-timer
        (cancel-timer yeah-journal--refit-timer))
      (setq yeah-journal--refit-timer
            (run-at-time
             0.3 nil
             (lambda (journal)
               (setq yeah-journal--refit-timer nil)
               (when (buffer-live-p (yeah-journal-buffer journal))
                 (yeah-journal-full-render journal)))
             journal)))))

(when (fboundp 'text-scale-set)
  (advice-add 'text-scale-set :after #'yeah-journal--refit-after-zoom))

(provide 'yeah-journal)
;;; yeah-journal.el ends here
