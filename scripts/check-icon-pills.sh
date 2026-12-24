#!/usr/bin/env bash
# scripts/check-icon-pills.sh — the buttons of the bar are pills.
#
# The walk of 2026-12-24 read the tool bar as buttons glued to each
# other on both axes: full-bleed icon stages touch their neighbours,
# and one dark strip is not a row of buttons.  Every icon of the
# payload draws a rounded stage with transparent margins on both
# axes (the mean alpha sits below one -- the margins are real), the
# stage is the brand, and the bar itself wears a darker stage so the
# margins show the gap.
#
# Exit codes: 0 pass, 1 fail.
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
icons="$root/payload/yeah-mobile/yeah/icons"
brand="61,61,107"
bar="#26264B"
fail=0

count=$(ls "$icons"/yeah-*.png 2>/dev/null | wc -l)
if [ "$count" -lt 14 ]; then
  echo "icon-pills: the set is incomplete ($count icons, want >= 14)"
  exit 1
fi

for png in "$icons"/yeah-*.png; do
  name=$(basename "$png")
  mean=$(magick "$png" -format "%[fx:mean.a]" info:)
  # the margins are the gaps between the buttons: a full-bleed stage
  # has mean alpha of one, and a pill with margins sits below it
  ok=$(awk -v m="$mean" 'BEGIN {print (m > 0.55 && m < 0.98) ? "yes" : "no"}')
  if [ "$ok" != "yes" ]; then
    echo "icon-pills: $name mean alpha $mean -- full-bleed or empty, not a pill"
    fail=1
  fi
  if ! magick "$png" -format %c histogram:info: 2>/dev/null \
       | grep -q "srgba($brand"; then
    echo "icon-pills: $name carries no brand stage"
    fail=1
  fi
done

# the permission button is one of the pills and carries a white glyph
glyph_bbox=$(magick "$icons/yeah-permission.png" \
  -colorspace gray -threshold 50% -format "%@" info:)
if [ -z "$glyph_bbox" ]; then
  echo "icon-pills: the permission icon carries no glyph"
  fail=1
fi

# the bar wears the darker stage, so the margins show the gap
painted=$(emacs -Q --batch -L "$root/payload/yeah-mobile/yeah" \
  --eval '(progn (fset (quote redraw-frame) (lambda (_f) nil)) (require (quote yeah-touch)) (yeah-touch--style-tool-bar) (princ (face-attribute (quote tool-bar) :background)))' 2>/dev/null)
if [ "$painted" != "$bar" ]; then
  echo "icon-pills: the bar stage is not the darker pill backdrop: $painted"
  fail=1
fi

if [ "$fail" -ne 0 ]; then
  echo "icon-pills: FAIL"
  exit 1
fi
echo "icon-pills: the buttons are pills on a darker bar"
