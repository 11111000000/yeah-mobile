#!/usr/bin/env python3
"""Install-readiness gate for a yeah-mobile APK.

Verifies the properties Android 12-17 needs at install time and the
16 KB page alignment Android 15+ needs at run time.  Everything reads
the APK itself: no build tools, no aapt, no apksigner on the PATH.

Checks (each printed as PASS or FAIL):
  sig-v2/sig-v3     the APK Signing Block carries the scheme
  elf-align         every lib/*.so PT_LOAD p_align >= 16384 (64-bit;
                    4096 would fail to load on a 16 KB-page device)
  manifest-exported every component with an intent-filter carries an
                    explicit android:exported (Android 12+ install rule)
  manifest-sdk      minSdkVersion and targetSdkVersion are declared
  version-code      versionCode is a positive integer (with
                    --previous-apk: strictly greater than the previous)
  cert              the v2 signer certificate reads out as a SHA-256
                    fingerprint (with --previous-apk: unchanged, unless
                    --allow-cert-rotation names a deliberate rotation)
  abi               lib/arm64-v8a entries exist
  arsc              resources.arsc is stored (uncompressed) and its
                    data is 4-byte aligned (Android 11+ install rule)
  zip64             no zip64 extra fields / EOCD64 (installer refuses)
  native-libs       extractNativeLibs=false demands stored, 16 KB
                    zip-aligned libs; true extracts at install

Exit 0 only when every check passes; the build refuses otherwise.
"""
import argparse
import hashlib
import struct
import sys
import zipfile


def fail(msg):
    print(f"FAIL: {msg}")
    return 1


def ok(msg):
    print(f"PASS: {msg}")
    return 0


def signing_block(data, cd_off):
    magic = data[cd_off - 16:cd_off]
    if magic != b"APK Sig Block 42":
        return {}
    size = struct.unpack_from("<Q", data, cd_off - 24)[0]
    start = cd_off - size - 8
    pos, end = start + 8, cd_off - 24
    ids = {0x7109871A: "v2", 0xF05368C0: "v3", 0x1B93AD61: "v3.1"}
    blocks = {}
    while pos < end:
        (ln,) = struct.unpack_from("<Q", data, pos)
        pos += 8
        (bid,) = struct.unpack_from("<I", data, pos)
        pos += 4
        blocks[ids.get(bid, hex(bid))] = ln - 4
        pos += ln - 4
    return blocks


def string_pool(buf):
    pos = 8
    _, hsize, _ = struct.unpack_from("<HHI", buf, pos)
    scount, _, flags, sstart, _ = struct.unpack_from("<IIIII", buf, pos + 8)
    offs = struct.unpack_from("<%dI" % scount, buf, pos + 28)
    utf8 = bool(flags & 0x100)
    base = pos + sstart
    out = []

    def l8(b, p):
        x = b[p]
        if x & 0x80:
            return ((x & 0x7F) << 8) | b[p + 1], p + 2
        return x, p + 1

    def l16(b, p):
        v = struct.unpack_from("<H", b, p)[0]
        p += 2
        if v & 0x8000:
            v2 = struct.unpack_from("<H", b, p)[0]
            p += 2
            v = ((v & 0x7FFF) << 16) | v2
        return v, p

    for o in offs:
        p = base + o
        if utf8:
            _, p = l8(buf, p)
            n, p = l8(buf, p)
            out.append(buf[p:p + n].decode("utf-8", "replace"))
        else:
            n, p = l16(buf, p)
            out.append(buf[p:p + n * 2].decode("utf-16-le", "replace"))
    return out


def manifest_elements(d, pool):
    elements = []
    pos = 8
    while pos < len(d) - 8:
        ctype, hsize, csize = struct.unpack_from("<HHI", d, pos)
        if csize == 0:
            break
        if ctype == 0x0102:
            _, name = struct.unpack_from("<II", d, pos + 16)
            astart, asize, acount = struct.unpack_from("<HHH", d, pos + 24)
            attrs = {}
            a = pos + 16 + astart
            for _ in range(acount):
                _, ani, _ = struct.unpack_from("<III", d, a)
                _, _, dtype, _ = struct.unpack_from("<HBBi", d, a + 12)
                vdata = struct.unpack_from("<I", d, a + 16)[0]
                key = pool[ani] if ani < len(pool) else str(ani)
                if dtype == 0x03:
                    attrs[key] = pool[vdata] if vdata < len(pool) else vdata
                elif dtype == 0x12:
                    attrs[key] = bool(vdata)
                else:
                    attrs[key] = vdata
                a += asize or 20
            elements.append((pool[name] if name < len(pool) else str(name), attrs))
        pos += csize
    return elements


