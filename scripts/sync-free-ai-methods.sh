#!/usr/bin/env bash
# Copy the generated method snapshot from yeah-free-ai into the mobile
# payload, or verify that the bundled copy is byte-identical.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
source_root="${YEAH_FREE_AI_ROOT:-$root/../yeah-free-ai}"
source_file="$source_root/share/yeah-free-ai-methods.json"
target="$root/payload/yeah-mobile/yeah/free-ai-methods.json"

case "${1:-}" in
  --check)
    if [ ! -r "$source_file" ]; then
      echo "free-ai drift: set YEAH_FREE_AI_ROOT or add the sibling checkout ($source_file)" >&2
      exit 2
    fi
    cmp -s "$source_file" "$target" || {
      echo "free-ai drift: $target differs from $source_file" >&2
      exit 1
    }
    echo "free-ai snapshot: the bundled copy matches $source_file"
    ;;
  ""|--sync)
    [ -r "$source_file" ] || {
      echo "sync-free-ai-methods: no readable $source_file; set YEAH_FREE_AI_ROOT" >&2
      exit 2
    }
    install -m 0644 "$source_file" "$target"
    (cd "$root/payload/yeah-mobile" && \
      find . -type f ! -name MANIFEST.sha256 -print0 |
      sort -z | xargs -0 sha256sum > MANIFEST.sha256)
    echo "free-ai snapshot: synced $source_file -> $target"
    ;;
  *)
    echo "usage: $0 [--sync|--check]" >&2
    exit 2
    ;;
esac
