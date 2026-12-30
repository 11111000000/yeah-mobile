#!/usr/bin/env bash
# Yeah Mobile builder (reproducible): Emacs APK + the Yeah agent baked in.
# Run: nix develop -c ./scripts/build-yeah-mobile.sh
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="${YEAH_MOBILE_BUILD:-$HERE/build}"
SRC="$BUILD/emacs"
OUT="$HERE/artifacts"
PAYLOAD="$HERE/payload/yeah-mobile"
# The flake devShell pins the toolchain (SDK_BUILD_TOOLS, ANDROID_NDK,
# ANDROID_JAR, ANDROID_CC); the YEAH_MOBILE_* env overrides it; the
# $HOME paths are the last resort of a bare shell.  Before this order
# `nix develop -c' pinned nothing: the build used whatever sat in
# $HOME/android-toolchain regardless of the flake.
BT="${YEAH_MOBILE_BUILD_TOOLS:-${SDK_BUILD_TOOLS:-$HOME/android-toolchain/android-15}}"
NDK="${YEAH_MOBILE_NDK:-${ANDROID_NDK:-$HOME/android-toolchain/android-ndk-r27c}}"
JAR="${YEAH_MOBILE_JAR:-${ANDROID_JAR:-$HOME/android-toolchain/android-36/android.jar}}"
CC="${YEAH_MOBILE_CC:-${ANDROID_CC:-$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin/aarch64-linux-android22-clang}}"
LOGO="${YEAH_LOGO:-$HERE/branding/logo-stage.svg}"
VER="${YEAH_MOBILE_VERSION:-v0.9}"
STAGE="${YEAH_MOBILE_STAGE:-$BUILD/stage-$VER}"
KEYSTORE="${YEAH_MOBILE_KEYSTORE:-$HERE/keystore/yeah-mobile.keystore}"
ANDROID_DEBUG="${YEAH_MOBILE_ANDROID_DEBUG:-0}"

mkdir -p "$BUILD" "$OUT"

# The private signing key is deliberately outside git: builds signed
# with it update each other on the phone, and the app data carries the
# person's API key (java/README of the port encourages a shared key;
# that trade is refused here).  Fail loudly instead of silently
# regenerating a key that would orphan every installed build.
if [ ! -f "$KEYSTORE" ]; then
  echo "ERROR: the private signing key is missing: $KEYSTORE" >&2
  echo "It is kept outside git on purpose.  Ask the operator for the" >&2
  echo "keystore or generate a new one, accepting that builds signed" >&2
  echo "with it cannot update over builds signed with another key." >&2
  exit 1
fi
KEYPASS=$(cat "$KEYSTORE.pass")

# Upstream android ports of the dependencies: TLS, text shaping,
# images and xml (java/INSTALL, sections GNUTLS through LIBXML2).
"$HERE/scripts/build-android-deps.sh" >/dev/null
NDK_PATH=$(cat "$BUILD/deps/ndk-path.txt")

[ -d "$SRC/.git" ] || git clone -q --depth 1 --branch emacs-31.1 \
  https://github.com/emacs-mirror/emacs.git "$SRC"

