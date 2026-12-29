;;; check-input-toggle-quiet.el --- C-\ flips the layout without a prompt -*- lexical-binding: t; no-byte-compile: t -*-
;;
;; Copyright (C) 2026  Petr Kosov
;;
;; This file is part of Yeah.

;;; Commentary:

;; The journal of v0.69 (lines 17-18): «toggle-input-method:
;; Recursive use of `toggle-input-method'» one line before «Loading
;; quail/cyrillic...done», and the Russian keys around it answered
;; «undefined».  The cold road of the toggle is the defect: with no
;; default and no history it opens `read-input-method-name' -- a
;; recursive minibuffer read inside its own reentrancy guard
;; (lisp/international/mule-cmds.el:1569-1586 of the port) -- and the
;; phone's second press re-enters through the global "\C-\\"
;; (mule-cmds.el:164).  `yeah-settings' preloads quail with the
;; Cyrillic pack and names the default, so the flip never reads a
;; name.  This check holds the warm road and bites on the cold one:
;; the cold toggle must still be the road that reads -- a check that
;; cannot fail is a comment.
;;
;; `default-input-method' is a string or a symbol depending on how it
;; was set (the language environment sets a string, the module a
;; symbol), so every comparison here runs through a string.
;;
;;   emacs -Q --batch -L payload/yeah-mobile/yeah \
;;     -l tests/check-input-toggle-quiet.el
;;
;; Exit 0 -- the warm flip is silent and the cold road bites; 1 -- a
;; FAIL names what broke.

;;; Code:

(require 'cl-lib)
(require 'yeah-settings)

(defvar yeah-check-input--failures nil)

(defun yeah-check-input--fail (reason)
  (setq yeah-check-input--failures
        (cons reason yeah-check-input--failures))
  (message "FAIL %s" reason))

(defun yeah-check-input--name (method)
  "Return METHOD as the string `toggle-input-method' compares with."
  (and method (format "%s" method)))

;; 1. the preload ran with the module: the road of the first press
;; rides loaded, and the named method is registered.
(unless (featurep 'quail)
  (yeah-check-input--fail "quail did not ride the load of yeah-settings"))
(when (and yeah-settings-layout-method
           (null (assoc (yeah-check-input--name yeah-settings-layout-method)
                        input-method-alist)))
  (yeah-check-input--fail
   (format "%s is not in input-method-alist after the preload"
           (yeah-check-input--name yeah-settings-layout-method))))

;; 2. the module names the default where the phone had none: from a
;; cold variable, `yeah-settings-prepare-layout' sets the flip's
;; target; a default the person chose wins and stays.
(when yeah-settings-layout-method
  (let ((default-input-method nil))
    (yeah-settings-prepare-layout)
    (unless (equal (yeah-check-input--name default-input-method)
                   (yeah-check-input--name yeah-settings-layout-method))
      (yeah-check-input--fail
       (format "from a cold start the module left default-input-method %S"
               default-input-method))))
  (let ((default-input-method 'rfc1345))
    (yeah-settings-prepare-layout)
    (unless (eq default-input-method 'rfc1345)
      (yeah-check-input--fail
       "the module overwrote a default the person chose")))

  ;; 3. the warm flip: two presses, no name read, no error, on and
  ;; off -- the road of the phone after the preload.
  (with-temp-buffer
    (let ((read-a-name nil)
          (problem nil))
      (cl-letf (((symbol-function 'read-input-method-name)
                 (lambda (&rest _)
                   (setq read-a-name t)
                   "")))
        (let ((default-input-method yeah-settings-layout-method)
              (input-method-history nil)
              (current-input-method nil))
          (condition-case e
              (progn
                (toggle-input-method)
                (unless (equal current-input-method
                               (yeah-check-input--name
                                yeah-settings-layout-method))
                  (setq problem
                        (format "press one activated %S" current-input-method)))
                (when (and (null problem) current-input-method
                           (not (eq input-method-function
                                    #'quail-input-method)))
                  (setq problem
                        "the flip is active but no quail road answers keys"))
                (toggle-input-method)
                (when (and (null problem) current-input-method)
                  (setq problem
                        (format "press two left %S active"
                                current-input-method))))
            (error
             (setq problem (format "the warm flip signalled: %s"
                                   (error-message-string e)))))
          (when read-a-name
            (setq problem
                  (concat "the warm toggle read an input-method name; "
                          "the phone's prompt window is open again"
                          (if problem (concat " (" problem ")") ""))))
          (when problem
            (yeah-check-input--fail problem)))))))

;; 4. the cold road bites: without a default the same command opens
;; the name read -- the window the phone's second press re-entered.
;; If this section ever passes silently, Emacs changed the cold road
;; and the mechanism of the journal line needs a fresh reading.
(with-temp-buffer
  (let ((read-it nil))
    (cl-letf (((symbol-function 'read-input-method-name)
               (lambda (&rest _) (setq read-it t) nil)))
      (let ((default-input-method nil)
            (input-method-history nil)
            (current-input-method nil))
        (condition-case nil (toggle-input-method) (error nil))
        (unless read-it
          (yeah-check-input--fail
           "the cold toggle no longer reads a name: the control of
this check must bite -- re-read mule-cmds.el before you trust the
warm road"))))))

(if yeah-check-input--failures
    (progn
      (message "check-input-toggle-quiet: %d FAIL(s)"
               (length yeah-check-input--failures))
      (kill-emacs 1))
  (message "check-input-toggle-quiet: OK -- the flip is warm, the cold bite is on the record")
  (kill-emacs 0))
;;; check-input-toggle-quiet.el ends here
