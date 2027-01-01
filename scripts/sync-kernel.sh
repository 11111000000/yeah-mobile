#!/usr/bin/env bash
# scripts/sync-kernel.sh — the kernel payload is a projection of yeah.
#
# The payload of yeah-mobile carries the kernel of the parent
# repository (11111000000/yeah).  The named files below are mobile
# forks that own their Android adaptations or mobile-only modules.
# Every other kernel file of the payload must be a byte-identical
# copy of lib/ of the parent at the SHA this script records in
# KERNEL.sha: the fork owns its drift, the projection owns none.
#
# Modes:
#   (default)  apply: copy the projection from the parent's lib/,
#              re-record every fork's drift as its patch under
#              forks/, regenerate MANIFEST.sha256, write KERNEL.sha,
#              and report the drift of every fork
#   --check    verify: the projection is byte-identical at the
#              recorded SHA, the exception lists are consistent,
#              no unexpected kernel file rides in the payload, and
#              every fork's drift is exactly its recorded patch --
#              a fork whose patch no longer matches makes the check
#              red until the carry is re-recorded on purpose
#
# The parent repository: YEAH_REPO (default $HOME/Projects/yeah).
# Exit codes: 0 pass, 1 fail, 2 blocked/input error.
set -u

tmpdir="$(mktemp -d "${TMPDIR:-/tmp}/sync-kernel.XXXXXX")"
trap 'rm -rf "$tmpdir"' EXIT

root="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
parent="${YEAH_REPO:-$HOME/Projects/yeah}"
payload="$root/payload/yeah-mobile/yeah"
payload_root="$root/payload/yeah-mobile"
kernel_sha_file="$root/KERNEL.sha"

# The one list of the projection's exceptions; apply and check read
# the same list, so there is one behavior of the projection.
forks='yeah-acp.el
yeah-compose.el
yeah-doctor-ui.el
yeah-journal.el
yeah-product.el
yeah-service-ui.el
yeah-session-list.el
yeah-sidebar.el
yeah-ui.el'
mobile_only='yeah-logs.el
yeah-look.el
yeah-actions.el
yeah-secrets.el
yeah-selftest.el
yeah-journal-details.el
yeah-settings.el
yeah-scroll.el
yeah-scrollbar.el
yeah-splash.el
yeah-touch.el
yeah-update.el
yeah-i18n-ru-mobile.el'

list_has() {
  printf '%s\n' "$1" | grep -Fxq -- "$2"
}

parent_kernel_files() {
  git -C "$parent" ls-tree --name-only -r "$1" lib/ \
    | while IFS= read -r path; do basename "$path"; done
}

require_parent() {
  if [ ! -d "$parent/.git" ] && ! git -C "$parent" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "kernel: the parent repository was not found at $parent" >&2
    echo "kernel: point YEAH_REPO at a checkout of 11111000000/yeah" >&2
    exit 2
  fi
}

fork_drift() {
  local changed=0
  printf '%s\n' "$forks" | while IFS= read -r fork; do
    local p="$parent/lib/$fork" q="$payload/$fork"
    if [ -f "$p" ] && [ -f "$q" ]; then
      local lines
      lines=$(diff "$p" "$q" | grep -c '^[<>]') || lines=0
      printf 'fork %-24s drift: %s changed lines\n' "$fork" "$lines"
    else
      printf 'fork %-24s MISSING on one side\n' "$fork"
    fi
  done
}

