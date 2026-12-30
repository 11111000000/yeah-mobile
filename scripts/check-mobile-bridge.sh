#!/usr/bin/env bash
# scripts/check-mobile-bridge.sh — the phone can ship the emacsclient bridge.
#
# The UI Emacs must start a server, the clean service child must be able
# to call the bundled aarch64 emacsclient, and the service init must
# register the three bridge tools.  A diagnostic build may also request
# Android's debuggable manifest through YEAH_MOBILE_ANDROID_DEBUG=1.
#
# Exit codes: 0 pass, 1 fail.
set -u

root="$(cd "$(dirname "$0")/.." && pwd)"
build="$root/scripts/build-yeah-mobile.sh"
patch="$root/patches/EmacsApplication-bootstrap.patch"
service="$root/payload/yeah-mobile/yeah/yeah-product.el"
fail=0

need() {
  local file="$1" pattern="$2" what="$3"
  if grep -Fq -- "$pattern" "$file"; then
    echo "mobile-bridge: $what"
  else
    echo "mobile-bridge: missing $what in $file" >&2
    fail=1
  fi
}

need "$build" 'YEAH_MOBILE_ANDROID_DEBUG' 'the debug build switch'
need "$build" '--with-android-debug' 'the debuggable configure flag'
need "$build" 'libtool-emacsclient.so' 'the emacsclient APK asset'
need "$build" 'cross/lib-src/emacsclient' 'the cross-built emacsclient'
need "$patch" '"emacsclient"' 'the bootstrap emacsclient tool'
need "$patch" "(require 'server)" 'the UI Emacs server'
need "$patch" '(server-start nil t)' 'the UI Emacs server start'
need "$patch" 'server-socket-dir' 'the UI Emacs server socket directory'
need "$service" "(require 'yeah-bridge)" 'the service bridge require'
need "$service" '(yeah-bridge-register)' 'the bridge tool registration'
need "$service" 'yeah-bridge-program' 'the bridge emacsclient path'
need "$service" 'yeah-bridge-server' 'the bridge server socket'

client="$root/build/emacs/cross/lib-src/emacsclient"
if [ -f "$client" ]; then
  if file "$client" | grep -q "ARM aarch64"; then
    echo "mobile-bridge: the cross-built emacsclient is aarch64"
  else
    echo "mobile-bridge: the cross-built emacsclient is not aarch64" >&2
    fail=1
  fi
fi

apk="$(ls -t "$root"/artifacts/yeah-mobile-v*-arm64.apk 2>/dev/null | head -n 1)"
if [ -n "$apk" ]; then
  if python3 - "$apk" <<'PY'
import sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as z:
    data = z.read("lib/arm64-v8a/libtool-emacsclient.so")
    assert data[:4] == b"\x7fELF"
    # e_machine is little-endian at offset 18; AArch64 is 183.
    assert int.from_bytes(data[18:20], "little") == 183
PY
  then
    echo "mobile-bridge: $(basename "$apk") carries aarch64 emacsclient"
  else
    echo "mobile-bridge: $(basename "$apk") has no aarch64 emacsclient" >&2
    fail=1
  fi
else
  echo "mobile-bridge: no APK artifact to inspect; source contract only"
fi

if [ "$fail" -ne 0 ]; then
  echo "mobile-bridge: FAIL"
  exit 1
fi
echo "mobile-bridge: the phone can ship the emacsclient bridge"
