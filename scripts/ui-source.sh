#!/usr/bin/env bash
# Usage: scripts/ui-source.sh update          clone or refresh Blizzard's retail UI source and the LuaLS WoW API annotations
#        scripts/ui-source.sh grep <regex>
# WOW_UI_SOURCE overrides the target folder (default ~/.local/share/wow, shared between projects).
set -euo pipefail

ROOT="${WOW_UI_SOURCE:-$HOME/.local/share/wow}"
REPO=https://github.com/Gethe/wow-ui-source
dir="$ROOT/wow-ui-source"

case "${1:-}" in
    update)
        mkdir -p "$ROOT"
        if [[ -d "$dir/.git" ]]; then
            git -C "$dir" fetch -q --depth 1 origin live
            git -C "$dir" reset -q --hard FETCH_HEAD
        else
            git clone -q --depth 1 --single-branch --branch live "$REPO" "$dir"
        fi
        echo "live: $(git -C "$dir" log -1 --format='%h %s') -> $dir"
        api="$ROOT/vscode-wow-api"
        if [[ -d "$api/.git" ]]; then
            git -C "$api" fetch -q --depth 1 origin HEAD
            git -C "$api" reset -q --hard FETCH_HEAD
        else
            git clone -q --depth 1 https://github.com/Ketho/vscode-wow-api "$api"
        fi
        echo "annotations: $(git -C "$api" log -1 --format='%h %s') -> $api/Annotations"
        ;;
    grep)
        [[ -n "${2:-}" ]] || { echo "usage: $0 grep <regex>" >&2; exit 1; }
        [[ -d "$dir" ]] || { echo "missing $dir, run: $0 update" >&2; exit 1; }
        grep -rnE --include='*.lua' --include='*.xml' "$2" "$dir/Interface" | sed "s#^$dir/##" | head -200
        ;;
    *) echo "usage: $0 update | grep <regex>" >&2; exit 1 ;;
esac
