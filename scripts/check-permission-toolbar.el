;;; check-permission-toolbar.el --- the bar carries the question -*- lexical-binding: t; -*-
;;
;; The verifier of the claim `the-bar-carries-the-waiting-question': a
;; toolbar built while the kernel holds a question carries the
;; Разрешение button first, the tap walks the kernel's raise road, the
;; count rides the label when more than one question waits, an empty
;; queue carries no button, and the default bar of a foreign screen
;; learns the change only when the queue crosses.

(require 'cl-lib)
(require 'image)
(require 'yeah-approval-ui)
(require 'yeah-touch)

(defun check-permission-toolbar--cell (map)
  "Return the permission binding cell of MAP, or nil.
A one-event key rides the keymap as the symbol of its event, and the
cell carries the whole menu-item: (permission menu-item LABEL COMMAND)."
  (assq 'permission (cdr map)))

(defun check-permission-toolbar--label (cell)
  "Return the label of the menu-item binding CELL."
  (and (consp cell) (nth 2 cell)))

(defun check-permission-toolbar--command (cell)
  "Return the command of the menu-item binding CELL."
  (and (consp cell) (nth 3 cell)))

(defun check-permission-toolbar--image (cell)
  "Return the :image of the menu-item binding CELL."
  ;; the cell is the flat menu-item form: (permission menu-item LABEL
  ;; COMMAND :image IMAGE), so the image is the sixth element
  (and (consp cell) (nth 5 cell)))

(condition-case err
    (progn
      ;; the queue fakes are the contract: the layer reads the count
      ;; and the road of the queue, it never owns them
      (cl-letf (((symbol-function 'yeah-approval-ui-count) (lambda () 1))
                ((symbol-function 'yeah-approval-ui-raise) #'ignore)
                ((symbol-function 'yeah-touch--icon) (lambda (_name) nil)))
        (let* ((map (yeah-touch--build-tool-bar-map))
               (cell (check-permission-toolbar--cell map))
               (label (check-permission-toolbar--label cell))
               (command (check-permission-toolbar--command cell)))
          (unless (and (consp cell)
                       (equal label (yeah-tr "Permission"))
                       (eq command 'yeah-approval-ui-raise))
            (error "the bar misses the permission button: %S" cell))
          ;; the button stands first in the bar: the builder adds it
          ;; before Домой, so the keymap opens with the permission key
          (unless (eq (car (car (cdr map))) 'permission)
            (error "the permission button is not the first of the bar: %S"
                   (cdr map))))
        (cl-letf (((symbol-function 'yeah-approval-ui-count) (lambda () 2))
                  ((symbol-function 'yeah-approval-ui-raise) #'ignore)
                  ((symbol-function 'yeah-approval-ui-pick) #'ignore)
                  ((symbol-function 'yeah-touch--icon) (lambda (_name) nil)))
          (let* ((map (yeah-touch--build-tool-bar-map))
                 (cell (check-permission-toolbar--cell map))
                 (label (check-permission-toolbar--label cell)))
            (unless (equal label (yeah-tr "Permission ·%d" 2))
              (error "the label lost the count: %S" label))
            ;; more than one question opens the list the person picks
            ;; from; one question takes the view
            (unless (eq (check-permission-toolbar--command cell)
                        'yeah-approval-ui-pick)
              (error "a queue of two must open the list: %S"
                     (check-permission-toolbar--command cell)))))
        (cl-letf (((symbol-function 'yeah-approval-ui-count) (lambda () 0)))
          (let ((map (yeah-touch--build-tool-bar-map)))
            (when (check-permission-toolbar--cell map)
              (error "an empty queue carried a permission button")))))
      ;; the shipped icon resolves to a real image, and the item hands
      ;; it to the renderer -- a textual fallback is the road of a
      ;; missing icon, not of an icon that is there
      (let* ((home (file-name-as-directory
                    (make-temp-file "yeah-permission-" t)))
             (icons (expand-file-name "yeah-mobile/lib/yeah/icons/" home))
             (user-emacs-directory home))
        (make-directory icons t)
        (unless (file-exists-p
                 (expand-file-name
                  "payload/yeah-mobile/yeah/icons/yeah-permission.png"
                  default-directory))
          (error "the shipped permission icon is missing from the payload"))
        (copy-file (expand-file-name
                    "payload/yeah-mobile/yeah/icons/yeah-permission.png"
                    default-directory)
                   (expand-file-name "yeah-permission.png" icons)
                   t)
        (let ((image (yeah-touch--icon "yeah-permission")))
          (unless (imagep image)
            (error "the shipped permission icon does not resolve: %S" image))
          (cl-letf (((symbol-function 'yeah-approval-ui-count)
                     (lambda () 1))
                    ((symbol-function 'yeah-approval-ui-raise) #'ignore))
            (let* ((map (yeah-touch--build-tool-bar-map))
                   (cell (check-permission-toolbar--cell map))
                   (image-in-item (check-permission-toolbar--image cell)))
              (unless (imagep image-in-item)
                (error "the permission item lost the icon: %S" cell))))))
      ;; the journal strip names the count too: one label on every
      ;; surface that asks
      (cl-letf (((symbol-function 'yeah-approval-ui-count) (lambda () 2))
                ((symbol-function 'yeah-approval-ui-raise) #'ignore))
        (with-temp-buffer
          (setq major-mode 'yeah-journal-mode)
          (let ((strip (yeah-touch--header-strip)))
            (unless (string-match-p (yeah-tr "Permission ·%d" 2) strip)
              (error "the strip lost the count: %S" strip)))))
      ;; the answer buttons wear the touch stage the bar wears
      (yeah-touch--style-approval-buttons)
      (unless (equal (face-attribute 'yeah-approval-button :background)
                     yeah-touch--brand)
        (error "the answer buttons kept the kernel paint: %S"
               (face-attribute 'yeah-approval-button :background)))
      (unless (eq (face-attribute 'yeah-approval-button :inverse-video) nil)
        (error "the answer buttons stayed inverted"))
      ;; the default bar learns the change only when the queue crosses:
      ;; the off-on cycle is paid on the crossing, not on every beat
      (let ((toggles 0))
        (cl-letf (((symbol-function 'yeah-approval-ui-count) (lambda () 1))
                  ((symbol-function 'yeah-approval-ui-raise) #'ignore)
                  ((symbol-function 'yeah-touch--icon) (lambda (_name) nil))
                  ((symbol-function 'tool-bar-mode)
                   (lambda (_arg) (cl-incf toggles)))
                  ((symbol-function 'yeah-touch--style-tool-bar) #'ignore)
                  ((symbol-function 'redraw-frame) #'ignore)
                  ((symbol-function 'frame-live-p) #'ignore))
          (setq yeah-touch--permission-state nil)
          (setq-default tool-bar-map nil)
          (yeah-touch--sync-permission-tool-bar)
          (unless (check-permission-toolbar--cell
                   (default-value 'tool-bar-map))
            (error "the default bar missed the button after the crossing"))
          (yeah-touch--sync-permission-tool-bar)
          (when (/= toggles 2)
            (error "the unchanged queue paid the off-on cycle: %S toggles"
                   toggles))
          (cl-letf (((symbol-function 'yeah-approval-ui-count) (lambda () 0)))
            (yeah-touch--sync-permission-tool-bar)
            (when (check-permission-toolbar--cell
                   (default-value 'tool-bar-map))
              (error "the default bar kept a button with an empty queue"))))
        (message "check-permission-toolbar: the bar carries the question")))
  (error
   (message "check-permission-toolbar: FAIL %S" (error-message-string err))
   (kill-emacs 1)))
