#!/usr/bin/env bash
# scripts/check-update-manifest.sh — the manifest answers the payload.
#
# Default: regenerate the sha256 manifest of payload/yeah-mobile and
# compare it with the committed MANIFEST.sha256; a payload file that
# changed without the manifest fails.
#
# --control: copy the payload, flip one byte of a real file, and
# require the check to go red — the control that bites.
#
# Exit codes: 0 pass, 1 fail, 2 usage error.
set -u

root="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
payload="$root/payload/yeah-mobile"

gen() {
  (cd "$1" && find . -type f ! -name MANIFEST.sha256 -print0 \
     | sort -z | xargs -0 sha256sum)
}

manifest_ok() {
  local out
  out=$(gen "$1")
  printf '%s\n' "$out" | diff -u "$1/MANIFEST.sha256" - >/dev/null 2>&1
}

case "${1:-}" in
  --control)
    tmp=$(mktemp -d) || exit 1
    trap 'rm -rf "$tmp"' EXIT
    cp -R "$payload" "$tmp/payload"
    printf '\n;; tampered by the control\n' >> "$tmp/payload/yeah/yeah.el"
    if manifest_ok "$tmp/payload"; then
      echo "control: the tampered payload passed the manifest check" >&2
      exit 1
    fi
    echo "control: one flipped byte turns the manifest check red"
    exit 0
    ;;
  "")
    if manifest_ok "$payload"; then
      echo "manifest: the payload answers its manifest \
($(wc -l < "$payload/MANIFEST.sha256") files)"
      exit 0
    fi
    echo "manifest: payload and MANIFEST.sha256 differ — regenerate with:" >&2
    echo "  (cd payload/yeah-mobile && find . -type f ! -name MANIFEST.sha256 -print0 | sort -z | xargs -0 sha256sum > MANIFEST.sha256)" >&2
    exit 1
    ;;
  *)
    echo "usage: $0 [--control]" >&2
    exit 2
    ;;
esac
