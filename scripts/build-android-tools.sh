#!/usr/bin/env bash
# Cross-build of the phone tools for Yeah Mobile: zlib, git (local
# operations), openssl, openssh (ssh client) and curl (TLS) for
# aarch64 Android.  Everything lands in build/tools/bin, stripped,
# ready to ride inside the APK as lib/<abi> entries.
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
TOOLS="$HERE/build/tools"
SRC="$HERE/build/tools/src"
NDK="${YEAH_MOBILE_NDK:-$HOME/android-toolchain/android-ndk-r27c}"
API="${YEAH_MOBILE_API:-22}"
TC="$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin"
CC="$TC/aarch64-linux-android$API-clang"
CXX="$TC/aarch64-linux-android$API-clang++"
AR="$TC/llvm-ar"
RANLIB="$TC/llvm-ranlib"
STRIP="$TC/llvm-strip"
HOST="aarch64-linux-android"
# 16 KB page segments: Android 15+ devices with 16 KB kernels refuse
# a 4 KB-aligned ELF, and the v0.69 audit caught every tool at 4096
# while the Emacs core rode 16384.  Static archives (zlib, openssl)
# need nothing — the flag acts at the final link of each executable.
SOFLAGS="-Wl,-z,max-page-size=16384"
mkdir -p "$TOOLS/bin" "$TOOLS/lib" "$TOOLS/include" "$SRC"

fetch () { # fetch URL FILE
  [ -f "$SRC/$2" ] || { echo "tools: downloading $2"; curl -sLf "$1" -o "$SRC/$2"; }
}
unpack () { # unpack ARCHIVE SUBDIR
  [ -d "$SRC/$2" ] || { echo "tools: unpacking $2"; tar -xf "$SRC/$1" -C "$SRC"; [ -d "$SRC/$2" ] || mv "$SRC"/"${2%-*}"* "$SRC/$2"; }
}

# ---------------------------------------------------------------- zlib
ZLIB_V=1.3.1
fetch https://github.com/madler/zlib/releases/download/v$ZLIB_V/zlib-$ZLIB_V.tar.gz zlib-$ZLIB_V.tar.gz
unpack zlib-$ZLIB_V.tar.gz zlib-$ZLIB_V
if [ ! -f "$TOOLS/lib/libz.a" ]; then
  (cd "$SRC/zlib-$ZLIB_V" &&
   CHOST=$HOST ./configure --static --prefix="$TOOLS" >/dev/null &&
   make -j4 CC="$CC" AR="$AR" RANLIB="$RANLIB" >/dev/null &&
   make install >/dev/null)
  echo "tools: zlib built"
fi

