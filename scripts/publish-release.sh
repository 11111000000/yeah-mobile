#!/usr/bin/env bash
# Publish a built APK as a GitHub Release: the tag rides the artifacts
# commit, the APK and its idsig ride as release assets, and GitHub
# starts counting downloads of the asset (raw links are never counted).
# Usage: ./scripts/publish-release.sh v0.29
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
cd "$HERE"

VER="${1:-}"
[ -n "$VER" ] || { echo "usage: $0 v0.29" >&2; exit 2; }
case "$VER" in v*) ;; *) VER="v$VER" ;; esac

APK="$HERE/artifacts/yeah-mobile-$VER-arm64.apk"
IDSIG="$APK.idsig"
[ -f "$APK" ] || { echo "ERROR: $APK not found — build first" >&2; exit 2; }

git fetch origin main -q
# The tag rides the commit whose changelog carries this version's
# section, so the release points at the source state the build came
# from — not at whatever HEAD happens to be today.  The APK itself
# never enters git: the local file is the build's output, GitHub
# Releases is the distribution, and the repository keeps only the
# sources (the rule of 2026-12-23 — artifacts stopped accumulating
# in the repository).
COMMIT=$(git log -1 --format=%H -S "## $VER " -- CHANGELOG.md)
[ -n "$COMMIT" ] || { echo "ERROR: no changelog commit carries $VER — write the section and commit it first" >&2; exit 2; }
# grep without -q reads the stream to the end: under pipefail a -q that
# exits at the first match lets git show die of SIGPIPE and turns a good
# changelog into "lost the section" (the race of 2026-12-29, 46 KB file).
git show "$COMMIT:CHANGELOG.md" | grep "^## $VER " >/dev/null || {
  echo "ERROR: the changelog commit $COMMIT lost the $VER section" >&2
  exit 2
}
git merge-base --is-ancestor "$COMMIT" origin/main || {
  echo "ERROR: the changelog commit $COMMIT is not on origin/main — commit and push it first" >&2
  exit 2
}

if gh release view "$VER" >/dev/null 2>&1; then
  echo "ERROR: release $VER already exists" >&2
  exit 2
fi

# The release gate: the new APK must pass install-readiness against
# the previous release (scripts/current.apk) — versionCode grows and
# the signing certificate stays.  The v0.70 rotation orphaned every
# installed phone because nothing compared the two certificates; a
# deliberate rotation is the flag below, said out loud in the notes.
# After a release, refresh the anchor (scripts/current.apk) together
# with the splash claim's version in spec.json — they move as one.
PREVIOUS="$HERE/scripts/current.apk"
GATE_ARGS=()
ROTATION_NOTE=""
if [ -f "$PREVIOUS" ]; then
  GATE_ARGS=(--previous-apk "$PREVIOUS")
  if [ "${YEAH_MOBILE_CERT_ROTATION:-0}" = "1" ]; then
    GATE_ARGS+=(--allow-cert-rotation)
    ROTATION_NOTE="- WARNING: the signing certificate rotated with this release — every installed phone must uninstall the old version first; the update cannot cross the key change"
    echo "WARNING: YEAH_MOBILE_CERT_ROTATION=1 — every installed phone must uninstall first" >&2
  fi
else
  echo "WARNING: no scripts/current.apk — versionCode/certificate continuity unchecked" >&2
fi
python3 "$HERE/scripts/check-install-readiness.py" "$APK" "${GATE_ARGS[@]}"

SHA=$(sha256sum "$APK" | cut -d' ' -f1)
SIZE_MIB=$(awk "BEGIN{printf \"%.0f\", $(stat -c%s "$APK")/1048576}")
SHORT=$(git rev-parse --short "$COMMIT")
# The checksum rides as its own asset: a person (or a script) can
# verify the download without scraping the release notes.
SHAFILE="$APK.sha256"
printf '%s  %s\n' "$SHA" "$(basename "$APK")" > "$SHAFILE"

# The certificate fingerprint lets a person tell «the key changed»
# from «the download broke»: the v0.69 Android 17 refusal looked
# identical for both, and only this line answers which one it was.
# The tool bar of the release is the same one the build rode: the
# 16 KB zipalign and the apksigner live in android-15, and the
# android-14 fallback carries neither the flag nor a java on PATH.
BT="${YEAH_MOBILE_BUILD_TOOLS:-${SDK_BUILD_TOOLS:-$HOME/android-toolchain/android-15}}"
# The `|| true` is not decoration: outside `nix develop` apksigner is
# absent, grep answers 1 on the empty stream, and pipefail + set -e
# killed the script after the readiness gate with no message at all
# (measured twice on 2026-12-30, before the openssl fallback could
# run).  The same early-exit race rides every `grep -m1` pipeline
# here, so the substitution survives the miss and the fallback reads.
CERT_FP=$("$BT/apksigner" verify --print-certs "$APK" 2>/dev/null \
          | grep -m1 "SHA-256 digest" | sed 's/.*: //' || true)
# apksigner needs a java; outside `nix develop` there is none, and
# the notes then read «unavailable» while the key is in the APK.
# The v1 signature of a minSdk-22 build carries the certificate as
# a PKCS#7 blob: openssl reads the same fingerprint with no java.
if [ -z "$CERT_FP" ]; then
  CERT_FP=$(python3 -c "
import zipfile,sys,glob
z=zipfile.ZipFile('$APK')
n=[x for x in z.namelist() if x.startswith('META-INF/') and x.endswith('.RSA')]
sys.stdout.buffer.write(z.read(n[0]) if n else b'')
" 2>/dev/null \
            | openssl pkcs7 -inform DER -print_certs 2>/dev/null \
            | openssl x509 -noout -fingerprint -sha256 2>/dev/null \
            | sed 's/.*Fingerprint=//; s/://g' | tr 'A-F' 'a-f')
fi
[ -n "$CERT_FP" ] || CERT_FP="unavailable"
SDK_INFO=$("$BT/aapt" dump badging "$APK" 2>/dev/null \
           | grep -E "^sdkVersion|^targetSdkVersion" \
           | sed "s/^sdkVersion:'\([0-9]*\)'/minSdk: \1/; s/^targetSdkVersion:'\([0-9]*\)'/targetSdk: \1/" \
           | tr '\n' ' ' || echo "")

NOTES=$(cat <<NOTE
Yeah Mobile $VER — arm64, signed APK.

- sha256: \`$SHA\`
- size: ${SIZE_MIB} MiB
- signing cert (SHA-256): \`$CERT_FP\`
- ${SDK_INFO:-minSdk/targetSdk: see the APK}
- source: the changelog commit $SHORT
- build: \`YEAH_MOBILE_VERSION=$VER nix develop -c ./scripts/build-yeah-mobile.sh\`
- install: over v0.70+ this is an update; over v0.69 or older uninstall first (the signing key rotated at v0.70)
$ROTATION_NOTE
NOTE
)

ASSETS=("$APK" "$SHAFILE")
[ -f "$IDSIG" ] && ASSETS+=("$IDSIG")

if ! git rev-parse -q --verify "refs/tags/$VER" >/dev/null; then
  git tag -a "$VER" -m "Yeah Mobile $VER" "$COMMIT"
  git push origin "$VER" -q
fi

gh release create "$VER" "${ASSETS[@]}" --verify-tag \
  --title "Yeah Mobile $VER" --notes "$NOTES"

echo "published: https://github.com/11111000000/yeah-mobile/releases/tag/$VER"
gh release view "$VER" --json assets --jq '.assets[] | "\(.name): \(.download_count) downloads"'
