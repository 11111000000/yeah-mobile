#!/usr/bin/env python3
"""Negative control for check-install-readiness.py.

Proves the gate bites: each mutation of the intact release APK must
turn the gate red, and the intact APK must stay green.  Mutations:

  arsc-compressed   resources.arsc deflated (Android 11+ refuses)
  no-arm64          lib/arm64-v8a entries dropped (no ABI for the phone)
  same-previous     the APK as its own --previous-apk (versionCode)
  rotated-cert      one byte of the v2 signer certificate flipped,
                    used as --previous-apk (continuity must refuse)

Exit 0 only when every mutation is refused and the intact APK passes.
Usage: python3 scripts/break-install-readiness-control.py [apk]
"""
import importlib.util
import pathlib
import subprocess
import sys
import tempfile
import zipfile

HERE = pathlib.Path(__file__).resolve().parent.parent
GATE = HERE / "scripts" / "check-install-readiness.py"


def load_gate_module():
    spec = importlib.util.spec_from_file_location("gate", GATE)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def run_gate(apk, *extra):
    p = subprocess.run([sys.executable, str(GATE), str(apk), *extra],
                       capture_output=True, text=True)
    return p.returncode, p.stdout + p.stderr


def rewrite(src, dst, transform):
    with zipfile.ZipFile(src) as zin, zipfile.ZipFile(dst, "w") as zout:
        for info in zin.infolist():
            data = zin.read(info.filename)
            keep, comp = transform(info, data)
            if not keep:
                continue
            ni = zipfile.ZipInfo(info.filename, date_time=info.date_time)
            ni.compress_type = comp if comp is not None else info.compress_type
            ni.external_attr = info.external_attr
            zout.writestr(ni, data)


def cert_offset(data, gate):
    """Offset of the first v2 signer certificate inside the APK."""
    import struct
    eocd = data.rfind(b"PK\x05\x06")
    cd_off = struct.unpack_from("<I", data, eocd + 16)[0]
    size = struct.unpack_from("<Q", data, cd_off - 24)[0]
    pos, end = cd_off - size - 8 + 8, cd_off - 24
    while pos < end:
        (ln,) = struct.unpack_from("<Q", data, pos)
        pos += 8
        (bid,) = struct.unpack_from("<I", data, pos)
        val_start = pos + 4
        val = data[val_start:pos + ln]
        pos += ln
        if bid != 0x7109871A:
            continue
        p = 0

        def seq(buf, p):
            (n,) = struct.unpack_from("<I", buf, p)
            return p + 4, p + 4 + n
        s, _ = seq(val, p)          # signers sequence value
        s, _ = seq(val, s)          # first signer value
        s, _ = seq(val, s)          # signed-data value
        _, s = seq(val, s)          # skip digests
        s, _ = seq(val, s)          # certificates sequence value
        s, _ = seq(val, s)          # first certificate value
        return val_start + s
    raise SystemExit("no v2 certificate found")


def main():
    apk = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else None
    if apk is None:
        for cand in (HERE / "scripts" / "current.apk",
                     HERE / "artifacts" / "yeah-mobile-v0.71-arm64.apk"):
            if cand.exists():
                apk = cand
                break
    if apk is None or not apk.exists():
        print("break-install-readiness-control: no APK to bite")
        return 2
    gate = load_gate_module()
    rc, out = run_gate(apk)
    if rc != 0:
        print("FAIL: the intact APK does not pass the gate:\n" + out)
        return 1
    print(f"intact {apk.name}: gate green")

    failures = 0
    with tempfile.TemporaryDirectory() as td:
        td = pathlib.Path(td)

        # 1. compressed resources.arsc
        m = td / "arsc-compressed.apk"
        rewrite(apk, m, lambda i, d: (
            True, zipfile.ZIP_DEFLATED if i.filename == "resources.arsc" else None))
        rc, out = run_gate(m)
        # The bite must come from the check under test, not from any
        # refusal: a zip rewrite strips the APK Signing Block, so the
        # signature checks refuse every rewritten APK, and a loose
        # substring test would mask a disabled check (measured
        # 2026-12-29: the sed control bit nothing while the gate still
        # answered «every mutation refused»).
        if rc != 0 and "FAIL: resources.arsc is compressed" in out:
            print("bite: compressed resources.arsc refused")
        else:
            print("FAIL: compressed resources.arsc not refused")
            failures += 1

        # 2. no arm64 libraries
        m = td / "no-arm64.apk"
        rewrite(apk, m, lambda i, d: (
            not i.filename.startswith("lib/arm64-v8a/"), None))
        rc, out = run_gate(m)
        if rc != 0 and "FAIL: no lib/arm64-v8a" in out:
            print("bite: missing lib/arm64-v8a refused")
        else:
            print("FAIL: missing lib/arm64-v8a not refused")
            failures += 1

        # 3. the APK as its own previous: versionCode cannot grow
        rc, out = run_gate(apk, "--previous-apk", str(apk))
        if rc != 0 and "must exceed previous" in out:
            print("bite: same versionCode as previous refused")
        else:
            print("FAIL: same versionCode as previous not refused")
            failures += 1

        # 4. one byte of the signer certificate flipped in a copy used
        # as --previous-apk: the continuity check must refuse it, and
        # --allow-cert-rotation must excuse the certificate (the
        # versionCode bite of mutation 3 still holds — the copy carries
        # the same code — so the acceptance is read from the verdict
        # lines, not the exit code).  The candidate APK stays intact.
        data = bytearray(apk.read_bytes())
        off = cert_offset(bytes(data), gate)
        fp_before = gate.cert_fingerprint(bytes(data))
        data[off + 64] ^= 0x01
        m = td / "rotated-cert.apk"
        m.write_bytes(bytes(data))
        if gate.cert_fingerprint(bytes(data)) == fp_before:
            print("FAIL: the flip left the parsed certificate unchanged — "
                  "cert_offset is out of step with the gate parser")
            failures += 1
        rc, out = run_gate(apk, "--previous-apk", str(m))
        if rc != 0 and "FAIL: signing certificate changed" in out:
            print("bite: a rotated signing certificate refused")
        else:
            print("FAIL: a rotated signing certificate not refused")
            failures += 1
        rc, out = run_gate(apk, "--previous-apk", str(m),
                           "--allow-cert-rotation")
        if "certificate rotation accepted explicitly" in out \
           and "certificate changed" not in out:
            print("bite: --allow-cert-rotation excuses the named rotation")
        else:
            print("FAIL: --allow-cert-rotation refused a named rotation:\n" + out)
            failures += 1

    if failures:
        print(f"break-install-readiness-control: {failures} mutation(s) escaped")
        return 1
    print("break-install-readiness-control: every mutation refused, intact green")
    return 0


if __name__ == "__main__":
    sys.exit(main())