def elf_aligns(b):
    if b[:4] != b"\x7fELF" or b[4] != 2:
        return None
    phoff = struct.unpack_from("<Q", b, 0x20)[0]
    phes = struct.unpack_from("<H", b, 0x36)[0]
    phn = struct.unpack_from("<H", b, 0x38)[0]
    al = []
    for i in range(phn):
        off = phoff + i * phes
        if struct.unpack_from("<I", b, off)[0] == 1:  # PT_LOAD
            al.append(struct.unpack_from("<Q", b, off + 48)[0])
    return al


def manifest_facts(z):
    d = z.read("AndroidManifest.xml")
    pool = string_pool(d)
    elements = manifest_elements(d, pool)
    manifest = next((a for n, a in elements if n == "manifest"), {})
    uses_sdk = next((a for n, a in elements if n == "uses-sdk"), {})
    comps, cur = [], None
    for n, a in elements:
        if n in ("activity", "activity-alias", "service", "receiver", "provider"):
            cur = {"kind": n, "name": a.get("name", "?"),
                   "exported": a.get("exported"), "filter": False}
            comps.append(cur)
        elif n == "intent-filter" and cur is not None:
            cur["filter"] = True
    return manifest, uses_sdk, comps


def read_vc(path):
    with zipfile.ZipFile(path) as z:
        manifest, _, _ = manifest_facts(z)
        return manifest.get("versionCode")


def _seq(buf, pos):
    """One length-prefixed block of the v2 signing scheme."""
    (ln,) = struct.unpack_from("<I", buf, pos)
    return buf[pos + 4:pos + 4 + ln], pos + 4 + ln


def cert_fingerprint(data):
    """SHA-256 of the first signer certificate in the v2 block.

    The v2 block value is a length-prefixed sequence of signers; each
    signer starts with its signed-data, which starts with the digests
    sequence and then the certificates sequence.  The fingerprint is
    the one apksigner --print-certs names, read here without java.
    """
    eocd = data.rfind(b"PK\x05\x06")
    cd_off = struct.unpack_from("<I", data, eocd + 16)[0]
    if data[cd_off - 16:cd_off] != b"APK Sig Block 42":
        return None
    size = struct.unpack_from("<Q", data, cd_off - 24)[0]
    pos, end = cd_off - size - 8 + 8, cd_off - 24
    while pos < end:
        (ln,) = struct.unpack_from("<Q", data, pos)
        pos += 8
        (bid,) = struct.unpack_from("<I", data, pos)
        val = data[pos + 4:pos + ln]
        pos += ln
        if bid != 0x7109871A:  # v2 only; v3 repeats the same cert
            continue
        signers, _ = _seq(val, 0)
        signer, _ = _seq(signers, 0)
        signed_data, _ = _seq(signer, 0)
        _digests, p = _seq(signed_data, 0)
        certs, _ = _seq(signed_data, p)
        cert, _ = _seq(certs, 0)
        return hashlib.sha256(cert).hexdigest()
    return None


