#!/usr/bin/env python3
"""Negative control for the splash gate.

Copies the given APK to a temporary file WITHOUT the splash logo
asset and runs the splash gate against the broken copy: the gate must
fail, and that is how the claim proves it bites.  The given APK is
never rewritten -- the artifact lives outside the repository now (the
rule of 2026-12-23), and a control that mutates the released build
would break the file every phone updates from.

Exit 0 -- the gate refused the broken copy (the control bit);
exit 1 -- the gate accepted it (the control proved nothing).
"""
import subprocess
import sys
import tempfile
import zipfile

def main():
    if len(sys.argv) < 2:
        sys.exit("usage: break-splash-control.py APK [ASSET]")
    apk = sys.argv[1]
    drop = sys.argv[2] if len(sys.argv) > 2 else \
        "assets/yeah-mobile/yeah/logo.png"
    with tempfile.TemporaryDirectory() as tmp:
        broken = f"{tmp}/broken.apk"
        with zipfile.ZipFile(apk) as z:
            items = [(i, z.read(i.filename)) for i in z.infolist()
                     if i.filename != drop]
        with zipfile.ZipFile(broken, "w") as w:
            for info, data in items:
                w.writestr(info, data)
        gate = subprocess.run(
            [sys.executable, "scripts/check-splash.py", broken],
            capture_output=True, text=True)
    if gate.returncode == 0:
        print("break-splash-control: the gate accepted the broken copy")
        sys.exit(1)
    print("break-splash-control: the gate refused the broken copy")

if __name__ == "__main__":
    main()
