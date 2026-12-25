#!/usr/bin/env bash
# scripts/check-sources-clone.sh — the sources of the release are a clone.
#
# The owner asked for the full Elisp tree in the release, wired to the
# public repository, so the phone clones, pulls and edits: the build
# packs a shallow clone of the build commit with origin on the public
# repository, the bootstrap copies it into the files of the phone, and
# the init file prefers the payload of the sources when it exists.
#
# Exit codes: 0 pass, 1 fail.
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
build="$root/scripts/build-yeah-mobile.sh"
bootstrap="$root/patches/EmacsApplication-bootstrap.patch"
fail=0

grep -q 'git clone --depth 1 --quiet "file://$HERE" assets/yeah-mobile-src' \
  "$build" || { echo "sources-clone: the build does not clone the sources"; fail=1; }
grep -q 'https://github.com/11111000000/yeah-mobile.git' \
  "$build" || { echo "sources-clone: the clone carries no public origin"; fail=1; }
grep -q 'copyAssetTree (am, "yeah-mobile-src"' \
  "$bootstrap" || { echo "sources-clone: the bootstrap does not copy the sources"; fail=1; }
grep -q 'src/yeah-mobile/payload/yeah-mobile' \
  "$bootstrap" || { echo "sources-clone: the init does not prefer the payload of the sources"; fail=1; }

if [ "$fail" -ne 0 ]; then
  echo "sources-clone: FAIL"
  exit 1
fi
echo "sources-clone: the sources ride the release as a clone with origin"
