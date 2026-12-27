;;; settings.el --- Yeah Mobile settings -*- lexical-binding: t; -*-
;; Настройки нейросети (впишите ключ и сохраните: C-x C-s).
(setq gptel-api-key "ВСТАВЬТЕ-КЛЮЧ-GLM")
(setq gptel-backend
      (gptel-make-openai "GLM" :key gptel-api-key :host "api.z.ai"
        :endpoint "/api/paas/v4/chat/completions"
        :models '(glm-5.3-flash glm-4.6)))
(setq gptel-model 'glm-5.3-flash)

;; --- Клавиши (2026-12-27) --------------------------------------------
;; C-SPC отдан системе: переключение раскладки клавиатуры (Samsung).
;; Выделение: C-; или Shift.  Вернуть set-mark на C-SPC:
;; (setq android-intercept-control-space t)
(setq android-intercept-control-space nil)

;; --- Touch (i146) -----------------------------------------------------
;; Порог long-press для выделения, секунд (yeah-touch ставит 0.5):
;; (setq touch-screen-delay 0.4)
