;;; settings.el --- Yeah Mobile settings -*- lexical-binding: t; -*-
;; Model settings (paste the key and save: C-x C-s).
;; An empty key means "not configured": the first-run screen asks for it.
(setq gptel-api-key "")
(setq gptel-backend
      (gptel-make-openai "GLM" :key gptel-api-key :host "api.z.ai"
        :endpoint "/api/paas/v4/chat/completions"
        :models '(glm-5.3-flash glm-4.6)))
(setq gptel-model 'glm-5.3-flash)

;; --- Keys (2026-12-27) ------------------------------------------------
;; C-SPC belongs to the system: the keyboard layout switch (Samsung).
;; Selection: C-; or Shift.  To give set-mark back to C-SPC:
;; (setq android-intercept-control-space t)
(setq android-intercept-control-space nil)

;; --- Touch (i146) -----------------------------------------------------
;; The long-press threshold for selection, seconds (yeah-touch sets 0.5):
;; (setq touch-screen-delay 0.4)

;; --- Language ---------------------------------------------------------
;; The interface and the agent answer in English by default; Russian:
;; (setq yeah-language 'ru)
