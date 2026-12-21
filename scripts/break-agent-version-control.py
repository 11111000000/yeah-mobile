#!/usr/bin/env python3
"""Negative control for the agent version of the splash gate.

Rewrites the given APK in place with a version.el that has lost the
yeah-agent-version stamp.  Run against a packaged build and the splash
gate must fail -- that is how the claim proves the gate bites.  Restore
with a rebuild or a git checkout of the artifact: the real tree is
never committed in a broken state (the mutated copy lives in mathc's
isolated run).
"""
import re
import sys
import zipfile

def main():
    if len(sys.argv) < 2:
        sys.exit("usage: break-agent-version-control.py APK")
    apk = sys.argv[1]
    path = "assets/yeah-mobile/yeah/version.el"
    with zipfile.ZipFile(apk) as z:
        items = []
        for info in z.infolist():
            data = z.read(info.filename)
            if info.filename == path:
                text = data.decode("utf-8")
                text = re.sub(
                    r'\(defconst yeah-agent-version "[^"]*"[^\n]*\)\n?', "",
                    text)
                data = text.encode("utf-8")
            items.append((info, data))
    with zipfile.ZipFile(apk, "w") as w:
        for info, data in items:
            w.writestr(info, data)
    print(f"break-agent-version-control: stripped yeah-agent-version from {apk}")

if __name__ == "__main__":
    main()