# --------------------------------------------------------------- git
build_git () {
GIT_V=2.47.2
fetch https://www.kernel.org/pub/software/scm/git/git-$GIT_V.tar.xz git-$GIT_V.tar.xz
unpack git-$GIT_V.tar.xz git-$GIT_V
# The guard reads the https remote, not git: a checkout that built git
# without libcurl (before the network fix) holds a git and no
# git-remote-https, and a guard on git would never build the remote.
if [ ! -x "$TOOLS/bin/git-remote-https" ]; then
  # The NDK dropped the pthread_cancel declarations: bionic never
  # implemented real cancellation.  Git's async machinery only needs
  # the calls to exist and to say "nothing was cancelled" -- a compat
  # header fills the gap and rides the compile.
  cat > "$SRC/git-pthread-compat.h" <<'PH'
#ifndef GIT_PTHREAD_COMPAT_H
#define GIT_PTHREAD_COMPAT_H
#include <pthread.h>
#ifndef PTHREAD_CANCEL_DISABLE
#define PTHREAD_CANCEL_DISABLE 0
#endif
#ifndef PTHREAD_CANCEL_ENABLE
#define PTHREAD_CANCEL_ENABLE 1
#endif
#ifndef PTHREAD_CANCEL_DEFERRED
#define PTHREAD_CANCEL_DEFERRED 0
#endif
static inline int pthread_setcancelstate(int state, int *oldstate) {
  if (oldstate) *oldstate = 0;
  return 0;
}
static inline int pthread_setcanceltype(int type, int *oldtype) {
  if (oldtype) *oldtype = 0;
  return 0;
}
static inline int pthread_cancel(pthread_t thread) { return 0; }
#endif
PH
  (cd "$SRC/git-$GIT_V" &&
   make -j4 git git-remote-http PTHREAD_LIBS= CC="$CC" CFLAGS="-O2 -I$TOOLS/include -include $SRC/git-pthread-compat.h" \
     LDFLAGS="$SOFLAGS -L$TOOLS/lib" \
     ZLIB_PATH="$TOOLS/include" \
     CURL_CFLAGS="-I$TOOLS/include" \
    CURL_LDFLAGS="$SOFLAGS -L$TOOLS/lib -lcurl -lssl -lcrypto -lz" \
     NO_PERL=YesPlease NO_PYTHON=YesPlease NO_GETTEXT=YesPlease \
     NO_TCLTK=YesPlease NO_EXPAT=YesPlease \
     NO_OPENSSL=YesPlease HAVE_SYNC_FILE_RANGE= NEEDS_LIBRT= \
     NO_ICONV=YesPlease NO_INSTALL_HARDLINKS=YesPlease \
     NO_POSIX_SPAWN=YesPlease NO_REGEX=YesPlease \
     uname_S=Linux uname_M=aarch64 \
     2>&1 | tail -20
   test -x git &&
   "$STRIP" git &&
   cp git "$TOOLS/bin/git" &&
   test -x git-remote-http &&
   "$STRIP" git-remote-http &&
   cp git-remote-http "$TOOLS/bin/git-remote-http" &&
   cp git-remote-http "$TOOLS/bin/git-remote-https" &&
   echo "tools: git built with https")
fi
}

# ------------------------------------------------------------ openssl
OSSL_V=3.3.2
fetch https://github.com/openssl/openssl/releases/download/openssl-$OSSL_V/openssl-$OSSL_V.tar.gz openssl-$OSSL_V.tar.gz
unpack openssl-$OSSL_V.tar.gz openssl-$OSSL_V
if [ ! -f "$TOOLS/lib/libcrypto.a" ]; then
  (cd "$SRC/openssl-$OSSL_V" &&
   ANDROID_NDK_ROOT="$NDK" PATH="$TC:$PATH" \
   ./Configure android-arm64 no-shared no-tests no-docs no-apps \
     --prefix="$TOOLS" -D__ANDROID_API__=$API >/dev/null &&
   PATH="$TC:$PATH" make -j4 build_sw 2>&1 | tail -5 &&
   PATH="$TC:$PATH" make install_sw >/dev/null)
  echo "tools: openssl built"
fi

# ------------------------------------------------------------ openssh
SSH_V=10.0p1
fetch https://cdn.openbsd.org/pub/OpenBSD/OpenSSH/portable/openssh-$SSH_V.tar.gz openssh-$SSH_V.tar.gz
unpack openssh-$SSH_V.tar.gz openssh-$SSH_V
# bionic declares mblen in stdlib.h at every API level while the symbol
# appears only at API 26: the compat macro of openssh shadows the
# declaration, and every file that includes the header stops compiling.
# On Android the declaration stands; the one caller of mblen is sftp,
# which the phone does not ship.
sed -i 's/^#ifndef HAVE_MBLEN$/#if !defined(HAVE_MBLEN) \&\& !defined(__ANDROID__)/' \
  "$SRC/openssh-$SSH_V/openbsd-compat/openbsd-compat.h"
