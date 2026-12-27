#!/usr/bin/env python3
"""Negative control for the C-SPC owner gate.

Copies the touch layer to a temporary load-path, neuters the
migration body (the setq becomes a self-assignment), and runs the
gate against the broken copy: the gate must fail, and that is how it
proves it bites.  The real payload is never rewritten.

Exit 0 -- the gate refused the broken copy (the control bit);
exit 1 -- the gate accepted it (the control proved nothing).
"""
import os
import shutil
import subprocess
import sys
import tempfile

REAL = '(setq android-intercept-control-space nil)))'
BROKEN = ('(setq android-intercept-control-space '
          'android-intercept-control-space)))')


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    root = os.path.abspath(os.path.join(here, '..'))
    src = os.path.join(root, 'payload', 'yeah-mobile', 'yeah')
    with tempfile.TemporaryDirectory() as tmp:
        lib = os.path.join(tmp, 'yeah')
        shutil.copytree(src, lib)
        touch = os.path.join(lib, 'yeah-touch.el')
        text = open(touch, encoding='utf-8').read()
        if REAL not in text:
            sys.exit('break-cspc-owner-control: the migration line '
                     'the control expects is not in yeah-touch.el')
        open(touch, 'w', encoding='utf-8').write(
            text.replace(REAL, BROKEN, 1))
        gate = subprocess.run(
            ['emacs', '-Q', '--batch', '-L', lib,
             '-l', os.path.join(root, 'scripts', 'check-cspc-owner.el')],
            capture_output=True, text=True)
    if gate.returncode == 0:
        print('break-cspc-owner-control: the gate accepted the '
              'broken copy')
        sys.exit(1)
    print('break-cspc-owner-control: the gate refused the broken '
          'copy')


if __name__ == '__main__':
    main()
