#!/usr/bin/env python3
"""Negative control for the boot-preloader gate.

Copies the given APK to a temporary file with the boot preloader
marker overwritten inside classes.dex and runs the gate against the
broken copy: the gate must fail, and that is how the gate proves it
bites.  The given APK is never rewritten -- the artifact lives
outside the repository (the rule of 2026-12-23), and a control that
mutates the released build would break the file every phone updates
from.

Exit 0 -- the gate refused the broken copy (the control bit);
exit 1 -- the gate accepted it (the control proved nothing).
"""
import subprocess
import sys
import tempfile
import zipfile

MARKER = b"yeah-mobile-boot-overlay"

def main():
    if len(sys.argv) != 2:
        sys.exit("usage: break-boot-preloader-control.py APK")
    apk = sys.argv[1]
    with tempfile.TemporaryDirectory() as tmp:
        broken = f"{tmp}/broken.apk"
        with zipfile.ZipFile(apk) as z:
            items = [(i, z.read(i.filename)) for i in z.infolist()]
        with zipfile.ZipFile(broken, "w") as w:
            for info, data in items:
                if info.filename == "classes.dex":
                    data = data.replace(MARKER, b"X" * len(MARKER))
                w.writestr(info, data)
        gate = subprocess.run(
            [sys.executable, "scripts/check-boot-preloader.py", broken],
            capture_output=True, text=True)
    if gate.returncode == 0:
        print("break-boot-preloader-control: the gate accepted the broken copy")
        sys.exit(1)
    print("break-boot-preloader-control: the gate refused the broken copy")

if __name__ == "__main__":
    main()
