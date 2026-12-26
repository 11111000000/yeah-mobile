#!/usr/bin/env bash
# scripts/check-child-package.sh — the noninteractive child speaks the
# installed package.
#
# libandroid-emacs.so starts org.gnu.emacs.EmacsNoninteractive, whose
# main() asks ActivityThread for the package "org.gnu.emacs" three
# times; this distribution is installed as org.yeah.mobile, so the
# stock constants answer NULL and the child dies before Emacs starts
# (the run of 2026-12-26 14:43).  The build renames the three constants
# in the built tree and the dex carries the new name; the loadClass
# literal keeps the Java package (--custom-package compiles the classes
# as org.gnu.emacs).
#
# Two layers, each holds when present:
#   source   — build/emacs/java/org/gnu/emacs/EmacsNoninteractive.java:
#              three renamed constants, no stock constant, loadClass whole;
#   artifact — classes.dex of the apk: the renamed string rides in it and
#              the loadClass literal is there.
# An apk that is not at hand is a failure, not a pass.
# Exit codes: 0 pass, 1 fail.
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
fail=0

src="${YEAH_MOBILE_BUILD:-$root/build}/emacs/java/org/gnu/emacs/EmacsNoninteractive.java"
if [ -f "$src" ]; then
  renamed=$(grep -c '"org\.yeah\.mobile",' "$src")
  clazz=$(grep -c 'loadClass ("org\.gnu\.emacs\.EmacsNoninteractive")' "$src")
  stock=$(grep -c '"org\.gnu\.emacs",' "$src")
  [ "$renamed" -eq 3 ] || { echo "child-package: the built tree carries $renamed renamed constants, want 3"; fail=1; }
  [ "$clazz" -eq 1 ] || { echo "child-package: the loadClass literal is missing from the built tree"; fail=1; }
  [ "$stock" -eq 0 ] || { echo "child-package: the built tree still carries $stock stock package constants"; fail=1; }
else
  echo "child-package: no built tree at $src — the artifact layer decides"
fi

apk="${YEAH_MOBILE_APK:-}"
if [ -z "$apk" ]; then
  apk="$root/scripts/current.apk"
  if [ ! -f "$apk" ] && [ -f /home/az/Projects/yeah-mobile/artifacts/yeah-mobile-v0.62-arm64.apk ]; then
    apk=/home/az/Projects/yeah-mobile/artifacts/yeah-mobile-v0.62-arm64.apk
  fi
fi
if [ -f "$apk" ]; then
  counts=$(python3 - "$apk" <<'PYEOF'
import sys, zipfile
try:
    data = zipfile.ZipFile(sys.argv[1]).read("classes.dex")
except KeyError:
    print("no-dex no-class")
    raise SystemExit
print(data.count(b"org.yeah.mobile"), data.count(b"org.gnu.emacs.EmacsNoninteractive"))
PYEOF
)
  renamed=${counts%% *}
  clazz=${counts##* }
  [ "$renamed" -ge 1 ] || { echo "child-package: the dex of $apk carries no renamed package constant"; fail=1; }
  [ "$clazz" -ge 1 ] || { echo "child-package: the dex of $apk lost the loadClass literal"; fail=1; }
else
  echo "child-package: no apk at hand (scripts/current.apk, artifacts, \$YEAH_MOBILE_APK)"
  fail=1
fi

if [ "$fail" -ne 0 ]; then
  echo "child-package: FAIL"
  exit 1
fi
echo "child-package: the noninteractive child speaks the installed package"
