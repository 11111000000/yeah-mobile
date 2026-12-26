#!/usr/bin/env bash
# scripts/check-boot-preloader.sh — the boot preloader rides the build.
#
# While Emacs starts, the window between the system splash and the
# first Emacs frame carries the brand logo centered on the brand
# stage: the bootstrap installs the overlay in EmacsActivity, removes
# it at the first frame Emacs draws, and the build gate refuses a dex
# without the preloader marker.
#
# Exit codes: 0 pass, 1 fail.
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
build="$root/scripts/build-yeah-mobile.sh"
bootstrap="$root/patches/EmacsApplication-bootstrap.patch"
fail=0

grep -q 'java/org/gnu/emacs/EmacsActivity.java' \
  "$build" || { echo "boot-preloader: the build does not reset the activity"; fail=1; }
grep -q 'yeah-mobile-boot-overlay' \
  "$build" || { echo "boot-preloader: the build does not re-apply the overlay patch"; fail=1; }
grep -q 'yeah-mobile-boot-overlay' \
  "$bootstrap" || { echo "boot-preloader: the bootstrap has no overlay marker"; fail=1; }
grep -q 'yeahAddBootOverlay' \
  "$bootstrap" || { echo "boot-preloader: the bootstrap does not install the overlay"; fail=1; }
grep -q 'yeahRemoveBootOverlay' \
  "$bootstrap" || { echo "boot-preloader: the overlay never goes away"; fail=1; }
grep -q 'addOnPreDrawListener' \
  "$bootstrap" || { echo "boot-preloader: the overlay ignores the first frame"; fail=1; }
grep -q 'check-boot-preloader.py' \
  "$build" || { echo "boot-preloader: the build gate does not check the dex marker"; fail=1; }

if [ "$fail" -ne 0 ]; then
  echo "boot-preloader: FAIL"
  exit 1
fi
echo "boot-preloader: the boot preloader rides the build and the gate"
