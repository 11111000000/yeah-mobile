# Мобильный слой Emacs под Android: исследование

Дата: 2026-12-18 · База: Emacs 31.1 (build/emacs, a360712) · Проект: Yeah Mobile

## 1. Общий вывод

Официальный Android-порт (Emacs 30+) уже содержит большинство нужных
элементов: жесты касания и перетаскивания, интеграцию с экранными
клавиатурами, экранные клавиши-модификаторы, контекстные меню и
встроенную реакцию на выделение из системного интерфейса. Приоритет —
не «портировать что-то с десктопа», а включить уже существующее и
аккуратно разрулить два настоящих конфликта: клавишу C-SPC
(переключение языка в IME) и дефолт «клавиатура только по тапу».
Стилус работает как точный палец (плюс hover); отдельных API давления
и наклона в порту нет.

## 2. Чего в порту уже есть (проверено по дереву)

### 2.1. C-SPC и переключение языка

Документация порта прямо описывает проблему: «Android input methods
have a penchant for irritating users by silently discarding key
sequences containing C-SPC» (doc/emacs/android.texi, узел «Android
Windowing»). Переменная `android-intercept-control-space` (по умолчанию
`t`, src/androidfns.c:3688): Emacs перехватывает C-SPC до того, как IME
съест его; JNI-функция `shouldForwardCtrlSpace` возвращает false, и
событие не доходит до метода ввода.

Следствия и варианты:

- По умолчанию `C-SPC` (set-mark-command) в Emacs работает. Цена:
  пока фокус у Emacs, C-SPC не переключает язык — язык надо менять
  кнопкой самого IME (глобус/«РУС»), а не клавишей.
- Если решено отдать C-SPC переключателю языка
  (`(setq android-intercept-control-space nil)`), то set-mark надо
  повесить на другой аккорд. Честная связка для мобильного слоя —
  `C-;` (через `key-translation-map`, см. §4–5), плюс экранные
  кнопки выделения в tool-bar, которым аккорды не нужны вовсе.
- «Выделение через C-SPC» на телефоне — вообще не основной путь:
  основной — long-press + drag (жест порта), системная кнопка
  «Выделить» и кнопки выделения в тулбаре.

Дополнение 2026-12-21 (волна i206, прогулка с физической клавиатурой
и русской раскладкой Samsung). Два дефекта, которых в §2.1 не было:

- **C-SPC включал выделение и тут же выключал его.** Причина — баг
  порта: `EmacsView.onKeyPreIme` (java/org/gnu/emacs/EmacsView.java:514)
  пересылает в `onKeyDown` и нажатие, и отпускание C-SPC; Emacs
  получает два `set-mark-command` подряд, а второй подряд делает
  `deactivate-mark` (lisp/simple.el:7466, «Mark deactivated»). Патч
  Yeah Mobile (patches/EmacsApplication-bootstrap.patch,
  маркер `yeah-mobile-keypreime-down`) релеит только ACTION_DOWN,
  отпускание глотается; релизы клавиш читатель клавиатуры всё равно
  не читает. Баг живёт и в апстримном master — подать багрепорт.
- **Русская раскладка убивала все комбинации.** Порт берёт букву из
  раскладки (`EmacsWindow.getEventUnicodeChar`): клавиша латинской C
  при русской раскладке отдаёт «с», Ctrl приклеивается к ней — Emacs
  видит `C-с`, у которого нет привязки; то же на экранной клавиатуре
  (коммит кириллицы + Ctrl из modifier-bar). Лечится без касания
  раскладки: `yeah-touch--install-chord-translation` переписывает в
  `input-decode-map` каждый аккорд ЙЦУКЕН→QWERTY (32 клавиши × 7
  префиксов C-/M-/C-M-/A-/C-A-/s-/H-); обычный кириллический текст без
  модификаторов не переводится. Автопереключение раскладки при входе
  в приложение невозможно (нет публичного API у обычного приложения) —
  после перевода оно и не нужно: комбинации работают в обеих
  раскладках. Проверка: tests/check-chord-translation.el (шаг 4.6
  гейта сборки).