def previous_cert(path):
    with open(path, "rb") as f:
        return cert_fingerprint(f.read())


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("apk")
    ap.add_argument("--previous-apk",
                    help="older APK; versionCode must grow and the "
                         "signing certificate must stay the same")
    ap.add_argument("--allow-cert-rotation", action="store_true",
                    help="accept a different signing certificate than "
                         "--previous-apk (a deliberate rotation only)")
    args = ap.parse_args()

    data = open(args.apk, "rb").read()
    rc = 0
    with zipfile.ZipFile(args.apk) as z:
        # --- signing block
        eocd = data.rfind(b"PK\x05\x06")
        cd_off = struct.unpack_from("<I", data, eocd + 16)[0]
        sig = signing_block(data, cd_off)
        for scheme in ("v2", "v3"):
            if scheme in sig:
                rc |= ok(f"signing {scheme} present ({sig[scheme]} bytes)")
            else:
                rc |= fail(f"signing {scheme} missing from the APK Signing Block")

        # --- the certificate the phones already trust
        fp = cert_fingerprint(data)
        if fp:
            rc |= ok(f"signing cert sha256={fp}")
        else:
            rc |= fail("no signer certificate found in the v2 signing block")

        # --- zip layout the Android installer reads
        names = z.namelist()
        if any(n.startswith("lib/arm64-v8a/") for n in names):
            rc |= ok("lib/arm64-v8a present (the ABI this distribution ships)")
        else:
            rc |= fail("no lib/arm64-v8a entries — the APK answers no arm64 phone")
        arsc = z.getinfo("resources.arsc") if "resources.arsc" in names else None
        if arsc is None:
            rc |= fail("resources.arsc missing from the APK")
        elif arsc.compress_type != zipfile.ZIP_STORED:
            rc |= fail("resources.arsc is compressed — Android 11+ refuses "
                       "a compressed resources.arsc at install")
        else:
            # the local header precedes the name+extra fields
            (nlen, xlen) = struct.unpack_from("<HH", data, arsc.header_offset + 26)
            doff = arsc.header_offset + 30 + nlen + xlen
            if doff % 4 == 0:
                rc |= ok("resources.arsc stored and 4-byte aligned")
            else:
                rc |= fail(f"resources.arsc data at offset {doff} is not 4-byte aligned")
        def zip64_extra(extra):
            p = 0
            while p + 4 <= len(extra):
                hid, hsz = struct.unpack_from("<HH", extra, p)
                if hid == 0x0001:
                    return True
                p += 4 + hsz
            return False
        if any(zip64_extra(i.extra) for i in z.infolist()) \
           or b"PK\x06\x06" in data[-1024:]:
            rc |= fail("zip64 entries — the Android installer reads no zip64")
        else:
            rc |= ok("no zip64 entries")

        # --- ELF alignment of every 64-bit native library
        bad = []
        checked = 0
        for name in z.namelist():
            if not (name.startswith("lib/") and name.endswith(".so")):
                continue
            b = z.read(name)
            al = elf_aligns(b)
            if al is None:
                continue
            checked += 1
            if max(al) < 16384:
                bad.append(f"{name} p_align={max(al)}")
        if checked == 0:
            rc |= fail("no 64-bit ELF libraries found in lib/")
        elif bad:
            rc |= fail(f"{len(bad)}/{checked} libraries under 16 KB pages: "
                       + ", ".join(bad))
        else:
            rc |= ok(f"all {checked} native libraries aligned to 16 KB")

        # --- manifest
        manifest, uses_sdk, comps = manifest_facts(z)
        no_export = [f"{c['kind']}:{c['name']}" for c in comps
                     if c["filter"] and c["exported"] is None]
        if no_export:
            rc |= fail("android:exported missing on " + ", ".join(no_export))
        else:
            rc |= ok(f"all {len(comps)} components carry android:exported")
        # --- extractNativeLibs agrees with how the libs ride.  false
        # means the loader maps the libs straight from the APK: every
        # lib must then be stored and 16 KB-aligned inside the zip.
        mdata = z.read("AndroidManifest.xml")
        app = next((a for n, a in manifest_elements(mdata, string_pool(mdata))
                    if n == "application"), {})
        enl = app.get("extractNativeLibs", True)
        libs = [i for i in z.infolist()
                if i.filename.startswith("lib/") and i.filename.endswith(".so")]
        if enl is False:
            problems = []
            for i in libs:
                if i.compress_type != zipfile.ZIP_STORED:
                    problems.append(f"{i.filename} compressed")
                    continue
                (nlen, xlen) = struct.unpack_from("<HH", data, i.header_offset + 26)
                doff = i.header_offset + 30 + nlen + xlen
                if doff % 16384 != 0:
                    problems.append(f"{i.filename}@{doff}")
            if problems:
                rc |= fail("extractNativeLibs=false requires stored, 16 KB-aligned "
                           "libs: " + ", ".join(problems[:4]))
            else:
                rc |= ok(f"extractNativeLibs=false, {len(libs)} libs stored and "
                         "page-aligned in the zip")
        else:
            rc |= ok("extractNativeLibs=true (libs extracted at install)")

        if "minSdkVersion" in uses_sdk and "targetSdkVersion" in uses_sdk:
            rc |= ok(f"minSdk={uses_sdk['minSdkVersion']} "
                     f"targetSdk={uses_sdk['targetSdkVersion']}")
        else:
            rc |= fail("uses-sdk lacks minSdkVersion or targetSdkVersion")

        # --- versionCode
        vc = manifest.get("versionCode")
        if isinstance(vc, int) and vc > 0:
            rc |= ok(f"versionCode={vc}")
        else:
            rc |= fail(f"versionCode={vc!r} is not a positive integer")

    if args.previous_apk:
        prev = read_vc(args.previous_apk)
        if isinstance(vc, int) and isinstance(prev, int) and vc > prev:
            rc |= ok(f"versionCode {vc} > previous {prev}")
        else:
            rc |= fail(f"versionCode {vc!r} must exceed previous {prev!r}")
        prev_fp = previous_cert(args.previous_apk)
        if fp and prev_fp and fp == prev_fp:
            rc |= ok("signing certificate unchanged — installed phones can update")
        elif args.allow_cert_rotation:
            rc |= ok(f"certificate rotation accepted explicitly "
                     f"({prev_fp} -> {fp})")
        else:
            rc |= fail(f"signing certificate changed ({prev_fp} -> {fp}): "
                       "every installed phone would refuse the update "
                       "(signature mismatch).  A deliberate rotation needs "
                       "--allow-cert-rotation and an uninstall-first notice.")

    sys.exit(rc)


if __name__ == "__main__":
    main()
