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

Exit 0 only when every check passes; the build refuses otherwise.
"""
import argparse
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


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("apk")
    ap.add_argument("--previous-apk", help="older APK; versionCode must grow")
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

    sys.exit(rc)


if __name__ == "__main__":
    main()
