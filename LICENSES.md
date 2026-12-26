# Third-party components of Yeah Mobile

The package is a distribution of GNU Emacs for Android plus a set of
free-software dependencies and the Yeah Mobile glue code.  Every
component is free software; the list below names the license of each
part and where its source comes from.  If you redistribute this package
(or a modified version), keep this list and the license texts together
with it.

| Component | License | Source |
|---|---|---|
| GNU Emacs 31.1 (android port) + Yeah Mobile patches | GPL-3.0-or-later | https://github.com/emacs-mirror/emacs (emacs-31.1) + `patches/` of this repository |
| yeah/*.el — the Yeah agent payload | Apache-2.0 | https://github.com/11111000000/yeah (LICENSE) |
| gptel | GPL-3.0-or-later | https://github.com/karthink/gptel |
| transient | GPL-3.0-or-later | https://github.com/magnars/transient (upstream: tarsius) |
| compat | GPL-3.0-or-later | https://github.com/emacs-mirror/compat |
| Fira Code, Fira Sans | SIL OFL 1.1 | https://github.com/tonsky/FiraCode, https://github.com/mozilla/Fira |
| JetBrains Mono, Inter | SIL OFL 1.1 | https://github.com/JetBrains/JetBrainsMono, https://github.com/rsms/inter |
| Noto Sans Symbols 2, Noto Sans Math | Apache 2.0 | https://github.com/notofonts/notofonts.github.io |
| Noto Emoji | SIL OFL 1.1 | https://github.com/google/fonts/tree/main/ofl/notoemoji |
| GnuTLS, libgmp, nettle, libtasn1, p11-kit (shared libraries) | LGPL-2.1-or-later / GPL / BSD | android-ported: https://sourceforge.net/projects/android-ports-for-gnu-emacs |
| libjpeg-turbo | IJG / BSD-3-clause | same android ports project |
| libpng | PNG Reference License | same android ports project |
| giflib | MIT (history file) | same android ports project |
| libxml2 | MIT | same android ports project |
| Yeah Mobile logo, icon, branding | © Petr Kosov, part of Yeah (Apache-2.0) | this repository |

Notes:

- The GnuTLS stack is linked *dynamically* (`libgnutls_emacs.so` and
  friends ship as separate `.so` files inside the APK), which keeps the
  LGPL obligations to: ship the license text and point to the sources —
  both satisfied by this repository.
- The fonts are unmodified, so the OFL font-renaming clause does not
  apply; their license texts are in `branding/fonts/OFL-*.txt`.
- busybox is *not* part of the package.  It is GPL-2.0-only, and its
  source tree is kept in `busybox-build/` for future work only.
- The signing key of the published APK is private (see
  `scripts/build-yeah-mobile.sh`); the development keystore of the
  Emacs port is not used by the published builds since v0.27.
