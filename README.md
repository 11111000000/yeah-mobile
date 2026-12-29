# yeah-mobile

Личная Android-дистрибуция **Yeah Mobile**: Emacs + busybox + TLS +
агент Yeah предустановлены в один APK. Репозиторий публичный —
решение владельца от 2026-12-17 (см. [PLAN.md](PLAN.md)): планы и
методы открыты. Управляется методом math-coding (schema 7): цель и
реестр утверждений — `spec.json`, работа записывается claim'ами;
каталога `waves/` здесь нет (примечание —
[docs/update-audit.md](docs/update-audit.md)). План —
[PLAN.md](PLAN.md), история пользовательских изменений —
[CHANGELOG.md](CHANGELOG.md) (текущая версия: v0.44, 2026-12-21).

- **Сборка:** `nix develop -c ./scripts/build-yeah-mobile.sh` — последним
  шагом идёт splash-гейт `scripts/check-splash.py`: логотип, описание и
  версия обязаны быть в APK, иначе сборка падает. Требование зафиксировано
  утверждением `splash-gate-bites` в `spec.json` (math-coding, `mathc run`).
- **Мастер методов:** телефон читает сгенерированный снимок
  `payload/yeah-mobile/yeah/free-ai-methods.json`: бесплатные, пробные и
  локальные методы идут первыми, статические платные пресеты — после
  них.  Ключ остаётся в `settings.el`, а чистый сервисный Emacs получает
  его односторонним преобразованием в `YEAH_ACP_ACCOUNT_<ID>_KEY`.
  Снимок сверяется с `yeah-free-ai` командой
  `YEAH_FREE_AI_ROOT=../yeah-free-ai ./scripts/sync-free-ai-methods.sh --check`.
- **Релизы:** каждый билд выходит как GitHub Release — сырые ссылки
  `raw/main/artifacts` GitHub не считает, а у релизного ассета живёт
  `download_count`. Поток: собрать → закоммитить артефакт и запушить →
  `./scripts/publish-release.sh vX` (тег встанет на коммит артефакта,
  APK и `.idsig` лягут ассетами). Статистика: `./scripts/download-stats.sh`
  — раз в неделю, числа с датой и командой; окно traffic API — 14 дней.
- **Обновление на телефоне:** контур «к себе» — свежая вершина `main`
  (SHA пиннится на прогон по публичной ленте коммитов, без
  api.github.com), `MANIFEST.sha256`, внешний хэшер, staging и
  `lib.bak` как ручной откат. Дизайн и честная граница —
  [docs/update-audit.md](docs/update-audit.md).
- **Децентрализованная разработка:** вклад рождается где угодно — с
  телефона, с чужого ноутбука, из агента — и сходится к станции
  родительского репозитория и подписи человека. Три контура («у
  себя», «в ядро», «к себе») описаны в
  [docs/MOBILE-CONTRIBUTION-ARCHITECTURE.md](https://github.com/11111000000/yeah/blob/main/docs/MOBILE-CONTRIBUTION-ARCHITECTURE.md)
  родителя, карта по обоим репозиториям — в
  [docs/DECENTRALIZED-DEVELOPMENT.md](https://github.com/11111000000/yeah/blob/main/docs/DECENTRALIZED-DEVELOPMENT.md).
  Дорога вклада в этот репозиторий — раздел «Проверка перед PR» в
  [AGENTS.md](AGENTS.md).
- **Родительский проект:** [11111000000/yeah](https://github.com/11111000000/yeah)
- **Дисциплина:** при появлении в APK кода третьих сторон (busybox, git) —
  GPL-дисциплина (NOTICE, исходники).
