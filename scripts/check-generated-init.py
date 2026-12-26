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

Usage: check-generated-init.py [PATCH] [--apk APK]

The patch gate reproduces the text of every init writer and hands it
to the Emacs reader.  The APK gate reads classes.dex of the packaged
artifact and ties the artifact to the patch: every literal the writer
emits must ride in the dex -- a stale build/emacs that skipped the
patch carries the old paren and fails here, not on the phone.

Exit 0 -- the generated init parses clean and the dex answers the
patch (when --apk is given);
exit 1 -- the reader refuses the init, or the dex disagrees.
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


def apk_gate(apk_path, patch_path):
    """The dex must carry the init writers' constants, exactly.

    A substring match cannot tell six closers from seven -- the old
    constant contains the fixed one as its prefix.  Dex string data
    items end with a 0x00 terminator, so every literal is matched
    with its terminator: the constant in the dex must be exactly the
    literal the patch writer emits.
    """
    import zipfile
    with zipfile.ZipFile(apk_path) as z:
        dex = z.read('classes.dex')
    stale = "load-path dir)))))))".encode('utf-8') + b'\x00'
    problems = []
    if stale in dex:
        problems.append(
            'the dex carries the stray-paren add-to-list constant '
            '(a stale build/emacs skipped the patch)')
    for n, _text, literals in writer_literals(patch_path):
        for lit in literals:
            if lit + b'\x00' not in dex:
                problems.append(
                    f'writer {n}: a literal is not in the dex '
                    f'({lit[:48].decode("utf-8", "replace")}...)')
    return problems


def writers(patch_path):
    found = False
    for n, text, _lits in writer_literals(patch_path):
        found = True
        yield n, text
    if not found:
        sys.exit('check-generated-init: the patch carries no init writer')


def writer_literals(patch_path):
    """(writer_no, rendered_text, [javac-decoded literal bytes])."""
    text_src = open(patch_path, encoding='utf-8').read()
    chunks = text_src.split(
        'w.println (";;; init.el --- Yeah Mobile startup')[1:]
    for n, chunk in enumerate(chunks, 1):
        chunk = chunk[:chunk.index('w.close ()')]
        lits = []
        lines = []
        for m in re.finditer(
                r'w\.println \(((?:"(?:[^"\\]|\\.)*"(?:\s*\+\s*)?)+)\);',
                chunk):
            parts = re.findall(r'"((?:[^"\\]|\\.)*)"', m.group(1))
            raw = [java_unescape(x) for x in parts]
            lines.append(''.join(raw))
            lits.extend(x.encode('utf-8') for x in raw)
        yield n, ';;; init.el --- Yeah Mobile startup\n' + '\n'.join(lines) + '\n', lits


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    args = sys.argv[1:]
    apk = None
    if '--apk' in args:
        i = args.index('--apk')
        apk = args[i + 1]
        del args[i:i + 2]
    patch = args[0] if args else os.path.join(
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
    if apk is not None:
        problems = apk_gate(apk, patch)
        if problems:
            print('check-generated-init: FAIL -- the dex disagrees with '
                  'the patch writer:')
            for problem in problems:
                print(f'  {problem}')
            sys.exit(1)
        print('check-generated-init: OK -- the init writers parse clean '
              'and the dex answers the patch')
    else:
        print('check-generated-init: OK -- every init writer of the '
              'bootstrap patch parses clean')


if __name__ == '__main__':
    main()
