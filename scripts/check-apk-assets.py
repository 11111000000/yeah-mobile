#!/usr/bin/env python3
"""Artifact gate of Yeah Mobile.

Every packaged APK must answer its sources: the payload of the
repository rides in the APK byte for byte, the manifest of the APK
answers the files the APK actually carries, no nested payload layer
hides a stale copy, and every elisp asset of the APK parses.  The
gate was born from v0.47: a reused stage copied the fixed payload
into the broken layer, the other gates checked the source and
passed, and the phone answered «End of file during parsing» on
every start.

Run without arguments to check the newest
artifacts/yeah-mobile-*-arm64.apk; pass an APK path to check a
specific file.

Exit codes: 0 -- the artifact answers its sources; 1 -- it does not.
"""
import glob
import hashlib
import json
import os
import subprocess
import sys
import tempfile
import zipfile


def newest_apk():
    here = os.path.dirname(os.path.abspath(__file__))
    apks = glob.glob(os.path.join(here, "..", "artifacts",
                                  "yeah-mobile-*-arm64.apk"))
    if not apks:
        sys.exit("check-apk-assets: no artifacts/yeah-mobile-*-arm64.apk found")
    return max(apks, key=os.path.getmtime)


def payload_files():
    here = os.path.dirname(os.path.abspath(__file__))
    root = os.path.join(here, "..", "payload", "yeah-mobile")
    out = []
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames.sort()
        for name in sorted(filenames):
            path = os.path.join(dirpath, name)
            out.append((os.path.relpath(path, root), path))
    return out


def elisp_parse_gate(names, data):
    """Check every elisp asset of the APK with Emacs check-parens.

    The reader of the artifact is the same reader that dies on the
    phone, so the gate asks Emacs, not a python parenthesis counter.
    """
    problems = []
    with tempfile.TemporaryDirectory(prefix="apk-assets-el.") as tmp:
        files = []
        for name in names:
            if not name.endswith(".el"):
                continue
            path = os.path.join(tmp, name.replace("/", os.sep))
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "wb") as f:
                f.write(data[name])
            files.append(path)
        script = os.path.join(tmp, "check-parens.el")
        quoted = " ".join(json.dumps(os.path.abspath(p)) for p in files)
        with open(script, "w") as f:
            f.write(f"""
(let ((failures nil))
  (dolist (file (list {quoted}))
    (with-temp-buffer
      (insert-file-contents file)
      (emacs-lisp-mode)
      (condition-case err
          (check-parens)
        (error (push (format "%s: %s" file (error-message-string err))
                     failures)))))
  (when failures
    (message "check-apk-assets: elisp does not parse:")
    (dolist (failure (nreverse failures))
      (message "  %s" failure))
    (kill-emacs 1)))
""")
        if files:
            emacs = os.environ.get("EMACS", "emacs")
            r = subprocess.run([emacs, "-Q", "--batch", "-l", script],
                               capture_output=True, text=True)
            if r.returncode != 0:
                text = (r.stdout + r.stderr).strip()
                problems.append(text if text
                                else "the elisp parse gate of the apk failed")
    return problems


def main():
    apk = sys.argv[1] if len(sys.argv) > 1 else newest_apk()
    if not os.path.isfile(apk):
        sys.exit(f"check-apk-assets: no such file: {apk}")

    problems = []
    payload = payload_files()
    with zipfile.ZipFile(apk) as z:
        names = set(z.namelist())
        assets = {n[len("assets/yeah-mobile/"):]: z.read(n)
                  for n in names
                  if n.startswith("assets/yeah-mobile/")
                  and not n.endswith("/")}

        # 1. The payload of the repository rides in the APK, byte for
        #    byte -- a stale layer cannot pass for the fresh one.
        for rel, path in payload:
            if rel == "MANIFEST.sha256":
                # The manifest answers the artifact: the build writes
                # it from the staged files, so it differs from the
                # manifest of the payload on purpose.  Invariant 3
                # checks it against what the APK actually carries.
                continue
            if rel not in assets:
                problems.append(f"payload file missing from the apk: {rel}")
                continue
            with open(path, "rb") as f:
                if assets[rel] != f.read():
                    problems.append(
                        f"payload file differs from the repository: {rel}")

        # 2. No nested layer: v0.47 shipped a fresh copy inside the
        #    stale one and the bootstrap read the stale top layer.
        for name in names:
            if name.startswith("assets/yeah-mobile/yeah-mobile/"):
                problems.append(
                    f"nested payload layer in the apk: {name}")
                break

        # 3. The manifest of the APK answers the files it carries:
        #    every listed hash matches, and no file rides unlisted.
        manifest = {}
        for line in assets.get("MANIFEST.sha256", b"").decode("utf-8",
                                                              "replace") \
                                                            .splitlines():
            parts = line.strip().split("  ", 1)
            if len(parts) == 2 and len(parts[0]) == 64:
                manifest[parts[1].lstrip("./")] = parts[0]
        if not manifest:
            problems.append("the apk carries no readable MANIFEST.sha256")
        for rel, digest in manifest.items():
            if rel not in assets:
                problems.append(f"the manifest lists a missing file: {rel}")
            elif hashlib.sha256(assets[rel]).hexdigest() != digest:
                problems.append(
                    f"the file differs from the manifest hash: {rel}")
        for rel in assets:
            if rel != "MANIFEST.sha256" and rel not in manifest:
                problems.append(f"the file rides unlisted in the manifest: {rel}")

        # 4. Every elisp asset parses: the reader of the phone is the
        #    falsifier of v0.47.
        problems += elisp_parse_gate(sorted(assets), assets)

    if problems:
        print("check-apk-assets: the artifact does not answer its sources:")
        for problem in problems[:20]:
            print(f"  {problem}")
        if len(problems) > 20:
            print(f"  ... and {len(problems) - 20} more")
        sys.exit(1)
    print("check-apk-assets: the artifact answers its sources")


if __name__ == "__main__":
    main()