apply_sync() {
  require_parent
  local sha dirty
  sha=$(git -C "$parent" rev-parse HEAD) || exit 2
  if ! git -C "$parent" diff --quiet -- lib/ \
     || ! git -C "$parent" diff --cached --quiet -- lib/ \
     || [ -n "$(git -C "$parent" ls-files --others --exclude-standard -- lib/)" ]; then
    echo "kernel: lib/ of the parent is dirty — the SHA would not name the copied bytes" >&2
    exit 2
  fi
  local copied=0 removed=0
  parent_kernel_files HEAD | while IFS= read -r name; do
    if list_has "$forks" "$name"; then continue; fi
    cp "$parent/lib/$name" "$payload/$name"
  done
  for q in "$payload"/*.el; do
    [ -e "$q" ] || continue
    local name
    name=$(basename "$q")
    if [ ! -f "$parent/lib/$name" ] \
       && ! list_has "$forks" "$name" \
       && ! list_has "$mobile_only" "$name"; then
      rm "$q"
      printf 'kernel: removed %s (gone from the parent)\n' "$name"
    fi
  done
  record_patches "$sha"
  (cd "$payload_root" && find . -type f ! -name MANIFEST.sha256 -print0 \
     | sort -z | xargs -0 sha256sum) > "$payload_root/MANIFEST.sha256"
  printf '%s\n' "$sha" > "$kernel_sha_file"
  echo "kernel: projection applied at parent $sha"
  fork_drift
  echo "kernel: the drift of every fork is recorded under forks/; review it before you commit"
}

# fork_patch REPO SHA FORK -- the recorded shape of a fork's drift:
# one unified diff, fixed labels, no timestamps.  The same function
# answers apply and check, so there is one behavior of the drift.
fork_patch() {
  local repo="$1" sha="$2" fork="$3"
  git -C "$repo" show "$sha:lib/$fork" > "$tmpdir/parent-$fork" 2>/dev/null || return 2
  diff -u --label "lib/$fork" --label "payload/yeah-mobile/yeah/$fork" \
       "$tmpdir/parent-$fork" "$payload/$fork" || true
}

record_patches() {
  local sha="$1" fork
  mkdir -p "$root/forks"
  for fork in $forks; do
    fork_patch "$parent" "$sha" "$fork" > "$root/forks/$fork.patch"
    printf 'kernel: recorded forks/%s.patch (%s changed lines)\n' \
           "$fork" "$(grep -c '^[+-]' "$root/forks/$fork.patch")"
  done
}

check_sync() {
  require_parent
  if [ ! -f "$kernel_sha_file" ]; then
    echo "kernel: KERNEL.sha is absent — the projection was never applied" >&2
    exit 2
  fi
  local sha failed=0 checked=0
  sha=$(tr -d '[:space:]' < "$kernel_sha_file")
  if ! git -C "$parent" rev-parse --verify --quiet "${sha}^{commit}" >/dev/null; then
    echo "kernel: the parent does not carry commit $sha" >&2
    exit 2
  fi
  # the projection: every parent kernel file that is not a fork must
  # be present and byte-identical at the recorded SHA
  local name expected actual
  while IFS= read -r name; do
    [ -n "$name" ] || continue
    if list_has "$forks" "$name"; then continue; fi
    checked=$((checked + 1))
    if ! expected=$(git -C "$parent" rev-parse "$sha:lib/$name"); then
      echo "kernel: $name is not in lib/ of the parent at $sha" >&2
      failed=1
      continue
    fi
    if [ ! -f "$payload/$name" ]; then
      echo "kernel: $name is in the parent but missing from the payload" >&2
      failed=1
      continue
    fi
    actual=$(git -C "$root" hash-object "$payload/$name")
    if [ "$expected" != "$actual" ]; then
      echo "kernel: $name differs from lib/ of the parent at $sha" >&2
      failed=1
    fi
  done < <(parent_kernel_files "$sha")
  # the exceptions: no unexpected kernel file, every named file exists
  for q in "$payload"/*.el; do
    [ -e "$q" ] || continue
    name=$(basename "$q")
    if ! list_has "$forks" "$name" && ! list_has "$mobile_only" "$name" \
       && ! git -C "$parent" cat-file -e "$sha:lib/$name" 2>/dev/null; then
      echo "kernel: unexpected payload kernel file: $name" >&2
      failed=1
    fi
  done
  for fork in $forks; do
    if [ ! -f "$payload/$fork" ]; then
      echo "kernel: the fork list names $fork, but the payload lacks it" >&2
      failed=1
      continue
    fi
    fork_patch "$parent" "$sha" "$fork" > "$tmpdir/live-$fork.patch"
    if [ ! -f "$root/forks/$fork.patch" ]; then
      echo "kernel: $fork carries drift with no recorded patch (forks/$fork.patch is missing); run sync-kernel.sh to record the carry" >&2
      failed=1
    elif ! cmp -s "$tmpdir/live-$fork.patch" "$root/forks/$fork.patch"; then
      echo "kernel: $fork's drift no longer matches forks/$fork.patch -- the carry must be re-recorded on purpose" >&2
      failed=1
    fi
  done
  for f in $mobile_only; do
    if [ ! -f "$payload/$f" ]; then
      echo "kernel: the mobile-only list names $f, but the payload lacks it" >&2
      failed=1
    fi
  done
  if [ "$failed" -ne 0 ]; then
    exit 1
  fi
  echo "kernel: the projection answers KERNEL.sha at $sha ($checked files)"
  fork_drift
}

case "${1:-}" in
  "") apply_sync ;;
  --check) check_sync ;;
  --help|-h)
    sed -n '2,17p' "$0"
    exit 0 ;;
  *)
    echo "usage: $0 [--check]" >&2
    exit 2 ;;
esac
