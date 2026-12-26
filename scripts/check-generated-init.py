#!/usr/bin/env python3
"""The generated-init gate of Yeah Mobile.

The bootstrap writes .emacs.d/init.el into the phone at every start
from the string literals of the init writer in
patches/EmacsApplication-bootstrap.patch.  v0.64 wrote a stray closing
paren there («Invalid read syntax: ")", 18, 46»), and every start of
the app died before Emacs read anything else: the boot checks of that
release never read this text.  This gate reproduces the exact text the
writer emits -- every w.println literal of every init writer, Java
escapes rendered -- and hands it to the Emacs reader: the text must
read clean to the end and stay paren-balanced.

Usage: check-generated-init.py [PATCH]

Exit 0 -- the generated init parses clean;
exit 1 -- the reader refuses it (stray paren, unclosed form).
"""
import os
import re
import subprocess
import sys
import tempfile

JAVA_ESCAPES = {'n': '\n', 't': '\t', '"': '"', '\\': '\\', "'": "'"}


def java_unescape(s):
    out = []
    i = 0
    while i < len(s):
        c = s[i]
        if c == '\\' and i + 1 < len(s):
            out.append(JAVA_ESCAPES.get(s[i + 1], s[i + 1]))
            i += 2
        else:
            out.append(c)
            i += 1
    return ''.join(out)


def writers(patch_path):
    text = open(patch_path, encoding='utf-8').read()
    chunks = text.split('w.println (";;; init.el --- Yeah Mobile startup')[1:]
    if not chunks:
        sys.exit('check-generated-init: the patch carries no init writer')
    for n, chunk in enumerate(chunks, 1):
        chunk = chunk[:chunk.index('w.close ()')]
        lines = []
        for m in re.finditer(
                r'w\.println \(((?:"(?:[^"\\]|\\.)*"(?:\s*\+\s*)?)+)\);',
                chunk):
            parts = re.findall(r'"((?:[^"\\]|\\.)*)"', m.group(1))
            lines.append(''.join(java_unescape(p) for p in parts))
        if not lines:
            sys.exit(f'check-generated-init: writer {n} emits no lines')
        yield n, ';;; init.el --- Yeah Mobile startup\n' + '\n'.join(lines) + '\n'


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    patch = sys.argv[1] if len(sys.argv) > 1 else os.path.join(
        here, '..', 'patches', 'EmacsApplication-bootstrap.patch')
    for n, text in writers(patch):
        with tempfile.NamedTemporaryFile(
                'w', suffix='.el', delete=False, encoding='utf-8') as f:
            f.write(text)
            path = f.name
        try:
            probe = subprocess.run(
                ['emacs', '-Q', '--batch', '--eval',
                 '(with-temp-buffer (insert-file-contents "%s") '
                 '(emacs-lisp-mode) (goto-char (point-min)) '
                 '(condition-case e (while t (read (current-buffer))) '
                 '(invalid-read-syntax (message "%%S" e) (kill-emacs 1)) '
                 '(end-of-file nil)) '
                 '(goto-char (point-min)) '
                 '(condition-case e (check-parens) '
                 '(error (message "%%S" e) (kill-emacs 1))))' % path],
                capture_output=True, text=True)
        finally:
            os.unlink(path)
        if probe.returncode != 0:
            print('check-generated-init: FAIL -- the reader refuses the '
                  f'text of writer {n}: '
                  f'{(probe.stdout + probe.stderr).strip()}')
            sys.exit(1)
    print('check-generated-init: OK -- every init writer of the '
          'bootstrap patch parses clean')


if __name__ == '__main__':
    main()
