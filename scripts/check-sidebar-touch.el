;;; check-sidebar-touch.el --- the phone answers its own windows -*- lexical-binding: t; -*-
;;
;; The verifier of the claim `the-phone-answers-its-own-window': a
;; session line opens on a tap, the sidebar header carries Обновить and
;; Закрыть, the agent window keeps its own verbs, Stop rides only with
;; a live run, the session list is not duplicated, a foreign window
;; rides no strip, and a header button answers the stylus button.

(require 'cl-lib)
(require 'yeah-sidebar)
(require 'yeah-touch)
(require 'yeah-doctor-ui)

(condition-case err
    (progn
      (let ((line (yeah-sidebar--line
                   (list :id "s1" :title "Test" :status 'completed :mtime nil)
                   nil)))
        (let ((map (get-text-property 0 'keymap line)))
          (unless (and (keymapp map)
                       (lookup-key map [mouse-1])
                       (lookup-key map [mouse-3])
                       (lookup-key map [down-mouse-1])
                       (lookup-key map [down-mouse-3])
                       (lookup-key map [drag-mouse-1])
                       (lookup-key map [drag-mouse-3]))
            (error "a session line does not answer a tap: %S" map))))
      (let ((btn (yeah-touch--header-button "X" #'ignore)))
        (let ((map (get-text-property 0 'keymap btn)))
          (unless (lookup-key map [header-line mouse-3])
            (error "the header button misses the stylus button"))
          (unless (lookup-key map [header-line drag-mouse-3])
            (error "the header button misses the stylus slide"))
          (unless (lookup-key map [header-line drag-mouse-1])
            (error "the header button misses the sliding finger"))
          ;; The control: the drag road must bite by staying, not by
          ;; firing blind.  A slide that stayed on the strip runs the
          ;; button; a swipe that left the header line runs nothing --
          ;; the walk of 2026-12-23 forbids the button a scroll fired.
          ;; The positions wear the shape `event-end' returns: window,
          ;; area or point, the x-y pair, and the rest of the fields.
          (let* ((ran nil)
                 (probe (yeah-touch--release (lambda () (setq ran t))))
                 (here (list (selected-window) 'header-line '(1 . 1)
                             nil nil nil nil nil nil nil nil))
                 (there (list (selected-window) 1 '(1 . 1)
                              nil nil nil nil nil nil nil nil)))
            (funcall probe (list 'drag-mouse-3 here there))
            (when ran
              (error "a drag that left the strip fired the button"))
            (funcall probe (list 'drag-mouse-3 here here))
            (unless ran
              (error "a stylus slide that stayed did not fire")))))
      (let ((report (with-temp-buffer
                      (let ((inhibit-read-only t))
                        (insert (yeah-doctor-ui--render
                                 (list (list :name "Probe" :status :ok
                                             :detail "d")))))
                      (buffer-string)))
            (name-at nil) (status-at nil))
        (with-temp-buffer
          (insert report)
          (setq name-at (string-match "Probe" (buffer-string)))
          (setq status-at (string-match "— OK" (buffer-string))))
        (unless (and name-at status-at (< name-at status-at))
          (error "the doctor prints its status before the text")))
      (let ((displayed (get-buffer-create "*test-displayed-journal*")))
        (with-current-buffer displayed
          (setq major-mode 'yeah-journal-mode))
        (set-window-buffer nil displayed)
        (with-current-buffer (get-buffer-create "*scratch*")
          (unless (eq (yeah-mobile--journal-buffer) displayed)
            (error "the ask does not target the journal on the screen"))))
      (with-temp-buffer
        (setq major-mode 'yeah-journal-mode)
        (let ((strip (yeah-touch--header-strip)))
          (unless (and (string-match-p (yeah-tr "Write") strip)
                       (string-match-p (yeah-tr "Menu") strip))
            (error "the idle agent window lost its own buttons: %S" strip))
          (when (or (string-match-p (yeah-tr "Sessions") strip)
                    (string-match-p (yeah-tr "Stop") strip)
                    (string-match-p "[×✕]" strip))
            (error "the idle agent window carried a foreign or dead verb: %S"
                   strip))))
      (cl-letf (((symbol-function 'yeah-touch--context-live-p)
                 (lambda () t)))
        (with-temp-buffer
          (setq major-mode 'yeah-journal-mode)
          (let ((strip (yeah-touch--header-strip)))
            (unless (string-match-p (yeah-tr "Stop") strip)
              (error "the live agent window lost Stop: %S" strip)))))
      (with-temp-buffer
        (setq major-mode 'fundamental-mode)
        (let ((strip (yeah-touch--header-strip)))
          (unless (string-empty-p strip)
            (error "a foreign window rides the strip: %S" strip))))
      (with-temp-buffer
        (yeah-sidebar-mode)
        ;; The header of the sidebar: the refresh word and the cross
        ;; of every touch screen (the owner's law of 2026-12-29 — a
        ;; window that closes with the word Закрыть where every other
        ;; window closes with a cross is a different act in the same
        ;; place).  The plain text is what the eye reads, so the
        ;; properties — the help-echo among them — are stripped.
        (let ((header (mapconcat (lambda (part)
                                   (if (stringp part) part ""))
                                 (if (listp header-line-format)
                                     header-line-format
                                   (list header-line-format))
                                 "")))
          (unless (and (string-match-p (yeah-tr "Refresh") header)
                       (or (string-match-p "×" header)
                           (string-match-p "✕" header))
                       (not (string-match-p (yeah-tr "Close") header)))
            (error "the sidebar header misses its buttons: %S" header))))
      ;; The pointer follower runs in an idle timer and asks
      ;; `window-list' for the windows of the frame the pointer
      ;; stands on.  `window-list' takes (FRAME MINIBUF WINDOW): the
      ;; phone error of 2026-12-29 — «Error running timer:
      ;; (wrong-type-argument windowp #<frame *Yeah: files* ...>)»,
      ;; ringing on every idle tick while a person read any screen —
      ;; came from the frame riding the third slot.  A batch with no
      ;; pointer never reached the call, so the stub hands the
      ;; follower a pointer that stands on the frame, and the leg
      ;; runs the road the phone runs.
      (let ((buffer (get-buffer-create "*Yeah Sidebar follower*")))
        (with-current-buffer buffer
          (yeah-sidebar-mode)
          (let ((inhibit-read-only t))
            (insert "probe line\n"))
          (cl-letf (((symbol-function 'mouse-pixel-position)
                     (lambda () (cl-list* (selected-frame) 5 5))))
            (yeah-sidebar--hover-follow))
          (cl-letf (((symbol-function 'mouse-pixel-position)
                     (lambda () (cl-list* (selected-frame) 100000 100000))))
            (yeah-sidebar--hover-follow)))
        (kill-buffer buffer))
      ;; The tap without an event: the phone log of 2026-12-28 saw
      ;; `must be bound to an event' where a person had pressed a
      ;; line -- an opened tap that opens nothing is the complaint of
      ;; the sessions themselves.  The command falls back to point.
      (let ((buffer (get-buffer-create "*Yeah Sidebar tap*")))
        (with-current-buffer buffer
          (yeah-sidebar-mode)
          (let ((inhibit-read-only t))
            (erase-buffer)
            (insert (yeah-sidebar--line
                     (list :id "other" :title "Other"
                           :status 'completed :mtime nil) nil))
            (insert (yeah-sidebar--line
                     (list :id "tap-me" :title "Tap"
                           :status 'completed :mtime nil) nil))
            (goto-char (point-min))
            (forward-line 1))
          (let ((opened nil))
            ;; The sidebar's own opener hook: the documented road for
            ;; a caller that stands in for the product (the same one
            ;; check-user-paths takes), so this check loads no gptel.
            (setq-local yeah-sidebar--open
                        (lambda (id) (setq opened id)))
            (yeah-sidebar-open-at-event nil)
            (unless (equal opened "tap-me")
              (error "the eventless tap did not open the line at point: %S"
                     opened)))
          ;; The pointer road: one overlay, never a property per line.
          (let ((inhibit-read-only t))
            (erase-buffer)
            (insert (yeah-sidebar--line
                     (list :id "s1" :title "One"
                           :status 'completed :mtime nil) nil))
            (insert (yeah-sidebar--line
                     (list :id "s2" :title "Two"
                           :status 'completed :mtime nil) nil)))
          (when (get-text-property (point-min) 'mouse-face)
            (error "a sidebar line still wears mouse-face"))
          (yeah-sidebar--hover-set (cons (point-min) (1+ 20)))
          (yeah-sidebar--hover-set (cons (point-min) (1+ 40)))
          (let ((hovers (cl-remove-if-not
                         (lambda (overlay)
                           (eq (overlay-get overlay 'face)
                               'yeah-sidebar-hover))
                         (overlays-in (point-min) (point-max)))))
            (unless (= 1 (length hovers))
              (error "the pointer road made %d hover overlays"
                     (length hovers))))
          ;; A batch peek follows a pointer that is not there: it must
          ;; create nothing.
          (yeah-sidebar--hover-clear)
          (yeah-sidebar--hover-follow)
          (when (cl-remove-if-not
                 (lambda (overlay)
                   (eq (overlay-get overlay 'face) 'yeah-sidebar-hover))
                 (overlays-in (point-min) (point-max)))
            (error "the batch hover peek created an overlay"))
          (kill-buffer buffer)))
      (message "check-sidebar-touch: the phone answers its own windows"))
  (error
   (message "check-sidebar-touch: FAIL %S" (error-message-string err))
   (kill-emacs 1)))
