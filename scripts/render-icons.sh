#!/usr/bin/env bash
# scripts/render-icons.sh — the PNG set of the tool bar is a projection.
#
# The tool bar is one quiet brand surface: every icon is a 48x48
# full-bleed opaque stage of the brand colour with a white glyph.  The
# SVG sources under branding/icons/ own the glyphs; the PNG set is
# never edited by hand — this script is the one road from source to
# payload, and the rendered set lands next to the sources, where the
# APK build copies it from.  PNG only (see yeah-touch--icon), depth 8.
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
magick -size 48x48 xc:"$brand" -depth 8 "$stage" || exit 1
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
        -alpha off -depth 8 -strip "$png"; then
    cp "$png" "$src/$(basename "$png")"
    printf 'icon: %s\n' "$(basename "$png")"
  else
    printf 'icon: %s FAILED\n' "$name" >&2
    fail=1
  fi
done
exit $fail