# The patch carries the whole Yeah Mobile java surface: the bootstrap,
# the manifest, the Makefile, the icons and the boot preloader.
# Re-apply it whenever any of its parts is missing: a patch updated
# by a wave must not be skipped by a marker left by an older version
# (v0.30-v0.32 shipped without the tools code for exactly that
# reason).  Reset the patched files first, so an already-applied
# older version cannot block the apply.
PATCH_FILES="java/org/gnu/emacs/EmacsApplication.java java/org/gnu/emacs/EmacsView.java \
java/org/gnu/emacs/EmacsActivity.java java/AndroidManifest.xml.in java/Makefile.in \
java/res/drawable/emacs_foreground.xml \
java/res/mipmap/emacs_icon.png"
if ! grep -q yeah-mobile-agent-presets "$SRC/java/org/gnu/emacs/EmacsApplication.java" \
   || ! grep -q yeah-mobile-tools-bin "$SRC/java/org/gnu/emacs/EmacsApplication.java" \
   || ! grep -q '"emacsclient"' "$SRC/java/org/gnu/emacs/EmacsApplication.java" \
   || ! grep -q 'yeah-splash--load-settings' "$SRC/java/org/gnu/emacs/EmacsApplication.java" \
   || ! grep -q 'default-directory' "$SRC/java/org/gnu/emacs/EmacsApplication.java" \
   || ! grep -q yeah-mobile-keypreime-down "$SRC/java/org/gnu/emacs/EmacsView.java" \
   || ! grep -q yeah-mobile-boot-overlay "$SRC/java/org/gnu/emacs/EmacsActivity.java" \
   || ! grep -q 'launcher tile' "$SRC/java/org/gnu/emacs/EmacsActivity.java"; then
  git -C "$SRC" checkout -- $PATCH_FILES
  git -C "$SRC" apply "$HERE/patches/EmacsApplication-bootstrap.patch"
fi

sed -i 's/package="org.gnu.emacs"/package="org.yeah.mobile"/; s/android:label="Emacs"/android:label="Yeah Mobile"/' \
  "$SRC/java/AndroidManifest.xml.in"

# The exec helpers (libloader.so, libexec1.so) link with an empty
# LDFLAGS in exec/Makefile: the 16 KB flag reaches the ndk-build
# modules through ndk_BUILD_SO_LDFLAGS but not this subdirectory, so
# loader and exec1 ship with 4 KB segments and die on 16 KB devices
# (Android 15+; the v0.69 audit).  The flag appended here rides
# configure's @LDFLAGS@ whatever it carries.
# loader rides LOADERFLAGS (LD, not CC): the same 16 KB page flag.
grep -q "LOADERFLAGS.*max-page-size" "$SRC/exec/Makefile.in" || \
  sed -i 's|^\([ \t]*LOADERFLAGS = @LOADERFLAGS@\)|\1 -z max-page-size=16384|' \
    "$SRC/exec/Makefile.in"
grep -q 'max-page-size' "$SRC/exec/Makefile.in" || \
  sed -i 's|^\([ \t]*LDFLAGS = @LDFLAGS@\)|\1 -Wl,-z,max-page-size=16384|' \
    "$SRC/exec/Makefile.in"

# The versionCode is Emacs's (30), hard-coded in the manifest template:
# every Yeah release rode the same code, so the phone could not tell
# v0.9 from v0.69.  The release version maps onto a monotonic code
# (major * 1000 + minor, so v0.70 is 70) that clears Emacs's 30 and
# grows with every release.
VER_CODE="$(printf '%s' "$VER" | sed 's/^v//' | awk -F. '{print $1 * 1000 + $2}')"
if ! [ "$VER_CODE" -gt 30 ] 2>/dev/null; then
  echo "ERROR: versionCode $VER_CODE from $VER does not clear Emacs's 30" >&2
  exit 1
fi
sed -i "s|android:versionCode=\"[0-9]*\"|android:versionCode=\"$VER_CODE\"|" \
  "$SRC/java/AndroidManifest.xml.in"

# Android backup: only the person's settings ride in the cloud backup
# and the device-to-device transfer; the payload, the fonts and the
# sessions are too big or public (the payload rebuilds from the APK).
mkdir -p "$SRC/java/res/xml"
cat > "$SRC/java/res/xml/backup_rules.xml" <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<full-backup-content>
  <include domain="file" path=".emacs.d/yeah-mobile/settings.el"/>
</full-backup-content>
XML
cat > "$SRC/java/res/xml/data_extraction_rules.xml" <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<data-extraction-rules>
  <cloud-backup>
    <include domain="file" path=".emacs.d/yeah-mobile/settings.el"/>
  </cloud-backup>
  <device-transfer>
    <include domain="file" path=".emacs.d/yeah-mobile/settings.el"/>
  </device-transfer>