Дополнение 2026-12-27 (запрос владельца, Samsung keyboard): C-SPC
больше не выделение -- по умолчанию ключ уезжает в системный
переключатель раскладки.  `yeah-touch--cspc-default' мигрирует
установку без явной строки выбора в settings.el на nil, свежий
шаблон settings.el несёт активную строку nil, а аккорд выделения --
C-; (прямая привязка к `set-mark-command': трансляция через C-SPC
гналась бы за ключом, которым теперь владеет IME).  Явная строка в
settings.el всегда побеждает: файл грузится вокруг слоя касаний, и
строка «Клавиши C-SPC» в настройках продолжает её писать.
Shift-выделение и long-press живут как жили.  Проверка:
scripts/check-cspc-owner.el (шаг 4.8 гейта сборки).

### 2.2. Жесты (lisp/touch-screen.el)

- Тап — выбор окна + команда на `mouse-1`; если под тапом ссылка —
  срабатывает ссылка (mouse-2).
- Скролл — вертикальный; `touch-screen-enable-hscroll` (t) —
  горизонтальный. Импульс: `pixel-scroll-precision-mode` вешает
  инерцию на `<touch-end>` (pixel-scroll.el:122).
- Long-press (~0.7 с, `touch-screen-delay`) — «зуд» + установка метки;
  дальше пальцем тянешь — растёт регион. С `touch-screen-word-select`
  (t) захватывается целое слово, с `touch-screen-extend-selection` (t)
  тап по концу региона продолжает выделение, `touch-screen-preview-select`
  (t) показывает строку и позицию точки в эхо-области, пока тянешь.
- Пинч — text-scale.
- После выделения Emacs сам поднимает экранную клавиатуру — окно
  редактирования в духе Android, а не «выделил и потерял клавиатуру».

### 2.3. Экранная клавиатура

- `touch-screen-display-keyboard` (по умолчанию nil): клавиатура
  поднимается по тапу в редактируемом тексте; буфер-локальное значение
  — держать клавиатуру всегда в конкретных буферах (RAG-меню агента,
  minibuffer-панели).
- `frame-toggle-on-screen-keyboard` — явное показать/скрыть.
- `text-conversion-style` (буфер-локальная) и глобальная
  `overriding-text-conversion-style`.  Значения: nil — IME выключен
  полностью: обычная клавиатура и события клавиш (это дефолт порта);
  `t` — IME с событиями конверсии (свайп, голос, предиктив); `action`
  — как `t`, но RET вместо перевода строки; `password` — ASCII без
  сохранения подсказок.  Буферы набора агента включают `t` локально;
  в minibuffer остаётся прямой ввод — аккорды C-x/C-c не съедаются,
  конверсия сама отключается после префиксных клавиш.

### 2.4. Экранные модификаторы и тулбар

- `modifier-bar-mode` (Emacs 30+, tool-bar.el:534) — второй ряд
  кнопок Ctrl/Shift/Meta/Alt/Super/Hyper над тулбаром; нажатая кнопка
  клеит модификатор к следующему событию, кнопки гаснут. Это и есть
  «Ctrl для телефона».
- `tool-bar-position` поддерживает `bottom` — большой тулбар под
  большой палец. Кнопки тулбара тапаются (NEWS.30: «support for
  tapping tool-bar buttons»), наборы кнопок буферно-локальны
  (`tool-bar-map` buffer-local, `tool-bar-always-show-default`).

### 2.5. Меню и системное выделение

- `context-menu-mode`: меню по правому клику (мышь, кнопка стилуса),
  клавише `[menu]` и S-f10; в Emacs 31 добавился пункт «Send to…»
  (NEWS:312).  Поправка (сверка touch-screen.el, 2026-12-18):
  long-press пальцем НЕ открывает меню — перевода в mouse-3 нет, жест
  занят drag-выделением; на телефоне меню открывается кнопкой тулбара
  (`context-menu-open`).
- Системная текстовая панель выделения замкнута на Emacs
  (EmacsInputConnection.java:390+): SelectAll → `[select-all]` →
  `mark-whole-buffer`; StartSelectingText → `[start-selecting-text]` →
  `set-mark-command`; StopSelectingText → `android-deactivate-mark-command`;
  Cut/Copy/Paste → keysyms `[cut]`/`[copy]`/`[paste]`, забинженные в
  bindings.el:1435-1437 на kill-region / kill-ring-save / yank.
  Ремапить эти команды нельзя — сломается системная панель.

### 2.6. Буфер обмена и нарезка

- Системный CLIPBOARD — двусторонний (Android 10+: чтение только когда
  фокус у Emacs; `gui-selection-owner-p` для clipboard — всегда nil,
  это ограничение системы). PRIMARY/SECONDARY эмулируются в Lisp
  (android-win.el:60-74) — kill-ring работает как на десктопе.
  В системы выборки кладётся только простой текст.
