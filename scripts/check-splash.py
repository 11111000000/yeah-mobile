#!/usr/bin/env python3
"""Splash gate of Yeah Mobile (i146).

Every packaged APK must carry the splash screen: the logo, the splash
elisp and the stamped build version -- with the Agent version beside
it, stamped from the payload's kernel header and rendered by the
splash itself -- and the bootstrap dex must call the splash screen
instead of the bare setup.  Run without arguments to check the newest
artifacts/yeah-mobile-*-arm64.apk; pass an APK path (and optionally
the expected version) to check a specific file.

Exit codes: 0 -- the splash is complete; 1 -- the gate fails.
"""
import glob
import os
import re
import sys
import zipfile

def newest_apk():
    here = os.path.dirname(os.path.abspath(__file__))
    apks = glob.glob(os.path.join(here, "..", "artifacts",
                                  "yeah-mobile-*-arm64.apk"))
    if not apks:
        sys.exit("check-splash: no artifacts/yeah-mobile-*-arm64.apk found")
    return max(apks, key=os.path.getmtime)

def payload_agent_version():
    """The Agent version the payload carries: the ';; Version:' header
    of the payload's yeah.el, or None when the header is missing."""
    here = os.path.dirname(os.path.abspath(__file__))
    yel = os.path.join(here, "..", "payload", "yeah-mobile", "yeah", "yeah.el")
    if not os.path.isfile(yel):
        return None
    with open(yel, encoding="utf-8") as f:
        for line in f:
            m = re.match(r";; Version: (.+?)\s*$", line)
            if m:
                return m.group(1)
    return None

def main():
    apk = sys.argv[1] if len(sys.argv) > 1 else newest_apk()
    m = re.search(r"yeah-mobile-(v[^-]+)-arm64\.apk", os.path.basename(apk))
    version = sys.argv[2] if len(sys.argv) > 2 else (m.group(1) if m else None)
    if not os.path.isfile(apk):
        sys.exit(f"check-splash: no such file: {apk}")

    problems = []
    with zipfile.ZipFile(apk) as z:
        names = set(z.namelist())
        dex = z.read("classes.dex")

        for path in ("assets/yeah-mobile/yeah/yeah-splash.el",
                     "assets/yeah-mobile/yeah/logo.png",
                     "assets/yeah-mobile/yeah/version.el"):
            if path not in names:
                problems.append(f"asset missing: {path}")

        if b"yeah-splash-run" not in dex:
            problems.append("dex does not call the splash screen "
                            "(stale bootstrap?)")

        if version and "assets/yeah-mobile/yeah/version.el" in names:
            stamp = z.read("assets/yeah-mobile/yeah/version.el").decode("utf-8")
            if version not in stamp:
                problems.append(f"version.el does not stamp {version}")
            agent_expected = payload_agent_version()
            if agent_expected is None:
                problems.append(
                    "payload/yeah-mobile/yeah/yeah.el carries no ';; Version:' "
                    "header: the splash would name the build but not the agent")
            elif not re.search(r'\(defconst yeah-agent-version "%s"'
                               % re.escape(agent_expected), stamp):
                problems.append(f"version.el does not stamp agent {agent_expected}")

        splash_src = z.read("assets/yeah-mobile/yeah/yeah-splash.el") \
            if "assets/yeah-mobile/yeah/yeah-splash.el" in names else b""
        if b"yeah-agent-version" not in splash_src:
            problems.append("splash elisp does not render the agent version")

    label = f"{os.path.basename(apk)} ({version or 'version from filename'})"
    if problems:
        print(f"check-splash: FAIL {label}")
        for p in problems:
            print(f"  - {p}")
        sys.exit(1)
    print(f"check-splash: OK {label} "
          "-- logo, splash text, build and agent versions stamped, "
          "dex calls the splash")

if __name__ == "__main__":
    main()
