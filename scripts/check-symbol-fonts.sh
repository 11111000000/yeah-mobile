#!/usr/bin/env bash
# scripts/check-symbol-fonts.sh — the symbols the journals carry ship in the APK.
#
# The walk of 2026-12-24 measured what the journals of the owner actually
# carry (❌ ×60, ✅ ×36, ⚠ ×8, ⇒ ×67, the Braille spinner of the live
# view) and what the shipped fonts draw: no Fira face draws ❌, ✅, ✗,
# ⚠, ⇒, ⌈, ⌋ or ▸, and no shipped font drew the Braille block or an
# emoji.  Three fonts close the gap: Noto Sans Symbols 2 (the Braille,
# ✔ ✗ ⚠, the shapes), Noto Sans Math (⇄ ∝, ⌈ ⌋, the mathematical
# letters) and Noto Emoji (the emoji, ❌ ✅).  This check holds the
# shipped fonts to that coverage and holds the build to shipping them.
#
# Exit codes: 0 — the coverage holds; 1 — it does not.

set -u
cd "$(dirname "$0")/.."
export PATH="/run/current-system/sw/bin:/usr/bin:/bin:$PATH"

fail=0
note() { echo "symbol fonts: $*"; fail=1; }

require() { # require FONT-NAME CODEPOINTS...
  local file="branding/fonts/$1"; shift
  if [ ! -f "$file" ]; then
    note "$file is missing from branding/fonts"
    return
  fi
  local missing
  missing=$(python3 - "$file" "$@" <<'PY'
import subprocess, sys
font = sys.argv[1]
out = subprocess.run(['fc-query', '--format=%{charset}\n', font],
                     capture_output=True, text=True).stdout
cov = set()
for part in out.split('\n')[0].split():
    a, _, b = part.partition('-')
    lo = int(a, 16)
    hi = int(b, 16) if b else lo
    cov.update(range(lo, hi + 1))
sys.stdout.write(''.join(c for arg in sys.argv[2:] for c in arg
                         if ord(c) not in cov))
PY
) || note "$(basename "$file"): the coverage probe failed"
  [ -z "$missing" ] || note "$(basename "$file") does not draw: $missing"
}

require NotoSansSymbols2-Regular.ttf "✔✗⚠⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏▲▼■□"
require NotoSansMath-Regular.ttf "→⇄⇒←↑↓↔⇔∝⌈⌉⌊⌋∈∉∪∩⊗𝑥𝐀𝛽𝜋"
require NotoEmoji-VF.ttf "❌✅🚀✨🔥💡📌🎯🐛🧪📊📈🧠📝"

grep -q 'branding/fonts/\*\.ttf' scripts/build-yeah-mobile.sh \
  || note "the build no longer copies branding/fonts/*.ttf into the APK"
grep -q "Noto" LICENSES.md \
  || note "LICENSES.md names no Noto font"

if [ "$fail" -eq 1 ]; then
  exit 1
fi
echo "symbol fonts: the coverage holds"
exit 0