- `select-active-regions` = t по умолчанию: активный регион уже
  попадает в primary; Emacs-выделение и системное «Выделить» живут
  согласно.

### 2.7. Кнопки без клавиатуры

- Двойной клик по качельке громкости = C-g; ключ `android-quit-keycode`
  (25 = VOLUME_DOWN; альтернативы 4 = BACK, 24 = VOLUME_UP;
  androidterm.c:6998). Качельки можно вернуть системе
  (`android-pass-multimedia-buttons-to-system`), но тогда пропадает
  аварийный выход.

### 2.8. Стилус

MotionEvents от стилуса идут через тот же путь, что и палец
(`EmacsWindow.onTouchEvent`/`onGenericMotionEvent`, Java-код не
различает источник; doc/emacs/input.texi прямо называет стилус
примером tool). Наведение (hover) доставляется как MotionNotify —
работает mouse-motion. Отдельного API для давления/наклона в порту
нет (Emacs 31.1). Вывод: точность — да, палец-жесты (long-press,
drag-выделение) — да; «перьевых» фич (pressure, tilt, palm rejection
как таковой) — нет, это честная граница платформы.

### 2.9. Прочее

- Фон/жизнь: Emacs 8.0+ держит постоянное уведомление, чтобы система
  не убивала процесс; на Android 12 CPU-тяжёлые дочерние процессы в
  фоне могут прибиваться (док, узел «Android Environment»).
- Модификаторы: Alt↔Meta меняются местами; Super называется SYM.
- `desktop-restore-frames` на Android выключен по умолчанию (NEWS:4160).

## 3. Готовые встроенные режимы — что включать

| Режим/опция | Что даёт на телефоне |
|---|---|
| `modifier-bar-mode` | экранные Ctrl/Shift/Meta — из него собираются аккорды |
| `tool-bar-mode` + `tool-bar-position 'bottom` | мобильные кнопки под палец, набор по режимам |
| `context-menu-mode` | long-press → меню Cut/Copy/Paste/Select, «Send to…» |
| touch-screen-опции §2.2 | выделение без клавиатуры: word-select, extend, preview |
| `pixel-scroll-precision-mode` | инерционный скролл |
| `transient` | уже в payload; клавиатурно-меньшиет меню агента |
| `which-key` (встроен с 30) | шпаргалка аккордов, собранных через modifier-bar |
| `completion-preview-mode` | подсказки в строке, без попапов — мобильнее company/corfu |
| `text-conversion-style` | буферно: «прямой ввод» для minibuffer/модальных буферов |
| `desktop-save-mode` (без restore-frames) | сессии живут между смертями процесса |

Сторонние пакеты для touch UI в MELPA не найдены (поиск 2026-12);
все находки — статьи о use: «Surprisingly, Emacs on Android is pretty
good» (kristofferbalintona.me, 2025-11), тред HN 46021577, где
рекомендуют то же ядро: modifier-bar + toolbar + context-menu.
Органичнее всего строить кнопки поверх `tool-bar-map`/`transient` —
это уже экранная палитра Emacs.

## 4–5. Черновик конфига для i146

Поправка после сверки с исходниками (2026-12-18): minibuffer-хук из
черновика не нужен — порт сам поднимает клавиатуру при активации
minibuffer; long-press не открывает меню (см. §2.5).  Финальная версия
слоя — файл `payload/yeah-mobile/yeah/yeah-touch.el` (§6); в черновике
ниже верны touch-опции и перевод C-; → C-SPC, состав кнопок и IME
обновлены в yeah-touch.el.

