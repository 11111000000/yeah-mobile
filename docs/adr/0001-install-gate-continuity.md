# ADR 0001 — the release gate enforces install continuity

Date: 2026-12-29
Status: accepted

## Context

v0.70 shipped signed with a new key. Every phone that carried v0.69
or older refused the update with a signature mismatch, and the release
pipeline had no check that could see it coming: nothing compared the
new APK's signing certificate with the previous release's, and nothing
checked the zip-layout rules the Android installer enforces (a
compressed `resources.arsc` is refused on Android 11+, a missing ABI
answers no phone, zip64 is unreadable by the installer). The v0.69
Android 17 refusal looked identical for «the key changed» and «the
download broke»; only a certificate fingerprint tells them apart.

## Decision

1. `scripts/check-install-readiness.py` is the gate. It reads the v2
   signer certificate out of the APK Signing Block (no java needed),
   and checks: v2+v3 signatures, the certificate fingerprint,
   `lib/arm64-v8a` presence, a stored 4-byte-aligned `resources.arsc`,
   no zip64, `extractNativeLibs` agreement with how the libs ride,
   minSdk/targetSdk, exported components, 16 KB lib alignment, and a
   positive versionCode.
2. With `--previous-apk` the gate also demands continuity: the
   versionCode strictly grows and the signing certificate stays the
   same. A different certificate is refused unless
   `--allow-cert-rotation` names a deliberate rotation.
3. `scripts/publish-release.sh` runs the gate against
   `scripts/current.apk` (the previous release) before anything is
   tagged or uploaded. `YEAH_MOBILE_CERT_ROTATION=1` is the only road
   to a rotation, and it writes an uninstall-first warning into the
   release notes.
4. A rotation is never silent: the notes, the site and the changelog
   say that every installed phone must uninstall first.

## Consequences

- An APK that would orphan the installed base cannot be published by
  accident; the refusal names the exact check that bit.
- The anchor `scripts/current.apk` and the splash claim's version in
  `spec.json` move together after each release.
- A deliberate rotation costs every installed phone an uninstall; the
  flag makes that cost a decision, not a surprise.
- The negative control (`scripts/break-install-readiness-control.py`)
  proves the gate bites: four mutations must each be refused and the
  intact APK must stay green.