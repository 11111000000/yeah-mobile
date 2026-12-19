# yeah-mobile

Приватная Android-дистрибуция **Yeah Mobile**: Emacs + busybox + TLS +
агент Yeah предустановлены в один APK. Управляется методом math-coding
(schema 7): цель и реестр утверждений — `spec.json`, волны — `waves/`,
план — [PLAN.md](PLAN.md).

- **Волны:** i141 скелет APK+busybox → i142 TLS (openssl) → i143 payload
  → i144 Yeah Mobile v0.1 → i145 git → i146 мобильный UI-слой.
- **Сборка:** `nix develop -c ./scripts/build-yeah-mobile.sh` — последним
  шагом идёт splash-гейт `scripts/check-splash.py`: логотип, описание и
  версия обязаны быть в APK, иначе сборка падает. Требование зафиксировано
  утверждением `splash-gate-bites` в `spec.json` (math-coding, `mathc run`).
- **Релизы:** каждый билд выходит как GitHub Release — сырые ссылки
  `raw/main/artifacts` GitHub не считает, а у релизного ассета живёт
  `download_count`. Поток: собрать → закоммитить артефакт и запушить →
  `./scripts/publish-release.sh vX` (тег встанет на коммит артефакта,
  APK и `.idsig` лягут ассетами). Статистика: `./scripts/download-stats.sh`
  — раз в неделю, числа с датой и командой; окно traffic API — 14 дней.
- **Родительский проект:** [11111000000/yeah](https://github.com/11111000000/yeah)
- **Дисциплина:** при появлении в APK кода третьих сторон (busybox, git) —
  GPL-дисциплина (NOTICE, исходники).
