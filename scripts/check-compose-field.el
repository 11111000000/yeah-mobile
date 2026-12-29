;;; check-compose-field.el --- the composer owns its Send and its journal -*- lexical-binding: t; -*-
;;
;; Verifier of the phone composer contract:
;; - the journal toolbar opens a composer, never sends;
;; - the composer toolbar has neither Input nor Send;
;; - Send is a real read-only button inside the field footer;
;; - the prompt excludes the footer and the placeholder;
;; - the composer remembers the journal it was opened for;
;; - body buttons and sidebar lines answer finger and stylus roads.
;;
;; Exit codes: 0 -- contract holds; 1 -- it broke.

;;; Code:

(require 'cl-lib)
(require 'button)
(require 'yeah-touch)
(require 'yeah-compose)

(defvar check-compose-field--failures nil
  "The failures this check found.")

(defun check-compose-field--note (ok what)
  "Record WHAT unless OK holds."
  (unless ok
    (push what check-compose-field--failures)))

(defun check-compose-field--has-key (map key)
  "Return non-nil when MAP binds KEY to a command."
  (let ((binding (and (keymapp map) (lookup-key map key))))
    (and binding
         (not (eq binding 'undefined))
         (commandp binding))))

(let ((journal (with-temp-buffer
                 (setq major-mode 'yeah-journal-mode)
                 (yeah-touch--build-tool-bar-map)))
      (composer (with-temp-buffer
                  (setq major-mode 'yeah-compose-mode)
                  (yeah-touch--build-tool-bar-map)))
      (foreign (with-temp-buffer
                 (setq major-mode 'fundamental-mode)
                 (yeah-touch--build-tool-bar-map))))
  (check-compose-field--note
   (and (lookup-key journal [input])
        (not (lookup-key journal [send])))
   "the journal toolbar must carry Input/Write and no Send")
  (check-compose-field--note
   (and (not (lookup-key composer [input]))
        (not (lookup-key composer [send])))
   "the composer toolbar must carry neither Input nor Send")
  (check-compose-field--note
   (and (not (lookup-key foreign [input]))
        (not (lookup-key foreign [send])))
   "a foreign toolbar must carry neither Input nor Send"))

(with-temp-buffer
  (setq major-mode 'yeah-journal-mode)
  (let ((strip (cl-letf (((symbol-function 'yeah-touch--context-live-p)
                          (lambda () nil)))
                 (yeah-touch--header-strip))))
    (check-compose-field--note
     (and (string-match-p (yeah-tr "Write") strip)
          (not (string-match-p "[×✕]" strip)))
     "the journal strip must carry Write and no fake close")))

(let* ((owner (get-buffer-create "*compose-field-owner*"))
       (sent nil)
       (target (lambda (text _context) (setq sent text)))
       (composer (yeah-compose-open target :ask nil "field-check" owner)))
  (with-current-buffer composer
    (check-compose-field--note
     (and (string-empty-p (yeah-compose-prompt))
          (yeah-compose--footer-start)
          (and yeah-compose--placeholder-overlay t))
     "the empty composer must show its hint and footer")
    (check-compose-field--note
     (eq (yeah-compose--owner-buffer) owner)
     "the composer did not remember its journal owner")
    (check-compose-field--note
     (eq (yeah-touch--context-journal-buffer) owner)
     "the touch context lost the composer owner")
    (let* ((end (point-max))
           (map (get-text-property (1- end) 'keymap)))
      (dolist (key '([down-mouse-1] [down-mouse-3]
                     [mouse-1] [mouse-3]
                     [drag-mouse-1] [drag-mouse-3] "\r"))
        (check-compose-field--note
         (check-compose-field--has-key map key)
         (format "the in-field Send lost %S" key)))
      (check-compose-field--note
       (eq (get-text-property (yeah-compose--footer-start)
                              'read-only)
           t)
       "the in-field footer is not read-only"))
    (insert "текст для модели")
    (check-compose-field--note
     (string= (yeah-compose-prompt) "текст для модели")
     "the prompt included the Send footer or lost user text")
    (check-compose-field--note
     (null yeah-compose--placeholder-overlay)
     "the placeholder survived the first input")
    (yeah-compose--replace-prompt "draft")
    (check-compose-field--note
     (and (string= (yeah-compose-prompt) "draft")
          (yeah-compose--footer-start))
     "replacing the prompt destroyed its footer")
    (yeah-compose-send))
  (check-compose-field--note
   (string= sent "draft")
   "Send did not hand the prompt text to its target")
  (check-compose-field--note
   (not (buffer-live-p composer))
   "Send did not close the composer"))

;; An existing draft follows the journal that opened it again.
(let* ((owner-a (get-buffer-create "*compose-owner-a*"))
       (owner-b (get-buffer-create "*compose-owner-b*"))
       (target-a (lambda (_text _context) nil))
       (target-b (lambda (_text _context) nil))
       (composer (yeah-compose-open target-a :ask nil "owner-check" owner-a)))
  (with-current-buffer composer
    (yeah-compose-open target-b :ask nil "owner-check" owner-b)
    (check-compose-field--note
     (and (eq yeah-compose--target target-b)
          (eq (yeah-compose--owner-buffer) owner-b))
     "an existing draft did not follow the journal that reopened it"))
  (when (buffer-live-p composer)
    (kill-buffer composer)))

(with-temp-buffer
  (yeah-touch--insert-button "body" 'action #'ignore)
  (let ((map (overlay-get (button-at (point-min)) 'keymap)))
    (check-compose-field--note
     (eq map yeah-touch--button-map)
     "insert-button did not receive the phone body keymap")
    (dolist (key '([down-mouse-1] [down-mouse-3]
                   [mouse-1] [mouse-2] [mouse-3]
                   [drag-mouse-1] [drag-mouse-3]
                   [touchscreen-down] "\r"))
      (check-compose-field--note
       (check-compose-field--has-key map key)
       (format "the body button lost %S" key)))))

(let ((map (yeah-touch--press-keymap #'ignore)))
  (dolist (key '([down-mouse-1] [down-mouse-3]
                 [mouse-1] [mouse-2] [mouse-3]
                 [drag-mouse-1] [drag-mouse-3] "\r"))
    (check-compose-field--note
     (check-compose-field--has-key map key)
     (format "the buffer press road lost %S" key))))

(dolist (failure check-compose-field--failures)
  (message "compose-field: %s" failure))
(if check-compose-field--failures
    (kill-emacs 1)
  (message "compose-field: prompt, footer, owner and touch road hold")
  (kill-emacs 0))

;;; check-compose-field.el ends here
