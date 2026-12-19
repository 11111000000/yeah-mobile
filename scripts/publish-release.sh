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
git merge-base --is-ancestor HEAD origin/main || {
  echo "ERROR: HEAD is not on origin/main — commit and push the artifacts commit first" >&2
  exit 2
}

if gh release view "$VER" >/dev/null 2>&1; then
  echo "ERROR: release $VER already exists" >&2
  exit 2
fi

SHA=$(sha256sum "$APK" | cut -d' ' -f1)
SIZE_MIB=$(awk "BEGIN{printf \"%.0f\", $(stat -c%s "$APK")/1048576}")
COMMIT=$(git rev-parse --short HEAD)

NOTES=$(cat <<NOTE
Yeah Mobile $VER — arm64, signed APK.

- sha256: \`$SHA\`
- size: ${SIZE_MIB} MiB
- source: the artifacts commit $COMMIT
- build: \`YEAH_MOBILE_VERSION=$VER nix develop -c ./scripts/build-yeah-mobile.sh\`
NOTE
)

ASSETS=("$APK")
[ -f "$IDSIG" ] && ASSETS+=("$IDSIG")

gh release create "$VER" "${ASSETS[@]}" --target "$(git rev-parse HEAD)" \
  --title "Yeah Mobile $VER" --notes "$NOTES"

echo "published: https://github.com/11111000000/yeah-mobile/releases/tag/$VER"
gh release view "$VER" --json assets --jq '.assets[] | "\(.name): \(.download_count) downloads"'