</data-extraction-rules>
XML
grep -q dataExtractionRules "$SRC/java/AndroidManifest.xml.in" || \
  sed -i 's|android:allowBackup="true"|android:allowBackup="true"\n\t       android:fullBackupContent="@xml/backup_rules"\n\t       android:dataExtractionRules="@xml/data_extraction_rules"|' \
    "$SRC/java/AndroidManifest.xml.in"

# Turn-finished notifications on Android 13+ need the runtime
# permission declared; the person enables it once in App info.
grep -q POST_NOTIFICATIONS "$SRC/java/AndroidManifest.xml.in" || \
  sed -i 's|android:targetSdkVersion="36"/>|android:targetSdkVersion="36"/>\n  <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>|' \
    "$SRC/java/AndroidManifest.xml.in"

grep -q custom-package "$SRC/java/Makefile.in" || \
  sed -i 's|$(AAPT) p -I "$(ANDROID_JAR)" -F $@|$(AAPT) p -I "$(ANDROID_JAR)" -F $@ --custom-package org.gnu.emacs|; s|-J $(dir $@) -M AndroidManifest.xml|--custom-package org.gnu.emacs -J $(dir $@) -M AndroidManifest.xml|' \
  "$SRC/java/Makefile.in"

# The noninteractive child Emacs asks ActivityThread for its package by
# the stock name in three places (EmacsNoninteractive.main; the run of
# 2026-12-26 14:43 answered «getPackageInfo returned NULL» on every
# start), and this distribution is installed as org.yeah.mobile.  The
# three constants follow the manifest rename; the loadClass literal
# keeps the Java package -- --custom-package compiles the classes as
# org.gnu.emacs.
grep -q '"org\.yeah\.mobile",' "$SRC/java/org/gnu/emacs/EmacsNoninteractive.java" || \
  sed -i 's/"org\.gnu\.emacs",/"org.yeah.mobile",/g' \
    "$SRC/java/org/gnu/emacs/EmacsNoninteractive.java"

cat > "$SRC/java/res/drawable/emacs_foreground.xml" <<'ICON'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
  android:width="108dp" android:height="108dp"
  android:viewportWidth="48" android:viewportHeight="48">
  <group android:scaleX="0.62" android:scaleY="0.62" android:pivotX="24" android:pivotY="24">
    <path android:pathData="M9.5,10.5 L24,26.5 M38.5,10.5 L24,26.5 M24,26.5 L24,39"
      android:strokeColor="#FFFFFF" android:strokeWidth="3.4"
      android:strokeLineCap="round" android:strokeLineJoin="round" android:fillColor="#00000000"/>
    <path android:fillColor="#FFFFFF" android:pathData="M6.4,10.5 a3.1,3.1 0 1,0 6.2,0 a3.1,3.1 0 1,0 -6.2,0 Z"/>
    <path android:fillColor="#FFFFFF" android:pathData="M35.4,10.5 a3.1,3.1 0 1,0 6.2,0 a3.1,3.1 0 1,0 -6.2,0 Z"/>
  </group>
</vector>
ICON
# The launcher icon is the brand stage with the bare mark on it, the
# same mark the splash screen draws: the adaptive foreground carries
# the whole Y with its horn circles in white, scaled to the safe zone
# of the adaptive canvas (the outer radius of the mark is 22.9 units
# of the 48 viewport; at 0.62 it stays inside the 66dp circle every
# launcher guarantees, so no mask cuts a horn), and the background is
# the full-bleed brand lilac -- no gradient disc, no white ring, no
# borrowed brand shape (the owner's request of 2026-12-29: the disc
# clipped the mark and read as a foreign logo; white on the brand
# stage is acceptable, bright purple on transparency is the
# alternative).  The legacy png renders the same stage through
# branding/logo-stage.svg for the surfaces that draw it raw (and for
# the Android 12+ system splash).  The splash logo of the payload
# stays the bare lilac mark on transparency (logo-lilac.svg): the
# dashboard buffer is white, and the owner named that look the
# standard.
cat > "$SRC/java/res/drawable/emacs_background.xml" <<'BACK'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
  android:width="108dp" android:height="108dp"
  android:viewportWidth="108" android:viewportHeight="108">
  <path android:pathData="M0,0h108v108h-108z" android:fillColor="#FF3D3D6B"/>
