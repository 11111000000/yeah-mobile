# AGENTS.md — yeah-mobile

Yeah Mobile: a personal Android distribution of Emacs 31.1 (busybox,
TLS, the Yeah agent preinstalled) in one signed APK.  The repository
is public (the owner's decision of 2026-12-17, [PLAN.md](PLAN.md)):
plans and methods are open.  The parent project is
[11111000000/yeah](https://github.com/11111000000/yeah); the build
method is math-coding: the goal and the claims live in `spec.json`,
and the work is recorded as claims there — this repository has no
`waves/` directory, and the earlier text that named one contradicted
the method as practised (flagged in
[docs/update-audit.md](docs/update-audit.md), closed by this
documentation change).  The plan is [PLAN.md](PLAN.md).

## Where the story is written

- The contribution contours — «у себя», «в ядро», «к себе» — are
  designed in the parent repository:
  [docs/MOBILE-CONTRIBUTION-ARCHITECTURE.md](https://github.com/11111000000/yeah/blob/main/docs/MOBILE-CONTRIBUTION-ARCHITECTURE.md).
- The map of decentralized development across both repositories,
  with what is fact and what is still a target, is
  [docs/DECENTRALIZED-DEVELOPMENT.md](https://github.com/11111000000/yeah/blob/main/docs/DECENTRALIZED-DEVELOPMENT.md)
  in the parent.
- The update of the payload on the phone — the pin, the sha256
  manifest, the staging swap — is
  [docs/update-audit.md](docs/update-audit.md) here.
- The full contribution contract is `docs/CONTRIBUTING.md` of the
  parent repository; the short road for this repository is the
  pre-flight section below.

## The working tree

**The main checkout never leaves `main`.**  `/home/az/Projects/yeah-mobile`
is one working tree shared by every agent and by the owner's terminal:
a branch that moves under a running build or a running Emacs kills the
process mid-read.  Branch work happens in `git worktree add` -- for
example `git worktree add ~/.paseo/worktrees/<slug> -b fix/<name> main`
-- and never in `git checkout` or `git switch` of this checkout.
`main` merges, pushes, the releases and the installation run here,
because this checkout stays on `main` forever.

A worktree sees none of the untracked state the build needs: the
compiled tree of Emacs and the NDK dependencies live in `build/`, the
signing key in `keystore/`, the artifacts in `artifacts/`.  A worktree
that builds links them in once, as symlinks to this checkout, instead
of rebuilding Emacs from scratch:

```sh
ln -s /home/az/Projects/yeah-mobile/build build
ln -s /home/az/Projects/yeah-mobile/keystore keystore
ln -s /home/az/Projects/yeah-mobile/artifacts artifacts
```

The signing key is deliberately outside git and must never be
regenerated: builds signed with a new key cannot update over the
builds every installed phone already carries.

## The release of a build

A build goes out only as a GitHub Release.  GitHub counts downloads of
a release asset and never counts a raw file, so the site links to
`releases/download/…`, and `raw/main/artifacts/…` remains only as
history.  The APK itself never enters the repository (the rule of
2026-12-23): the artifacts directory is ignored, the local file is
the build's output, GitHub Releases is the distribution, and the
repository keeps only the sources, the claims and the checks — an
APK that accumulated in git made every method copy drag gigabytes.
Only the current release's APK stays in the local artifacts directory;
the older ones live on GitHub and are re-downloadable from there.
The procedure, one step per line:

1. Write the `vX.Y` section into `CHANGELOG.md` (see below), then
   build: `YEAH_MOBILE_VERSION=vX.Y nix develop -c ./scripts/build-yeah-mobile.sh`
   — the splash gate is the last step; a wrong splash breaks the build.
2. Commit the changelog with a `build(vX.Y): <what changed>` message
   and push `origin/main`.
3. Publish: `./scripts/publish-release.sh vX.Y`.  It refuses to run
   when the changelog commit that carries the version is not on
   `origin/main`, rides an annotated tag on that exact commit, uploads
   the APK and the `.idsig`, and writes the sha256 and the size into
   the notes.
4. Carry the release to the site: in the parent repository update
   `site/mobile/index.html` — the version in the header line, the hero
   and the button (the button points at `releases/download/vX.Y/…`,
   never `raw/`), the sha256, the size and a line in the journal of
   builds.  That change passes the usual merge gate of the parent.
5. Weekly: `./scripts/download-stats.sh` — the release download counts
   and the 14-day window of clones and views, appended to the evidence
   journal with its date and command.  A number without them is a
   memory, and the window is unforgiving: a missed week is a hole.

## The changelog

`CHANGELOG.md` is the one history of what changed for the person who
holds the phone; it changes in the build commit, not after it.  Keep a
Changelog format: a section per version, newest first, ISO dates, one
bullet per user-visible change.  The release notes and the `*mobile*`
page of the parent site quote it verbatim — a fact is said once at
the source and copied elsewhere.

## The version

`YEAH_MOBILE_VERSION` is the one source of the version at build time;
the filename, the splash and the release tag carry the same value, and
a version moves only forward.

<!-- math-coding:begin -->
## math-coding in this project

Yeah Mobile: a private Android distribution of Emacs with bundled POSIX tools, TLS and the Yeah agent preinstalled

23 claim(s).

```sh
mathc run --changed # daily
mathc run # full gate
```

Verbs: mathc help mathc init mathc goal mathc environment mathc copy-excludes mathc add mathc run mathc map mathc next mathc context mathc waive mathc record mathc install mathc doctor mathc compact mathc adopt mathc import-adr mathc import-junit mathc authorize mathc approve mathc re-evaluate mathc review-source mathc review-decision mathc migrate mathc mcp mathc archive mathc bundle mathc amend mathc dormant mathc activate
<!-- math-coding:end -->

## Проверка перед PR — для человека и любого агента

Дорога одна, из какого бы агента вы ни пришли (Yeah, Codex, Claude
или другой): claim в `spec.json` через `mathc add` с верификатором и
контролем, который меняет предмет; затем pre-flight на своём железе:

```sh
./scripts/check-update.sh   # манифест payload + компаратор обновления
./scripts/sync-kernel.sh --check  # проекция ядра: payload == lib/ yeah на KERNEL.sha
mathc --root . run          # метод: зелёный, оба негативных контроля доказаны
```

Изменённый Elisp байт-компилируется без новых предупреждений
(`emacs -Q --batch --eval '(byte-compile-file "...")'`). Правила те же,
что в ядре: pre-flight — экономия, станция перепроверяет; человек
подписывает; unknown — не pass. Полный контракт: `docs/CONTRIBUTING.md`
родительского репозитория.

## Проекция ядра

Elisp-ядро агента живёт в `lib/` родительского репозитория `yeah`.
В payload этого репозитория оно приезжает только через
`./scripts/sync-kernel.sh`: скрипт копирует `lib/` (кроме
именованных мобильных форков), перегенерирует `MANIFEST.sha256` и
записывает SHA родителя в `KERNEL.sha`. Правка ядра вручную в
payload — мимо синка — запрещена: claim
`the-payload-kernel-is-a-projection` ловит её на `--check`.
Параллельный маршрут — волна в `yeah` (routing:
`docs/DECENTRALIZED-DEVELOPMENT.md` §2 родителя) и затем один
запуск синка здесь.
