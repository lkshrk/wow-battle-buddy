#!/usr/bin/env bash
# Usage: scripts/test.sh   (runs every tests/*_test.lua and tests/*_test.py)
set -euo pipefail
cd "$(dirname "$0")/.."

for tool in lua5.1 python3 git jq; do
    command -v "$tool" >/dev/null || { echo "test.sh: $tool is not installed" >&2; exit 1; }
done

shopt -s nullglob
lua=(tests/*_test.lua)
python=(tests/*_test.py)
(( ${#lua[@]} )) || { echo "test.sh: no tests/*_test.lua found" >&2; exit 1; }
(( ${#python[@]} )) || { echo "test.sh: no tests/*_test.py found" >&2; exit 1; }

failed=0
run() {
    local name="$1"
    shift
    if "$@" >/dev/null; then
        echo "ok   $name"
    else
        echo "FAIL $name"
        failed=$((failed + 1))
    fi
}
for t in "${lua[@]}"; do run "$t" lua5.1 "$t" .; done
for t in "${python[@]}"; do run "$t" python3 -IB "$t"; done
echo "tests: $(( ${#lua[@]} + ${#python[@]} )) files, $failed failed"
(( failed == 0 ))
