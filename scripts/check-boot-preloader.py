#!/usr/bin/env python3
"""Boot-preloader gate of Yeah Mobile (the request of 2026-12-26).

Every packaged APK must carry the boot preloader in classes.dex: the
brand logo centered on the brand stage that covers the window between
the system splash and the first Emacs frame.  The preloader lives in
the bootstrap dex (EmacsActivity); a stale dex without the marker
fails the gate.

Exit codes: 0 -- the preloader is in; 1 -- the gate fails.
"""
import glob
import os
import sys
import zipfile

MARKER = b"yeah-mobile-boot-overlay"

def newest_apk():
    here = os.path.dirname(os.path.abspath(__file__))
    apks = glob.glob(os.path.join(here, "..", "artifacts",
                                  "yeah-mobile-*-arm64.apk"))
    if not apks:
        sys.exit("check-boot-preloader: no artifacts/yeah-mobile-*-arm64.apk "
                 "found")
    return max(apks, key=os.path.getmtime)

def main():
    apk = sys.argv[1] if len(sys.argv) > 1 else newest_apk()
    if not os.path.isfile(apk):
        sys.exit(f"check-boot-preloader: no such file: {apk}")
    with zipfile.ZipFile(apk) as z:
        dex = z.read("classes.dex")
    if MARKER not in dex:
        print(f"check-boot-preloader: FAIL {os.path.basename(apk)} "
              "-- the dex does not carry the boot preloader")
        sys.exit(1)
    print(f"check-boot-preloader: OK {os.path.basename(apk)} "
          "-- the boot preloader rides the dex")

if __name__ == "__main__":
    main()
