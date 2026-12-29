#!/usr/bin/env bash
# scripts/check-phone-emacs.sh — run the phone-clothes check on the Emacs of the phone.
#
#   scripts/check-phone-emacs.sh [VERSION]
#
# The mobile checks run under the host Emacs; the phone carries Emacs
# 31.1. This wrapper runs tests/check-the-phone-answers-on-its-own-emacs.el
# on the stand of the named version (default 31), the real Emacs of that
# version under ~/emacs-stands/. A stand that is missing answers unknown
# (3), never pass: a version nobody measured is a version that may be red.
#
# The full mobile suite under the phone Emacs is the on-demand ritual:
#   EMACS=~/emacs-stands/31/bin/emacs mathc --root . run
# This wrapper is the fast canary of the claim, not the whole suite.
#
# Exit codes: 0 — the phone clothes answer on that Emacs; 1 — they do
# not; 2 — usage; 3 — the stand is missing (unknown).

set -u

version="${1:-31}"
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root" || exit 2

# The home of the stand is the home of the user, not the $HOME of a
# method copy (the same road as tests/checks/lib/stand-green.sh).
real_home="$(getent passwd "$(id -u)" | cut -d: -f6)"
bin="$real_home/emacs-stands/$version/bin/emacs"

if [ ! -x "$bin" ]; then
  echo "phone-emacs: the Emacs $version stand is missing at $bin" >&2
  echo "phone-emacs: unknown (and unknown is not pass)" >&2
  exit 3
fi

echo "phone-emacs: $("$bin" --version 2>/dev/null | head -1)"
EMACS="$bin" "$bin" -Q --batch \
  -L payload/yeah-mobile/yeah \
  -L payload/yeah-mobile/compat \
  -l tests/check-the-phone-answers-on-its-own-emacs.el
rc=$?
exit "$rc"
