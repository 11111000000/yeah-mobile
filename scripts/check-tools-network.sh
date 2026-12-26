#!/usr/bin/env bash
# scripts/check-tools-network.sh — the tools of the phone speak the network.
#
# The walk of 2026-12-24 found the tools broken by the build, not by
# the network: ssh, scp and ssh-keygen were x86-64 host binaries (the
# openssh build passed no cross compiler), curl linked a libcurl the
# APK does not carry, and git was built with NO_CURL, so no
# remote-https existed.  This check verifies the subject: every tool
# answers aarch64, the curl binary carries no libcurl.so dependency
# (a static build links the library in), the https remote helper of
# git exists, and the build script carries the three decisions that
# produced them — the cross compile of openssh, the static curl and
# the curl-enabled git.
#
# Exit codes: 0 pass, 1 fail.
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
bin="$root/build/tools/bin"
script="$root/scripts/build-android-tools.sh"
fail=0

# The tools live in two places: the build tree (build/tools/bin, which
# never enters git) and the artifact the phone installs.  An isolated
# copy of the repository carries no build tree; there the check reads
# the tools the newest artifact of the checkout carries, under the
# names the APK gives them (lib/arm64-v8a/libtool-NAME.so).
if [ ! -x "$bin/ssh" ]; then
  apk="$(ls -t "${YEAH_MOBILE_ARTIFACTS:-/home/az/Projects/yeah-mobile/artifacts}"/yeah-mobile-v*-arm64.apk 2>/dev/null | head -n 1)"
  if [ -z "$apk" ]; then
    echo "tools-network: no build tree and no artifact to read the tools from (build the tools first)"
    exit 1
  fi
  echo "tools-network: read from the artifact $(basename "$apk")"
  bin="$(mktemp -d)"
  trap 'rm -rf "$bin"' EXIT
  for t in git git-remote-https ssh scp ssh-keygen curl; do
    python3 - "$apk" "lib/arm64-v8a/libtool-$t.so" "$bin/$t" <<'PY'
import sys, zipfile
apk, name, out = sys.argv[1:4]
with zipfile.ZipFile(apk) as z:
    open(out, "wb").write(z.read(name))
PY
    chmod 755 "$bin/$t" 2>/dev/null
  done
fi

count=0
for t in git git-remote-https ssh scp ssh-keygen curl; do
  count=$((count + 1))
  if [ ! -x "$bin/$t" ]; then
    echo "tools-network: $t is missing in build/tools/bin (build the tools first)"
    fail=1
    continue
  fi
  if file "$bin/$t" | grep -q "ARM aarch64"; then
    echo "tools-network: $t is aarch64"
  else
    echo "tools-network: $t is not aarch64 (the build lost its cross compiler)"
    fail=1
  fi
done
if [ "$count" -lt 6 ]; then
  echo "tools-network: the set is incomplete ($count tools, want 6)"
  fail=1
fi

if grep -qa "libcurl.so" "$bin/curl" 2>/dev/null; then
  echo "tools-network: curl still references libcurl.so (the dynamic link of a library the APK does not carry)"
  fail=1
else
  echo "tools-network: curl carries its libcurl inside (static)"
fi

if [ -x "$bin/git-remote-https" ]; then
  echo "tools-network: git-remote-https exists"
else
  echo "tools-network: git-remote-https is missing (git without https)"
  fail=1
fi

grep -q 'CC="$CC" AR="$AR" ./configure --host=$HOST --prefix="$TOOLS"' \
  "$script" || { echo "tools-network: the openssh build passes no cross compiler"; fail=1; }
grep -q -- "--disable-shared" "$script" \
  || { echo "tools-network: the curl build lost its static link"; fail=1; }
grep -q -- "git-remote-https" "$script" \
  || { echo "tools-network: the build does not ship the https remote of git"; fail=1; }
grep -q "CURL_LDFLAGS" "$script" \
  || { echo "tools-network: the git build lost its libcurl"; fail=1; }

if [ "$fail" -ne 0 ]; then
  echo "tools-network: FAIL"
  exit 1
fi
echo "tools-network: the tools of the phone speak the network"
