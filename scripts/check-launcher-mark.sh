#!/usr/bin/env bash
# scripts/check-launcher-mark.sh — the launcher icon carries the bare mark.
#
# The adaptive icon is the brand stage with the whole Y on it: a
# full-bleed lilac background (the upstream gradient disc and its white
# ring are gone), a white foreground mark inside the safe zone of the
# adaptive canvas (the scale keeps the horn circles out of every
# launcher mask), and the legacy png rendered from
# branding/logo-stage.svg.  The boot preloader draws the same tile: the
# bare lilac asset mark on the lilac stage was invisible.  The owner's
# request of 2026-12-29: the disc clipped the mark and read as a
# foreign logo; the mark with its horn circles is the right one.
#
# Exit codes: 0 pass, 1 fail.
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
build="$root/scripts/build-yeah-mobile.sh"
bootstrap="$root/patches/EmacsApplication-bootstrap.patch"
stage="$root/branding/logo-stage.svg"
fail=0

grep -qF 'LOGO="${YEAH_LOGO:-$HERE/branding/logo-stage.svg}"' "$build" \
  || { echo "launcher-mark: the legacy icon no longer renders the stage svg"; fail=1; }
grep -q 'cat > "$SRC/java/res/drawable/emacs_background.xml"' "$build" \
  || { echo "launcher-mark: the build does not override the adaptive background"; fail=1; }
grep -q 'fillColor="#FF3D3D6B"' "$build" \
  || { echo "launcher-mark: the adaptive background is not the full-bleed brand"; fail=1; }
grep -q 'strokeColor="#FFFFFF"' "$build" \
  || { echo "launcher-mark: the adaptive foreground is not the white mark"; fail=1; }
grep -q 'M6.4,10.5 a3.1,3.1' "$build" \
  || { echo "launcher-mark: the foreground lost its horn circles"; fail=1; }
scale=$(sed -n 's/.*android:scaleX="\([0-9.]*\)".*/\1/p' "$build" | head -1)
awk -v s="$scale" 'BEGIN { exit (s != "" && s+0 <= 0.66) ? 0 : 1 }' \
  || { echo "launcher-mark: the foreground scale '$scale' leaves the safe zone"; fail=1; }
grep -qF '<rect width="48" height="48" fill="#3D3D6B"/>' "$stage" \
  || { echo "launcher-mark: the stage svg lost its brand ground"; fail=1; }
grep -qF 'image.setImageResource (R.mipmap.emacs_icon);' "$bootstrap" \
  || { echo "launcher-mark: the preloader no longer draws the launcher tile"; fail=1; }
if grep -q 'setImageBitmap (logo);' "$bootstrap"; then
  echo "launcher-mark: the preloader paints the bare asset mark, invisible on the lilac stage"
  fail=1
fi

if [ "$fail" -ne 0 ]; then
  echo "launcher-mark: FAIL"
  exit 1
fi
echo "launcher-mark: the launcher and the preloader carry the bare mark on the brand stage"
