#!/bin/sh
# Smoke test: real install + launch of the release APK on a real device.
# The static gate (check-install-readiness.py) cannot see a runtime
# crash; this script can.  It refuses honestly when no device is
# attached -- it never fakes a pass.
#
# Usage: scripts/smoke-install.sh [--clean] [APK]
#   --clean   uninstall org.yeah.mobile first (DESTROYS the app's data
#             on the device: sessions, agent key).  Without it the APK
#             is installed over whatever is there (adb install -r),
#             which is the update scenario the reporters hit.
#   APK       defaults to scripts/current.apk, then the newest
#             artifacts/yeah-mobile-*-arm64.apk.
# Device selection: ANDROID_SERIAL, or the only attached device.
#
# Exit: 0 install+launch+process alive; 1 a step failed (the exact
# INSTALL_FAILED_* code is printed); 2 no device / no APK / bad usage.
set -eu

PKG=org.yeah.mobile
ACT=org.gnu.emacs.EmacsActivity
HERE=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)

clean=0
apk=""
for arg in "$@"; do
    case "$arg" in
        --clean) clean=1 ;;
        -h|--help) sed -n '2,17p' "$0"; exit 0 ;;
        *) apk="$arg" ;;
    esac
done

if [ -z "$apk" ]; then
    if [ -f "$HERE/scripts/current.apk" ]; then
        apk="$HERE/scripts/current.apk"
    else
        apk=$(ls -t "$HERE"/artifacts/yeah-mobile-*-arm64.apk 2>/dev/null | head -1 || true)
    fi
fi
if [ -z "$apk" ] || [ ! -f "$apk" ]; then
    echo "smoke-install: no APK to install (give one, or build artifacts/)" >&2
    exit 2
fi

command -v adb >/dev/null 2>&1 || {
    echo "smoke-install: adb is not on PATH -- no smoke possible" >&2; exit 2; }

devices=$(adb devices | awk 'NR>1 && $2=="device" {print $1}')
n=$(printf '%s\n' "$devices" | grep -c . || true)
if [ "$n" -eq 0 ]; then
    echo "smoke-install: NO DEVICE ATTACHED -- refusing to claim a pass." >&2
    echo "  Attach a phone with USB debugging (adb devices must list it)," >&2
    echo "  or run this on a host with an emulator.  Static checks are" >&2
    echo "  check-install-readiness.py; they are not this smoke." >&2
    exit 2
fi
if [ "$n" -gt 1 ] && [ -z "${ANDROID_SERIAL:-}" ]; then
    echo "smoke-install: $n devices attached; set ANDROID_SERIAL to one of:" >&2
    printf '  %s\n' $devices >&2
    exit 2
fi
serial=${ANDROID_SERIAL:-$devices}
A="adb -s $serial"

echo "== device facts (paste into docs/INSTALL-REPORT-TEMPLATE.md)"
echo "model:    $($A shell getprop ro.product.model | tr -d '\r')"
echo "android:  $($A shell getprop ro.build.version.release | tr -d '\r') (sdk $($A shell getprop ro.build.version.sdk | tr -d '\r'))"
echo "rom:      $($A shell getprop ro.build.display.id | tr -d '\r')"
echo "abilist:  $($A shell getprop ro.product.cpu.abilist | tr -d '\r')"
echo "pagesize: $($A shell getconf PAGE_SIZE | tr -d '\r')"
echo "apk:      $apk"
echo "sha256:   $(sha256sum "$apk" | cut -d' ' -f1)"
prev=$($A shell dumpsys package "$PKG" 2>/dev/null | grep -m1 versionCode | tr -d '\r' || true)
echo "previous: ${prev:-not installed}"

if [ "$clean" -eq 1 ]; then
    echo "== clean scenario: uninstalling $PKG (app data on the device is lost)"
    $A uninstall "$PKG" || true
fi

echo "== adb install -r"
out=$($A install -r "$apk" 2>&1) || {
    echo "$out"
    echo "smoke-install: INSTALL FAILED -- the line above carries the exact code" >&2
    exit 1
}
echo "$out"
case "$out" in
    *Success*) ;;
    *) echo "smoke-install: install did not answer Success" >&2; exit 1 ;;
esac

echo "== launch $PKG/$ACT"
$A logcat -c || true
$A shell am start -n "$PKG/$ACT" || {
    echo "smoke-install: am start failed" >&2; exit 1; }

# bounded wait: the process must appear and stay alive
alive=0
i=0
while [ "$i" -lt 15 ]; do
    if $A shell pidof "$PKG" >/dev/null 2>&1; then alive=1; break; fi
    i=$((i+1)); sleep 1
done
if [ "$alive" -eq 0 ]; then
    echo "smoke-install: the process never appeared -- crash at launch?" >&2
    $A logcat -d -t 200 | grep -A20 "FATAL EXCEPTION" || true
    exit 1
fi
sleep 3
if ! $A shell pidof "$PKG" >/dev/null 2>&1; then
    echo "smoke-install: the process died within 3 s of launch" >&2
    $A logcat -d -t 200 | grep -A20 "FATAL EXCEPTION" || true
    exit 1
fi
if $A logcat -d | grep -q "FATAL EXCEPTION.*$PKG\|Process: $PKG"; then
    echo "smoke-install: FATAL EXCEPTION for $PKG in logcat" >&2
    $A logcat -d | grep -A20 "FATAL EXCEPTION" | head -40
    exit 1
fi

echo "smoke-install: PASS -- installed, launched, process alive ($($A shell pidof "$PKG" | tr -d '\r'))"