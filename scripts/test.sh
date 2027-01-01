#!/usr/bin/env bash
# Usage: scripts/test.sh   (runs every tests/*_test.lua)
set -euo pipefail
cd "$(dirname "$0")/.."

command -v lua5.1 >/dev/null || { echo "test.sh: lua5.1 is not installed" >&2; exit 1; }

shopt -s nullglob
tests=(tests/*_test.lua)
(( ${#tests[@]} )) || { echo "test.sh: no tests/*_test.lua found" >&2; exit 1; }

failed=0
for t in "${tests[@]}"; do
    if lua5.1 "$t" . >/dev/null; then
        echo "ok   $t"
    else
        echo "FAIL $t"
        failed=$((failed + 1))
    fi
done
echo "tests: ${#tests[@]} files, $failed failed"
(( failed == 0 ))