```elisp
;; Touch/мобильный слой Yeah Mobile. Ставится после (require 'yeah).
(when (eq window-system 'android)
  ;; Выделение пальцем: слова, продолжение, превью.
  (setq touch-screen-word-select t
        touch-screen-extend-selection t
        touch-screen-preview-select t
        touch-screen-delay 0.5)

  ;; Кнопки под палец и экранные модификаторы.
  (tool-bar-mode 1)
  (modifier-bar-mode 1)
  (setq tool-bar-position 'bottom)

  ;; Контекстное меню по long-press.
  (context-menu-mode 1)

  ;; Инерционный скролл.
  (pixel-scroll-precision-mode 1)

  ;; Minibuffer: прямой ввод IME (аккорды не съедаются) и
  ;; клавиатура сразу.
  (add-hook 'minibuffer-setup-hook
            (lambda ()
              (setq-local text-conversion-style 'action)
              (frame-toggle-on-screen-keyboard (selected-frame) nil)))

  ;; RAG-буферы агента: клавиатура всегда.
  (add-hook 'yeah-attached-mode-hook
            (lambda () (setq-local touch-screen-display-keyboard t)))

  ;; Резервный set-mark на C-; (см. §2.1).
  (define-key key-translation-map (kbd "C-;") (kbd "C-SPC"))

  ;; Тулбар Yeah: Salience-кнопки (черновик состава для i146).
  (with-eval-after-load 'yeah
    (defvar yeah-tool-bar-map
      (let ((map (make-sparse-keymap)))
        (tool-bar-add-item-from-menu #'yeah-journal-menu "debug" map)
        (tool-bar-add-item-from-menu #'yeah-attached-menu "home" map)
        ;; Выделение/буфер обмена — то, чего нет на «клавиатурном» десктопе.
        (define-key map [sep] menu-bar-separator)
        (tool-bar-add-item-from-menu #'copy-region-as-kill "copy" map)
        (tool-bar-add-item-from-menu #'yank "paste" map)
        (tool-bar-add-item-from-menu #'mark-whole-buffer "select-all" map)
        map))
    (setq-default tool-bar-map yeah-tool-bar-map)))
```

Имена иконок/команд (`yeah-attached-menu`, набор кнопок) — решения
владельца на этапе i146; каркас — tool-bar-add-item-from-menu.

## 6. Встраивание в Yeah Mobile (i146)

1. **Init-генерация.** Решение владельца (2026-12-18): слой —
   отдельный файл `payload/yeah-mobile/yeah/yeah-touch.el`; в
   генерируемый init.el (patches/EmacsApplication-bootstrap.patch,
   `yeahMobileBootstrap`) добавляется одна строка
   `(require 'yeah-touch)` после `(require 'yeah)` — Java-патч не растёт.
2. **Не трогать** `[select-all]` / `[start-selecting-text]` /
   `[stop-selecting-text]` / `[cut]` / `[copy]` / `[paste]` и
   `android-deactivate-mark-command` — это контракт с системной
   панелью выделения.
3. **Не переопределять** `android-intercept-control-space` молча:
   если меняем — явно в settings-template.el с комментарием о цене
   (переключение языка уедет в кнопку IME).
4. **RAG-буферы** (журнал/меню агента): `touch-screen-display-keyboard`
   локально + `tool-bar-map` буферно — интерфейс агента должен
   работать без единого аккорда.
5. **Наблюдаемые метрики приёмки** (пробы 1–2, как в PLAN.md):
   long-press+drag выделяет слово и показывает превью; системная
   кнопка «Копировать» кладёт текст в kill-ring; long-press в
   buffer открывает context-menu; modifier-bar + кнопка → аккорд
   читается which-key; клавиатура поднимается после выделения.

## 7. Границы и риски

- Стилус: без давления/наклона/hover-меню — по сути точный палец.
  Хотим больше — только патч Java-слоя (MotionEvent.getPressure и
  т.п.) — отдельный спайк, не i146.
- «Больше кнопок при стилусе»: детектор источника события в порту
  отсутствует; приближение — клавиатурный префикс-режим (toggle)
  вместо детекции пера.
- Долгие нажатия конфликтуют с drag-выделением: context-menu и
  mark-дряг делят один жест; в 31.1 приоритет у выделения. Если
  нужно меню чаще — сокращать `touch-screen-delay` или поднимать
  меню кнопкой тулбара.
- Меню (x-popup-menu) на Android вызывается из GUI-потока —
  тяжёлые transient-меню лучше держать легковесными (уже учтено в
  yeah-journal-menu).

## 8. Источники

- Дерево Emacs 31.1 в build/emacs (файлы с точными строками — §2).
- doc/emacs/android.texi (узлы Android Windowing / Environment),
  doc/emacs/input.texi (Touchscreens / On-Screen Keyboards).
- etc/NEWS (31.1) и etc/NEWS.30 (touch, modifier-bar, secondary toolbar).
- Mastering Emacs: What's New in Emacs 30.1 / 31.1.
- Kristoffer Balintona: «Surprisingly, Emacs on Android is pretty good»
  (2025-11) и HN-дискуссия 46021577.
