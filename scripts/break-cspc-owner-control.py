#!/usr/bin/env python3
"""Negative control for the C-SPC owner gate.

Neuters the migration body in the payload (the setq becomes a
self-assignment), runs the gate -- it must fail -- and restores the
real file byte for byte.  The gate must refuse the broken tree, and
that is how the control proves it bites.

Exit 0 -- the gate refused the broken tree (the control bit);
exit 1 -- the gate accepted it (the control proved nothing).
"""
import os
import subprocess
import sys

REAL = '(setq android-intercept-control-space nil)))'
BROKEN = ('(setq android-intercept-control-space '
          'android-intercept-control-space)))')


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    root = os.path.abspath(os.path.join(here, '..'))
    touch = os.path.join(root, 'payload', 'yeah-mobile', 'yeah',
                         'yeah-touch.el')
    text = open(touch, encoding='utf-8').read()
    if REAL not in text:
        sys.exit('break-cspc-owner-control: the migration line '
                 'the control expects is not in yeah-touch.el')
    open(touch, 'w', encoding='utf-8').write(text.replace(REAL, BROKEN, 1))
    try:
        gate = subprocess.run(
            ['emacs', '-Q', '--batch',
             '-L', os.path.join(root, 'payload', 'yeah-mobile', 'yeah'),
             '-l', os.path.join(root, 'scripts', 'check-cspc-owner.el')],
            capture_output=True, text=True)
    finally:
        open(touch, 'w', encoding='utf-8').write(text)
    if gate.returncode == 0:
        print('break-cspc-owner-control: the gate accepted the '
              'broken tree')
        sys.exit(1)
    print('break-cspc-owner-control: the gate refused the broken tree')


if __name__ == '__main__':
    main()
