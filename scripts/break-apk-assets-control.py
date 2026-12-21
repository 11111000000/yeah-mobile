#!/usr/bin/env python3
"""Negative control for the artifact gate.

Rewrites the given APK in place with one byte dropped from one
elisp asset -- the exact shape of the v0.47 defect, where the staged
yeah-product.el lost one closing parenthesis and every start of the
phone answered «End of file during parsing».  Run against a packaged
build and check-apk-assets.py must fail: the byte comparison with
the repository, the manifest hash and the elisp parse gate all have
to bite.  Restore with git checkout of the artifact (the real tree
is never committed in a broken state: the mutated copy lives in
mathc's isolated run).
"""
import sys
import zipfile


def main():
    if len(sys.argv) < 2:
        sys.exit("usage: break-apk-assets-control.py APK [ASSET]")
    apk = sys.argv[1]
    target = sys.argv[2] if len(sys.argv) > 2 else \
        "assets/yeah-mobile/yeah/yeah-product.el"
    with zipfile.ZipFile(apk) as z:
        items = []
        for info in z.infolist():
            data = z.read(info.filename)
            if info.filename == target:
                if not data:
                    sys.exit(f"break-apk-assets-control: {target} is empty")
                data = data[:-1]
            items.append((info, data))
    with zipfile.ZipFile(apk, "w") as w:
        for info, data in items:
            w.writestr(info, data)
    print(f"break-apk-assets-control: dropped one byte from {target}")


if __name__ == "__main__":
    main()
