#!/usr/bin/env bash
# Usage: scripts/check.sh
set -euo pipefail
cd "$(dirname "$0")/.."

LUAC="${LUAC:-luac5.1}"
for tool in git lua5.1 "$LUAC" luacheck python3 jq; do
    command -v "$tool" >/dev/null || { echo "check.sh: $tool is not installed" >&2; exit 1; }
done

if [[ "$(git rev-parse --is-inside-work-tree 2>/dev/null)" != "true" ]]; then
    echo "check.sh: not a git work tree; run it from a BattleBuddy checkout." >&2
    exit 1
fi

failed=0
count=0
while IFS= read -r -d '' f; do
    # git still lists files deleted or renamed but not staged; a dangling symlink must still fail.
    [[ -e "$f" || -L "$f" ]] || continue
    "$LUAC" -p "$f" || failed=1
    count=$((count + 1))
done < <(git ls-files -z --cached --others --exclude-standard -- '*.lua' ':!:third_party/**')
if [[ $count -eq 0 ]]; then
    echo "check.sh: no Lua files to compile; is this the addon checkout?" >&2
    exit 1
fi
echo "compile: $count files"

lua5.1 .tools/check-toc.lua BattleBuddy || failed=1

scripts/test.sh || failed=1

luacheck --no-color -q . || failed=1

exit "$failed"