# The password walk of xcrypt.c calls setpwent, getpwent and endpwent,
# which bionic gains at API 26; the tools are built for API 22.  The walk
# only picks a salt for crypt(), a road ssh, scp and ssh-keygen never
# take: below API 26 it answers the traditional salt.
if ! grep -q '__ANDROID_API__ < 26' "$SRC/openssh-$SSH_V/openbsd-compat/xcrypt.c"; then
python3 - "$SRC/openssh-$SSH_V/openbsd-compat/xcrypt.c" <<'PYX'
import sys
path = sys.argv[1]; src = open(path).read()
head = "static const char *\npick_salt(void)\n{"
tail = "\tendpwent();\n\treturn salt;\n}\n"
assert src.count(head) == 1 and src.count(tail) == 1
stub = ("#if defined(__ANDROID__) && __ANDROID_API__ < 26\n"
        "static const char *\npick_salt(void)\n{\n"
        "\tstatic char salt[] = \"xx\";\n\treturn salt;\n}\n"
        "#else\n")
src = src.replace(head, stub + head, 1).replace(tail, tail + "#endif\n", 1)
open(path, "w").write(src)
PYX
fi
# explicit_bzero.c takes the address of bzero; bionic's bzero is a
# function-like macro over an inline function, and a macro has no
# address.  On Android the address is a wrapper around the inline.
if ! grep -q ssh_bzero_android "$SRC/openssh-$SSH_V/openbsd-compat/explicit_bzero.c"; then
python3 - "$SRC/openssh-$SSH_V/openbsd-compat/explicit_bzero.c" <<'PYZ'
import sys
path = sys.argv[1]; src = open(path).read()
old = "static void (* volatile ssh_bzero)(void *, size_t) = bzero;\n"
assert src.count(old) == 1
new = ("#if defined(__ANDROID__)\n"
       "static void\n"
       "ssh_bzero_android(void *p, size_t n)\n"
       "{\n"
       "\tbzero(p, n);\n"
       "}\n"
       "static void (* volatile ssh_bzero)(void *, size_t) = ssh_bzero_android;\n"
       "#else\n" + old + "#endif\n")
open(path, "w").write(src.replace(old, new, 1))
PYZ
fi
# getrrsetbyname.c is openssh's own RRset lookup over the internals of
# BIND's resolver, which bionic does not expose.  A stub answers in its
# place: the lookup fails, and ssh never calls it here, so DNS host-key
# records (SSHFP) are not verified on the phone.
cat > "$SRC/openssh-$SSH_V/openbsd-compat/getrrsetbyname-android.c" <<'STUB'
/* Android: no resolver internals for openssh's RRset lookup. */
#include "includes.h"
#include "getrrsetbyname.h"

int
getrrsetbyname(const char *hostname, unsigned int rdclass, unsigned int rdtype,
    unsigned int flags, struct rrsetinfo **res)
{
	return ERRSET_FAIL;
}

void
freerrset(struct rrsetinfo *rrset)
{
	/* nothing is ever allocated: nothing to free */
}
STUB
# The guard reads the installed tool, not the source tree: a checkout
# that built ssh for the host (no cross compiler) holds an executable
# named ssh and would keep the x86-64 binary forever.
if [ ! -x "$TOOLS/bin/ssh" ] || ! file "$TOOLS/bin/ssh" | grep -q "ARM aarch64"; then
  # The configure of openssh cannot test attribute keywords when it cross
