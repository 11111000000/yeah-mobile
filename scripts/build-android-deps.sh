#!/usr/bin/env bash
# Android dependencies of Emacs, upstream ports for the ndk-build
# system of the port: TLS, text shaping and image libraries.
# Source: https://sourceforge.net/projects/android-ports-for-gnu-emacs
# The INSTALL of the port prescribes unpacking these archives and
# naming the directories on --with-ndk-path; never build them apart.
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$HERE/build/deps"
# Resolve through the symlink a worktree build uses to share this
# state with the main checkout: find does not follow a symlink given
# as its starting point, and an empty ndk-path.txt leaves configure
# without gnutls (the worktree build of 2026-12-21 died exactly
# there).
DEPS="$(cd "$HERE/build/deps" && pwd -P)"
SF="https://downloads.sourceforge.net/project/android-ports-for-gnu-emacs"
FILES=(
  gmp-6.2.1-emacs.tgz
  nettle-3.8-emacs.tar.gz
  libtasn1-4.19.0-emacs.tar.gz
  p11-kit-0.24.1-emacs.tar.gz
  gnutls-3.8.5-emacs.tar.gz
  harfbuzz-7.1.0-emacs.tar.gz
  giflib-5.2.1-emacs.tar.gz
  libjpeg-turbo-3.0.2-emacs.tar.gz
  libpng-1.6.41-emacs.tar.gz
  libxml2-2.12.4-emacs.tar.gz
)

mkdir -p "$DEPS/dl"
for f in "${FILES[@]}"; do
  if [ ! -f "$DEPS/dl/$f" ]; then
    echo "deps: downloading $f"
    curl -sLf "$SF/$f" -o "$DEPS/dl/$f"
  fi
  tar -xzf "$DEPS/dl/$f" -C "$DEPS"
done

find "$DEPS" -mindepth 1 -maxdepth 1 -type d ! -name dl -printf '%p ' \
  > "$DEPS/ndk-path.txt"
echo
echo "ndk-path:"
cat "$DEPS/ndk-path.txt"
