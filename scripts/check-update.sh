#!/usr/bin/env bash
# scripts/check-update.sh — the one verifier of the payload update.
#
# The manifest answers the payload, and the comparator of the update
# answers its manifest: both green, or the check is red.
set -u

root="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
"$root/scripts/check-update-manifest.sh" || exit 1
emacs -Q --batch -L "$root/payload/yeah-mobile/yeah" -l "$root/scripts/check-update-verify.el" || exit 1
echo "update: the manifest and the comparator are green"
