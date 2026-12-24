#!/usr/bin/env bash
# scripts/render-icons.sh — the PNG set of the tool bar is a projection.
#
# The tool bar buttons must read as buttons, not as one glued strip:
# every icon draws a rounded stage of the brand colour with transparent
# margins on both axes, so the darker bar stage shows between the
# buttons and the finger lands on one pill, not on the row.  The SVG
# sources under branding/icons/ own the glyphs; the PNG set is never
# edited by hand — this script is the one road from source to payload,
# and the rendered set lands next to the sources, where the APK build
# copies it from.
#
# The stage: 48x48 transparent, a rounded rectangle 40x40 at (4,4),
# radius 10; the glyph renders at 48x48 and shrinks to the stage —
# the margins are the gaps between the buttons.  PNG only (see
# yeah-touch--icon), depth 8.
#
# Exit codes: 0 pass, 1 fail.
set -u
root="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
src="$root/branding/icons"
out="$root/payload/yeah-mobile/yeah/icons"
brand="#3D3D6B"
stage="$(mktemp --suffix=.png)"
glyph="$(mktemp --suffix=.png)"
trap 'rm -f "$stage" "$glyph"' EXIT
magick -size 48x48 xc:none -draw "fill $brand roundrectangle 4,4 43,43 10,10" \
  -depth 8 "$stage" || exit 1
fail=0
for svg in "$src"/*.svg; do
  name=$(basename "$svg" .svg)
  # the house prefix rides on every PNG; a source that already wears
  # it (yeah-splash.svg) keeps its name as it is
  case "$name" in
    yeah-*) png="$out/$name.png" ;;
    *) png="$out/yeah-$name.png" ;;
  esac
  if magick -background none "$svg" -depth 8 "$glyph" \
     && magick "$glyph" -resize 40x40 "$glyph" \
     && magick "$stage" "$glyph" -geometry +4+4 -composite \
        -depth 8 -strip "$png"; then
    cp "$png" "$src/$(basename "$png")"
    printf 'icon: %s\n' "$(basename "$png")"
  else
    printf 'icon: %s FAILED\n' "$name" >&2
    fail=1
  fi
done
exit $fail
