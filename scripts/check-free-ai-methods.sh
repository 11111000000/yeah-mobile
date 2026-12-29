#!/usr/bin/env bash
# The phone's bundled free-ai snapshot is valid data and reaches the
# existing splash wizard without a second UI or a secret.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
snapshot="$root/payload/yeah-mobile/yeah/free-ai-methods.json"

python3 - "$snapshot" <<'PY'
import json
import re
import sys

path = sys.argv[1]
with open(path, encoding="utf-8") as handle:
    data = json.load(handle)

assert data.get("contract") == 1, "snapshot contract is not 1"
methods = data.get("methods")
assert isinstance(methods, list) and methods, "snapshot has no methods"
required = {"id", "name", "access", "tier", "auth", "feature", "constructor",
            "host", "endpoint", "models", "setup"}
seen = set()
tiers = set()
secret = re.compile(r"(?:sk-[A-Za-z0-9_-]{16,}|gsk_[A-Za-z0-9]{16,}|hf_[A-Za-z0-9]{16,}|AIza[0-9A-Za-z_-]{20,}|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,})")
for method in methods:
    missing = required - set(method)
    assert not missing, f"{method.get('id', '?')}: missing {sorted(missing)}"
    mid = method["id"]
    assert mid not in seen, f"duplicate method id {mid}"
    seen.add(mid)
    assert method["access"] in {"api", "local", "selfhost"}, f"{mid}: bad access"
    assert method["tier"] in {"free", "trial", "experimental"}, f"{mid}: bad tier"
    assert method["auth"] in {"key", "none"}, f"{mid}: bad auth"
    assert isinstance(method["setup"], list) and method["setup"], f"{mid}: empty setup"
    tiers.add(method["tier"])
    blob = json.dumps(method, ensure_ascii=False)
    assert not secret.search(blob), f"{mid}: secret-looking value"
assert tiers == {"free", "trial", "experimental"}, f"missing tiers: {tiers}"
print(f"snapshot: {len(methods)} methods, {len(tiers)} tiers")
PY

emacs -Q --batch \
  -L "$root/payload/yeah-mobile/yeah" \
  -L "$root/payload/yeah-mobile/gptel" \
  -L "$root/payload/yeah-mobile/compat" \
  -L "$root/payload/yeah-mobile/transient" \
  -L "$root/payload/yeah-mobile/nerd-icons" \
  -l "$root/scripts/check-free-ai-methods.el"

emacs -Q --batch \
  -L "$root/payload/yeah-mobile/yeah" \
  -l "$root/tests/check-service-init-carries-gptel.el"