# compiles, answers no for __sentinel__, and its defines.h then makes the
# keyword an empty macro; bionic uses the attribute in unistd.h.  clang
# carries the attribute: the cflags say so.
# bionic implements bcopy and bzero as inline functions behind macros,
# without a symbol in libc: the link test of configure answers no, and
# the compat copies of openssh then collide with the macros.  The two
# answers are given to configure by hand; the functions are there.
# bionic declares getifaddrs and freeifaddrs from API 24 and the tools are
# built for API 22: the header is answered absent, and openssh keeps its
# own road for a platform without it (Match localnetwork refuses by name).
# a tree configured for another host keeps its objects: clean it first
  (cd "$SRC/openssh-$SSH_V" && make distclean >/dev/null 2>&1) || true
  (cd "$SRC/openssh-$SSH_V" &&
   CC="$CC" AR="$AR" ./configure --host=$HOST --prefix="$TOOLS" \
     --with-cflags="-I$TOOLS/include -DHAVE_ATTRIBUTE__SENTINEL__=1" \
     --with-ldflags="$SOFLAGS -L$TOOLS/lib" \
     --with-ssl-dir="$TOOLS" \
     --with-zlib="$TOOLS" \
     --without-pam --without-libedit --without-openssl-header-check \
     --disable-strip \
     ac_cv_func_bcopy=yes ac_cv_func_bzero=yes \
     ac_cv_header_ifaddrs_h=no >/dev/null &&
   # The stub takes the place of the RRset lookup openssh wrote for
   # BIND's resolver: ssh links dns.o, which calls the lookup, and calls
   # it itself only under HAVE_GETRRSETBYNAME, a name configure leaves
   # undefined here.
   sed -i 's/^\([[:space:]]*\)getrrsetbyname\.o[[:space:]]*\\$/\1getrrsetbyname-android.o \\/' openbsd-compat/Makefile &&
   make -j4 ssh scp ssh-keygen >/dev/null)
  for b in ssh scp ssh-keygen; do "$STRIP" "$SRC/openssh-$SSH_V/$b"; cp "$SRC/openssh-$SSH_V/$b" "$TOOLS/bin/"; done
  echo "tools: openssh built"
fi

# --------------------------------------------------------------- curl
CURL_V=8.13.0
fetch https://curl.se/download/curl-$CURL_V.tar.xz curl-$CURL_V.tar.xz
unpack curl-$CURL_V.tar.xz curl-$CURL_V
# The guard reads the installed curl: a dynamic curl names libcurl.so,
# a library the APK does not carry, and must be built again as static.
# The headers count too: git reads include/curl through CURL_CFLAGS, so a
# curl that was copied without its install is not a finished tool.
if [ ! -x "$TOOLS/bin/curl" ] || grep -qa "libcurl.so" "$TOOLS/bin/curl" \
   || [ ! -f "$TOOLS/include/curl/curl.h" ]; then
  # a tree with shared objects keeps them: clean it before the static build
  (cd "$SRC/curl-$CURL_V" && make distclean >/dev/null 2>&1) || true
  (cd "$SRC/curl-$CURL_V" &&
   CC="$CC" AR="$AR" RANLIB="$RANLIB" \
   CFLAGS="-O2 -I$TOOLS/include" LDFLAGS="$SOFLAGS -L$TOOLS/lib" \
   ./configure --host=$HOST --prefix="$TOOLS" \
     --with-openssl="$TOOLS" \
     --with-ca-bundle=/data/data/org.yeah.mobile/files/.emacs.d/yeah-mobile/lib/etc/cacert.pem \
     --without-libpsl --without-libidn2 --without-brotli --without-zstd \
     --disable-shared --enable-static \
     --disable-ldap --disable-ldaps --disable-manual \
     --disable-dependency-tracking
   make -j4 >/dev/null && make install >/dev/null)
  # make install puts the headers under include/curl and libcurl.a under
  # lib: the build of git reads both through CURL_CFLAGS and CURL_LDFLAGS.
  # a static-only build puts the real binary in src/ -- no libtool
  # wrapper and no .libs directory; a shared build leaves it in
  # src/.libs/.
  CURL_BIN="$SRC/curl-$CURL_V/src/curl"
  [ -x "$CURL_BIN" ] || CURL_BIN="$SRC/curl-$CURL_V/src/.libs/curl"
  test -x "$CURL_BIN" || exit 1
  "$STRIP" "$CURL_BIN"
  cp "$CURL_BIN" "$TOOLS/bin/curl"
   echo "tools: curl built"
fi

# the https remote of git needs the libcurl and the curl-config of the
# section above: the build of git runs last, and it links against the
# static libcurl this script just installed into the tools.
build_git

echo "tools bin:"
ls -la "$TOOLS/bin"
