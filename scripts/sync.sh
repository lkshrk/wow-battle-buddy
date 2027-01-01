#!/usr/bin/env bash
# Usage: scripts/sync.sh [--dry-run]   (WOW_ROOT or WOW_DIR overrides the game folder)
set -euo pipefail
cd "$(dirname "$0")/.."

WOW_DIR="${WOW_ROOT:-${WOW_DIR:-/mnt/stuff/Games/World of Warcraft}}"
WOW_DIR="${WOW_DIR%/}"
WOW_DIR="${WOW_DIR%/_forever_}"
WOW_DIR="${WOW_DIR%/_retail_}"

usage() { echo "usage: $0 [--dry-run]" >&2; exit 1; }

dry=""
for arg in "$@"; do
    case "$arg" in
        --dry-run) dry=1 ;;
        *) usage ;;
    esac
done

for tool in git rsync; do
    command -v "$tool" >/dev/null || { echo "sync.sh: $tool is not installed" >&2; exit 1; }
done
# rsync --delete from a missing or empty source would wipe the installed addon.
[[ -f BattleBuddy/BattleBuddy.toc ]] || { echo "sync.sh: BattleBuddy/BattleBuddy.toc not found" >&2; exit 1; }

dev_version() {
    local v
    if v=$(git describe --tags --match 'v[0-9]*.[0-9]*.[0-9]*' --dirty 2>/dev/null); then
        echo "$v"
        return
    fi
    if ! v=$(git rev-parse --short HEAD 2>/dev/null); then
        echo "dev-uncommitted"
        return
    fi
    git diff --quiet HEAD -- || v="$v-dirty"
    echo "dev-$v"
}
version=$(dev_version)

addons="$WOW_DIR/_retail_/Interface/AddOns"
[[ -d "$addons" ]] || { echo "missing $addons" >&2; exit 1; }
dest="$addons/BattleBuddy"

# rsync --delete and sed would rewrite whatever a link or checkout holds.
if [[ -L "$dest" || -e "$dest/.git" || "$dest" -ef BattleBuddy ]]; then
    echo "sync.sh: $dest is a symlink, a git checkout or the source itself; nothing written" >&2
    exit 1
fi

[[ -n "$dry" ]] || mkdir -p "$dest"
rsync -a --delete --delete-excluded ${dry:+--dry-run} --itemize-changes --exclude='.*' --exclude='*.zip' BattleBuddy/ "$dest/"

if [[ -n "$dry" ]]; then
    echo "dry run, nothing written (version would be $version)"
else
    # The packager fills this token on release; a local copy gets the git version instead.
    sed -i.bak "s/@project-version@/$version/g" "$dest/BattleBuddy.toc"
    rm "$dest/BattleBuddy.toc.bak"
    echo "synced $version, /reload to load the changes"
fi
