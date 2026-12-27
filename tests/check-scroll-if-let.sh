#!/usr/bin/env sh
# tests/check-scroll-if-let.sh — the byte compilation of yeah-scroll.el
# raises no obsolete if-let warning (Emacs 31.1 obsoleted if-let; the
# scroll hints use if-let*).  The .elc the compilation writes is removed
# with the log, so the payload stays as it was.
out=$(mktemp)
emacs -Q --batch -L payload/yeah-mobile/yeah --eval '(byte-compile-file "payload/yeah-mobile/yeah/yeah-scroll.el")' 2>&1 \
  | grep -v -E '^(Wrote|Compiling)' > "$out"
count=$(grep -c "if-let" "$out")
rm -f "$out" payload/yeah-mobile/yeah/yeah-scroll.elc
[ "$count" = 0 ]
