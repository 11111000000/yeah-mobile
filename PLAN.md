# Yeah Mobile — план личной Android-сборки

Репозиторий публичный (решение владельца 2026-12-17): планы и методы
открыты; при появлении в APK кода третьих сторон (busybox, git) —
GPL-дисциплина: NOTICE и указание исходников. Метод — math-coding:
цель и claims в `spec.json`, работа записывается claim'ами; каталога
`waves/` в этом репозитории нет. Прежний текст «волны в `waves/`»
противоречил практике — противоречие зафиксировано в
`docs/update-audit.md` и закрывается этой правкой документации.

## Волны

- **i141** — спайк: toolchain (NDK/SDK через nix), стоковый Emacs APK
  собирается на сервере; busybox как libbusybox.so (мини-патч
  java/Makefile.in); приёмка на устройстве: exec busybox, M-x shell.
- **i142** — TLS: openssl кросс-сборкой, tls-program на свой s_client;
  доказательство: url-retrieve https из приложения.
- **i143** — payload: бандл yeah i139 в /assets, first-run копировщик в
  HOME, autoloads, doctor-гейт.
- **i144** — интеграция: Yeah Mobile v0.1, одна установка, пробы 1–2.
- **i145** — git кросс-сборкой (zlib+openssl+expat) + GPL-дисциплина.
- **i146** — Yeah-UI мобильный слой (transient-меню, mode-line) —
  параллельно, работает и на T1-бандле. Splash-экран (логотип,
  описание, версия) — обязательная часть каждой сборки: гейт
  `scripts/check-splash.py` в `scripts/build-yeah-mobile.sh`,
  утверждение `splash-gate-bites` в `spec.json` (math-coding,
  прогон зелёный 2026-12-18).

## Карта переиспользования

emacs-mirror/emacs (база) · fdroid/fdroiddata (recipe org.gnu.emacs) ·
NixOS/nixpkgs (androidEnv) · busybox · openssl (android-таргеты) ·
termux/termux-packages (build.sh-рецепты, не бинарники) · git/git (i145) ·
fdroid/fdroidserver (дистрибуция — только по решению владельца).

## Риски (верхний срез)

targetSdk/W^X (exec из lib-каталога — решает i141) · TLS без gnutls
(i142: openssl+tls.el) · форк java-сборки (мини-дифф на каждое обновление
Emacs) · GPL при публичной дистрибуции (приватная передача владельцу —
обязанность раскрытия не наступает) · pty для M-x term (агенту не нужен:
bash на pipe).

## Открытые несоответствия

Правило родительского репозитория: противоречие фиксируется, а не
правится молча. Состояние на 2026-12-21:

- **«волны в `waves/`» против отсутствия каталога** — закрыто правкой
  ветки `docs/decentralized-dev-links` (AGENTS.md, README.md, этот
  файл); примечание первооткрывателя — `docs/update-audit.md`.
- **mathc-блок в `AGENTS.md` говорит «1 claim(s)», `spec.json` держит
  4** — блок пишет `mathc install`, вручную его не правят;
  перегенерация — при следующем `mathc install`.
- **Станции нет:** каталог `.github/` отсутствует, workflows CI не
  настроены; единственные проверки вклада сегодня — pre-flight автора
  и чтение человеком. Это открытая работа и решение владельца; карта —
  в родительском `docs/DECENTRALIZED-DEVELOPMENT.md` (§7).
- **«приватный» против «публичный»** — смысл «личная», доступ
  публичный (решение 2026-12-17); закрыто той же правкой ветки.