</vector>
BACK
# The devShell carries librsvg (flake.nix); a host whose shell does
# not falls back to the nix-shell road, which needs NIX_PATH.
if command -v rsvg-convert >/dev/null 2>&1; then
  rsvg-convert -w 192 -h 192 "$LOGO" -o "$SRC/java/res/mipmap/emacs_icon.png"
else
  nix-shell -p librsvg --run "rsvg-convert -w 192 -h 192 '$LOGO' -o '$SRC/java/res/mipmap/emacs_icon.png'"
fi

cd "$SRC"
./autogen.sh
ANDROID_DEBUG_FLAG="--without-android-debug"
if [ "$ANDROID_DEBUG" = "1" ]; then
  ANDROID_DEBUG_FLAG="--with-android-debug"
fi
./configure --with-android="$JAR" ANDROID_CC="$CC" \
  SDK_BUILD_TOOLS="$BT" "$ANDROID_DEBUG_FLAG" \
  "--with-ndk-path=$NDK_PATH" \
  --with-gnutls --with-harfbuzz \
  --with-png --with-jpeg --with-gif --with-xml2
make

STAGE="$BUILD/stage-$VER"
# A reused stage is a stale stage: v0.47 was built twice in one stage
# and the second cp -r nested the fixed payload inside the broken
# layer (assets/yeah-mobile/yeah-mobile/...), so the phone read the
# stale file and answered «End of file during parsing» on every start.
# The stage is born empty, or the build does not run.
if [ -d "$STAGE" ]; then
  rm -rf "$STAGE"
fi
mkdir -p "$STAGE"
cd "$STAGE"
unzip -qo "$SRC/java/emacs-31.1-22-arm64-v8a.apk" >/dev/null
cp -r "$PAYLOAD" assets/yeah-mobile
if [ -d assets/yeah-mobile/yeah-mobile ]; then
  echo "ERROR: assets/yeah-mobile/yeah-mobile/ exists: the payload nested instead of replacing a stale stage" >&2
  exit 1
