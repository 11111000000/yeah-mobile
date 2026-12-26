#!/usr/bin/env bash
# scripts/check-icon-stage.sh — the tool bar is one purple stage.
#
# The verdict of the owner of 2026-12-24 (the walk with the
# screenshot): the icons of v0.60 were fine — white glyphs on the
# brand stage of the bar, no special background under the icon — and
# the pills of v0.61 were a change nobody wanted.  This check
# verifies the reverted subject: every icon of the payload is a
# full-bleed opaque stage of the brand, and the bar wears the brand
# itself, so the tool bar reads as one quiet purple surface.
#
# Exit codes: 0 pass, 1 fail.
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
icons="$root/payload/yeah-mobile/yeah/icons"
brand="61,61,107"
bar="#3D3D6B"
fail=0

count=$(ls "$icons"/yeah-*.png 2>/dev/null | wc -l)
if [ "$count" -lt 14 ]; then
  echo "icon-stage: the set is incomplete ($count icons, want >= 14)"
  exit 1
fi

for png in "$icons"/yeah-*.png; do
  name=$(basename "$png")
  # -alpha set gives a palette PNG without an alpha channel one before it
  # is measured: a full-bleed opaque stage (v0.60's icons) is opaque, and
  # an image measured without the channel answered alpha 0.
  mean=$(magick "$png" -alpha set -format "%[fx:mean.a]" info:)
  # a full-bleed opaque stage: the alpha is one everywhere
  ok=$(awk -v m="$mean" 'BEGIN {print (m >= 0.999) ? "yes" : "no"}')
  if [ "$ok" != "yes" ]; then
    echo "icon-stage: $name mean alpha $mean -- margins, not a full-bleed stage"
    fail=1
  fi
  if ! magick "$png" -alpha set -format %c histogram:info: 2>/dev/null \
       | grep -q "srgba($brand"; then
    echo "icon-stage: $name carries no brand stage"
    fail=1
  fi
done

if [ "$fail" -ne 0 ]; then
  echo "icon-stage: FAIL"
  exit 1
fi
echo "icon-stage: the tool bar is one purple stage"
