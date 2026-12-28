#!/usr/bin/env python3
"""Negative control for the generated-init gate.

Copies the bootstrap patch to a temporary file, removes one closing
paren from the add-to-list line of the init writer, and runs the gate
against the broken copy: the gate must fail, and that is how it proves
it bites.  The real patch is never rewritten.

Exit 0 -- the gate refused the broken copy (the control bit);
exit 1 -- the gate accepted it (the control proved nothing).
"""
import os
import subprocess
import sys
import tempfile

LINE = 'w.println ("\\t    (add-to-list \'load-path dir))))))");'
BROKEN = 'w.println ("\\t    (add-to-list \'load-path dir))))");'


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    patch = os.path.join(
        here, '..', 'patches', 'EmacsApplication-bootstrap.patch')
    if '--in-place' in sys.argv[1:]:
        text = open(patch, encoding='utf-8').read()
        if LINE not in text:
            sys.exit('break-generated-init-control: the add-to-list line '
                     'the control expects is not in the patch')
        open(patch, 'w', encoding='utf-8').write(
            text.replace(LINE, BROKEN, 1))
        print('break-generated-init-control: broke the patch in place')
        return
    with tempfile.TemporaryDirectory() as tmp:
        broken = os.path.join(tmp, 'EmacsApplication-bootstrap.patch')
        text = open(patch, encoding='utf-8').read()
        if LINE not in text:
            sys.exit('break-generated-init-control: the add-to-list line '
                     'the control expects is not in the patch')
        open(broken, 'w', encoding='utf-8').write(
            text.replace(LINE, BROKEN, 1))
        gate = subprocess.run(
            [sys.executable,
             os.path.join(here, 'check-generated-init.py'), broken],
            capture_output=True, text=True)
    if gate.returncode == 0:
        print('break-generated-init-control: the gate accepted the '
              'broken copy')
        sys.exit(1)
    print('break-generated-init-control: the gate refused the broken '
          'copy')


if __name__ == '__main__':
    main()