fi
mkdir -p assets/fonts
cp "$HERE"/branding/fonts/*.ttf assets/fonts/

# The sources of the release ride as a shallow clone with origin on
# the public repository: the phone holds the full Elisp tree with its
# history's tip, and `git pull' in files/src/yeah-mobile updates the
# agent (the init file prefers the payload of the sources when it
# exists).  A shallow clone of the build commit keeps the APK small --
# the 391 MiB of the full history stay on GitHub, where they belong.
if [ -d assets/yeah-mobile-src ]; then
  rm -rf assets/yeah-mobile-src
fi
git clone --depth 1 --quiet "file://$HERE" assets/yeah-mobile-src
git -C assets/yeah-mobile-src remote set-url origin \
  https://github.com/11111000000/yeah-mobile.git
rm -rf assets/yeah-mobile-src/build

# CA bundle for the bundled curl (compile-time baked path)
mkdir -p assets/yeah-mobile/etc
curl -sLf https://curl.se/ca/cacert.pem -o assets/yeah-mobile/etc/cacert.pem

# The phone tools ride in lib/ as executables (the only exec-allowed
# location); the bootstrap wraps them onto the agent's PATH.  The
# remote-https helper of git carries its own name: git finds it on the
# PATH of the agent and speaks https.
mkdir -p lib/arm64-v8a
for t in git git-remote-https ssh scp ssh-keygen curl; do
  cp "$HERE/build/tools/bin/$t" "lib/arm64-v8a/libtool-$t.so"
done
# The bridge's client is Emacs's own aarch64 `emacsclient': the UI
# starts the server and the clean service child calls it to evaluate
# in the live editor.  It rides the same libtool-*.so road as the
# other tools and is copied to files/bin/emacsclient by the bootstrap.
if [ ! -x "$SRC/cross/lib-src/emacsclient" ]; then
  echo "ERROR: the cross-built emacsclient is missing: $SRC/cross/lib-src/emacsclient" >&2
  exit 1
fi
cp "$SRC/cross/lib-src/emacsclient" "lib/arm64-v8a/libtool-emacsclient.so"

# The Yeah Mobile tool bar icons join the stock image set: the tool
# bar looks them up by name under etc/images of the data directory.
mkdir -p assets/etc/images/yeah
cp "$HERE"/branding/icons/yeah-*.png assets/etc/images/yeah/

# The icons ride the brand stage baked in: the port draws alpha as
# white inside the tool bar (the blank buttons of v0.51-v0.52), so a
# transparent icon is a defect the build refuses.  PNG colour types
# 0, 4 and 6 carry gray or alpha; 2 and 3 are opaque.
python3 - "$STAGE" <<'PYEOF' || exit 1
import pathlib, sys
stage = pathlib.Path(sys.argv[1])
bad = []
for pattern in ("assets/etc/images/yeah/*.png",
                "assets/yeah-mobile/yeah/icons/*.png"):
    for f in sorted(stage.glob(pattern)):
        head = f.read_bytes()[:26]
        if head[:8] != b"\x89PNG\r\n\x1a\n":
            bad.append(f"{f}: not a PNG")
            continue
        ctype = head[25]
        if ctype in (0, 4, 6):
            kind = {0: "gray", 4: "gray+alpha", 6: "rgba"}[ctype]
            bad.append(f"{f}: colour type {ctype} ({kind}) -- bake the brand stage in")
for line in bad:
    print(line, file=sys.stderr)
sys.exit(1 if bad else 0)
PYEOF

# The Android VFS reads /assets only through the directory tree the
# build-time tool wrote.  Copying icons into the staged assets after
# the Java build left that index stale, so the files rode in the APK
# yet stayed invisible to find-image.  Rebuild the index and keep it
# uncompressed: the loader expects to mmap the raw table.
rm -f assets/directory-tree
"$SRC/lib-src/asset-directory-tool" assets assets/directory-tree
# The splash names the Agent beside the build: the version rides in the
# header of the payload's yeah.el, and a payload without it cannot be
# built -- a splash that names the build but not the agent hides the
# one number a person compares against the parent's releases
# (the request of 2026-12-21).
AGENT_VER="$(sed -n 's/^;; Version: //p' "$PAYLOAD/yeah/yeah.el" | head -n1)"
if [ -z "$AGENT_VER" ]; then
  echo "ERROR: payload/yeah-mobile/yeah/yeah.el carries no ';; Version:' header" >&2
  echo "The splash would name the build but not the agent; refusing to stamp." >&2
  exit 1
fi
printf ';;; version.el --- the build and the agent stamps -*- lexical-binding: t; -*-\n(defconst yeah-mobile-version "%s" "Yeah Mobile release version.")\n(defconst yeah-agent-version "%s" "The version of the Yeah agent this payload carries.")\n(defconst yeah-mobile-built "%s" "The UTC date the build was made.")\n(provide (quote yeah-mobile-version))\n' \
  "$VER" "$AGENT_VER" "$(date -u +%F)" > assets/yeah-mobile/yeah/version.el
# The manifest answers the artifact, not the source: it is written
# from the staged files themselves (payload + stamped version + the
# CA bundle), so the phone verifies what it actually carries and a
# stale layer cannot pass for a fresh one.
( cd assets/yeah-mobile
  find . -type f ! -name MANIFEST.sha256 -print0 | sort -z \
    | xargs -0 sha256sum > MANIFEST.sha256 )
zip -qr "$OUT/yeah-mobile-$VER-arm64.apk" . -x resources.arsc -x assets/directory-tree && zip -q0 "$OUT/yeah-mobile-$VER-arm64.apk" resources.arsc assets/directory-tree >/dev/null
# -P 16: uncompressed .so pages align to 16 KB, the requirement of
# 16 KB-page devices (Android 15+); the 4 keeps resources.arsc at its
# stock alignment.  The libs ride compressed today (extractNativeLibs
# = true), so -P guards the road to extractNativeLibs=false.
# -P exists only in build-tools 35+; the old android-14 fallback (34)
# died here with a usage dump.  Refuse early, naming the road out.
# zipalign with no arguments prints its usage and exits 1; under
# `set -o pipefail' that exit poisons the pipeline and the check reads
# "no -P" even when the usage lists -P.  Let grep alone decide: swallow
# zipalign's usage exit so the pipeline carries grep's verdict.
if ! { "$BT/zipalign" 2>&1 || true; } | grep -q -- '-P'; then
  echo "ERROR: $BT/zipalign knows no -P (build-tools < 35)." >&2
  echo "Point YEAH_MOBILE_BUILD_TOOLS at build-tools 35.0.0+ or run inside 'nix develop'." >&2
  exit 1
fi
"$BT/zipalign" -f -P 16 4 "$OUT/yeah-mobile-$VER-arm64.apk" "$OUT/aligned.apk"
"$BT/apksigner" sign --ks "$KEYSTORE" --ks-pass "pass:$KEYPASS" --out "$OUT/yeah-mobile-$VER-arm64.apk" "$OUT/aligned.apk" >/dev/null
"$BT/apksigner" verify "$OUT/yeah-mobile-$VER-arm64.apk" >/dev/null
# The intermediate of the sign step does not answer any claim: leaving
# it in artifacts made the next run copy a dead APK around.
rm -f "$OUT/aligned.apk"

echo "== 4.7 apk assets: the artifact answers its sources =="
python3 "$HERE/scripts/check-apk-assets.py" "$OUT/yeah-mobile-$VER-arm64.apk"

echo "== 4.5 user paths: каждый основной путь тапается =="
# The checks read branding/ and tests/ from the project root, and the
# script already cd-ed into the stage: run them from $HERE.
( cd "$HERE" && emacs -Q --batch -L "$PAYLOAD/yeah" -L "$PAYLOAD/gptel" \
  -L "$PAYLOAD/compat" -L "$PAYLOAD/transient" -L "$PAYLOAD/nerd-icons" \
  -l "$HERE/tests/check-user-paths.el" )

echo "== 4.55 action icons: the semantic glyph is in the bundled font =="
( cd "$HERE" && emacs -Q --batch -L "$PAYLOAD/yeah" \
  -L "$PAYLOAD/nerd-icons" -l "$HERE/tests/check-actions.el" )

echo "== 4.56 journal: compact projection, cache and details =="
( cd "$HERE" && emacs -Q --batch -L "$PAYLOAD/yeah" \
  -L "$PAYLOAD/gptel" -L "$PAYLOAD/compat" -L "$PAYLOAD/transient" \
  -L "$PAYLOAD/nerd-icons" \
  -l "$HERE/tests/check-journal-performance.el" )

echo "== 4.6 chords: аккорды переживают русскую раскладку =="
( cd "$HERE" && emacs -Q --batch -L "$PAYLOAD/yeah" -l "$HERE/tests/check-chord-translation.el" )

echo "== 4.8 cspc: C-SPC принадлежит системной раскладке =="
( cd "$HERE" && emacs -Q --batch -L "$PAYLOAD/yeah" -l "$HERE/scripts/check-cspc-owner.el" )

echo "== 5. splash gate: каждая сборка несёт splash =="
python3 "$HERE/scripts/check-splash.py" "$OUT/yeah-mobile-$VER-arm64.apk" "$VER"

echo "== 5.5 boot preloader: dex несёт прелоадер загрузки =="
python3 "$HERE/scripts/check-boot-preloader.py" "$OUT/yeah-mobile-$VER-arm64.apk"

echo "== 5.6 generated init: bootstrap пишет читаемый init.el =="
python3 "$HERE/scripts/check-generated-init.py" --apk "$OUT/yeah-mobile-$VER-arm64.apk"

echo "== 5.7 install readiness: подпись, 16 KB, exported, versionCode =="
python3 "$HERE/scripts/check-install-readiness.py" "$OUT/yeah-mobile-$VER-arm64.apk"

echo "OK: $OUT/yeah-mobile-$VER-arm64.apk"
