#!/usr/bin/env bash
# Usage: scripts/errors.sh [pattern] [--all-sessions]
set -euo pipefail
cd "$(dirname "$0")/.."

WOW_DIR="${WOW_ROOT:-${WOW_DIR:-/mnt/stuff/Games/World of Warcraft}}"
WOW_DIR="${WOW_DIR%/}"
WOW_DIR="${WOW_DIR%/_forever_}"
WOW_DIR="${WOW_DIR%/_retail_}"

pattern=BattleBuddy
flag=""
for arg in "$@"; do
    case "$arg" in
        --all-sessions) flag="$arg" ;;
        -*) echo "usage: $0 [pattern] [--all-sessions]" >&2; exit 1 ;;
        *) pattern="$arg" ;;
    esac
done

command -v lua5.1 >/dev/null || { echo "errors.sh: lua5.1 is not installed" >&2; exit 1; }

shopt -s nullglob
svs=("$WOW_DIR/_retail_"/WTF/Account/*/SavedVariables/'!BugGrabber.lua')
(( ${#svs[@]} )) || { echo "no !BugGrabber SavedVariables under _retail_ (install !BugGrabber, then /reload)" >&2; exit 1; }

for sv in "${svs[@]}"; do
    lua5.1 .tools/errors.lua "$sv" "$pattern" "$flag"
done
