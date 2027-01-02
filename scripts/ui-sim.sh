#!/usr/bin/env bash
# Usage: scripts/ui-sim.sh setup|test
#        scripts/ui-sim.sh shots [view ...]
# The simulator runs under bwrap, except on a GitHub-hosted runner or with BB_UI_SIM_UNSANDBOXED=1.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=0.1.42
NAME="wow-ui-sim-v$VERSION-linux-x86_64"
SHA256=f8f619f1a3cec588bc4c2febdbd47451a71e5dbd7b75c9fd965f835dec834efa
FONT=LiberationSans-Regular.ttf
FONT_URL=https://github.com/liberationfonts/liberation-fonts/files/7261482/liberation-fonts-ttf-2.1.5.tar.gz
FONT_SHA256=7191c669bf38899f73a2094ed00f7b800553364f90e2637010a69c0e268f25d0
ROOT="$(realpath -m "${BB_UI_SIM_DIR:-$HOME/.cache/battlebuddy/ui-sim}")"
WOW_DIR="${WOW_ROOT:-${WOW_DIR:-/mnt/stuff/Games/World of Warcraft}}"
WOW_DIR="${WOW_DIR%/}"
WOW_DIR="${WOW_DIR%/_forever_}"
WOW_DIR="${WOW_DIR%/_retail_}"
# Each checkout stages and draws in folders of its own.
KEY="$(printf '%s' "$PWD" | sha256sum | cut -c1-12)"
OUT="$ROOT/out/$KEY"
STAGE="$ROOT/stage/$KEY"
ADDONS="$STAGE/_retail_/Interface/AddOns"
INTERFACE="$ROOT/home/.cache/wow-ui-sim/blizzard-ui/retail/AddOns"
LIMIT="${BB_UI_SIM_LIMIT:-$([[ -n "${CI:-}" ]] && echo 240 || echo 90)}"
unsandboxed=""
if [[ "${BB_UI_SIM_UNSANDBOXED:-}" == 1 ]] \
    || [[ "${GITHUB_ACTIONS:-}" == true && "${RUNNER_ENVIRONMENT:-}" == github-hosted ]]; then
    unsandboxed=1
fi
VIEWS=(journal window-queue save-team-dialog autoload-prompt battle-panel battle-stats battle-enemy-abilities battle)

usage() { sed -n '2,4s/^# //p' "$0" >&2; exit 1; }
die() { echo "ui-sim: $*" >&2; exit 1; }

need() {
    local tool
    for tool in "$@"; do
        command -v "$tool" >/dev/null || die "$tool is not installed"
    done
}

# sim <network: yes|no> <game art: yes|no> args...
sim() {
    local network="$1" art="$2" env=()
    shift 2
    env=(PATH=/usr/bin:/bin WOW_SIM_NO_SOUND=1 WOW_SIM_SOFTWARE_RENDER=1 WOW_SIM_NO_SAVED_VARS=1 "WOW_SIM_MAX_CORES=$(nproc)"
        WOW_SIM_ADDONS_PATH_EXCLUSIVE=1 WOW_SIM_LOAD_OUT_OF_DATE_ADDONS=1
        "WOW_SIM_FALLBACK_FONT=$FONT")
    [[ "$art" == yes ]] || env+=(WOW_SIM_CASC=0)
    if [[ -n "$unsandboxed" ]]; then
        (cd "$ROOT/$NAME" && env -i "${env[@]}" HOME="$ROOT/home" WOW_SIM_ADDONS_PATH="$ADDONS" \
            timeout "$LIMIT" ./wow-sim --allow-ui-version-mismatch "$@")
        return
    fi
    local box=(--unshare-all --die-with-parent --new-session --clearenv --ro-bind /usr /usr
        --symlink usr/bin /bin --symlink usr/lib /lib --symlink usr/lib64 /lib64 --ro-bind /etc/fonts /etc/fonts
        --ro-bind /etc/ld.so.cache /etc/ld.so.cache --proc /proc --dev /dev --tmpfs /tmp --ro-bind "$ROOT/$NAME" /sim
        --bind "$ROOT/home" /home/sim --bind "$OUT" /out --ro-bind "$ADDONS" /addons)
    if [[ "$network" == yes ]]; then
        box+=(--share-net --ro-bind /etc/resolv.conf /etc/resolv.conf --ro-bind /etc/ssl /etc/ssl
            --ro-bind /etc/ca-certificates /etc/ca-certificates)
    fi
    if [[ "$art" == yes ]]; then
        env+=(WOW_INSTALL_PATH=/wow)
        box+=(--ro-bind "$WOW_DIR/Data" /wow/Data --ro-bind "$WOW_DIR/.build.info" /wow/.build.info
            --ro-bind "$WOW_DIR/.product.db" /wow/.product.db)
    fi
    timeout "$LIMIT" bwrap "${box[@]}" --chdir /sim /usr/bin/env "${env[@]}" HOME=/home/sim WOW_SIM_ADDONS_PATH=/addons \
        ./wow-sim --allow-ui-version-mismatch "$@"
}

fetch_program() {
    local tmp
    [[ -x "$ROOT/$NAME/wow-sim" ]] && return
    need curl sha256sum tar
    tmp="$(mktemp -d "$ROOT/fetch.XXXXXX")"
    curl -fsSL --retry 3 -o "$tmp/sim.tar.gz" "https://github.com/Osso/wow-ui-sim/releases/download/v$VERSION/$NAME.tar.gz"
    echo "$SHA256  $tmp/sim.tar.gz" | sha256sum --check --strict --quiet -
    tar -xzf "$tmp/sim.tar.gz" -C "$tmp" --no-same-owner
    rm -rf "${ROOT:?}/$NAME"
    mv "$tmp/$NAME" "$ROOT/$NAME"
    rm -rf "$tmp"
}

# Without it the simulator measures text with whichever system font comes first.
fetch_font() {
    local tmp
    [[ -f "$ROOT/$NAME/$FONT" ]] && return
    need curl sha256sum tar
    tmp="$(mktemp -d "$ROOT/fetch.XXXXXX")"
    curl -fsSL --retry 3 -o "$tmp/font.tar.gz" "$FONT_URL"
    echo "$FONT_SHA256  $tmp/font.tar.gz" | sha256sum --check --strict --quiet -
    tar -xzf "$tmp/font.tar.gz" -C "$tmp" --no-same-owner --strip-components=1
    mv "$tmp/$FONT" "$ROOT/$NAME/$FONT"
    rm -rf "$tmp"
}

ready() { [[ -f "$ROOT/$NAME/$FONT" && -x "$ROOT/$NAME/wow-sim" && -f "$INTERFACE/.wow-ui-sim-blizzard-ui-complete" ]]; }

require_ready() { ready || die "run scripts/ui-sim.sh setup first"; }

# Installs the addon the way a player gets it, with the error guard, the kit and the named tests inside.
stage() {
    local addon="$ADDONS/BattleBuddy" test file guarded=()
    rm -rf "${STAGE:?}"
    mkdir -p "$ADDONS" "$OUT" "$ROOT/home"
    WOW_ROOT="$STAGE" scripts/sync.sh >/dev/null
    mkdir "$addon/tests"
    cp .tools/ui-sim/kit.lua "$addon/tests/00-kit.lua"
    for test in "$@"; do cp "$test" "$addon/tests/"; done
    mapfile -t guarded < <(sed -n 's/\r$//; /^[^#].*\.lua$/p' "$addon/BattleBuddy.toc")
    (( ${#guarded[@]} )) || die "the staged TOC lists no Lua file"
    [[ ! -f "$addon/tests/canary.lua" ]] || guarded+=(tests/canary.lua)
    for file in "${guarded[@]}"; do sed -i '1s/^/setfenv(1, BBSimEnv); /' "$addon/$file"; done
    cp .tools/ui-sim/guard.lua "$addon/SimGuard.lua"
    sed -i '0,/^[^#]/s//SimGuard.lua\n&/' "$addon/BattleBuddy.toc"
    [[ "$(grep -v -m1 -e '^#' -e '^[[:space:]]*$' "$addon/BattleBuddy.toc")" == SimGuard.lua ]] \
        || die "the error guard is not first in the staged TOC"
}

run_tests() {
    local log="$OUT/test.log" status=0 failed=0 tests names=()
    shopt -s nullglob
    tests=(.tools/ui-sim/tests/*.lua)
    (( ${#tests[@]} )) || die "no tests in .tools/ui-sim/tests"
    need luac5.1 python3
    stage .tools/ui-sim/canary.lua
    sim no no run-tests BattleBuddy > "$OUT/canary.log" 2>&1 || die "the canary run exited with $?; log: $OUT/canary.log"
    python3 -I scripts/ui-sim-check.py --canary "$OUT/canary.log" || failed=1
    stage "${tests[@]}"
    names=("${tests[@]##*/}")
    sim no no run-tests BattleBuddy > "$log" 2>&1 || status=$?
    sed -n '/^Running .* test file/,$p' "$log" | sed '/^BBRAN/d'
    if [[ "$status" != 0 ]]; then
        [[ "$status" != 124 ]] || echo "ui-sim: stopped after $LIMIT s, before the tests were done" >&2
        grep -q '^Running .* test file' "$log" || tail -20 "$log"
        echo "ui-sim: the simulator exited with $status; log: $log" >&2
        failed=1
    fi
    python3 -I scripts/ui-sim-check.py "$log" "${names[@]}" || failed=1
    [[ "$status" == 124 ]] || python3 -I scripts/ui-sim-coverage.py "$log" || failed=1
    return "$failed"
}

draw() {
    local view log failed=0 logs=() views=("$@")
    (( ${#views[@]} )) || views=("${VIEWS[@]}")
    for view in "${views[@]}"; do
        [[ "$view" =~ ^[a-z]+(-[a-z]+)*$ ]] || die "not a view name: $view"
    done
    [[ -z "$unsandboxed" ]] || die "shots mounts the installed game read-only, which needs the sandbox"
    [[ -d "$WOW_DIR/Data" && -f "$WOW_DIR/.build.info" && -f "$WOW_DIR/.product.db" ]] \
        || die "shots reads the game's art from an installed client; none in $WOW_DIR (set WOW_ROOT)"
    need python3
    stage
    for view in "${views[@]}"; do
        log="$OUT/$view.log"
        { cat .tools/ui-sim/kit.lua .tools/ui-sim/shot.lua; echo "BBSim.Shot('$view')"; } > "$OUT/$view.lua"
        rm -f "$OUT/$view.png"
        sim no yes --exec-lua "@/out/$view.lua" --delay 300 screenshot --png --dump-tree BBOUT \
            --width 1600 --height 900 -o "/out/$view.png" > "$log" 2>&1 || { echo "ui-sim: $view: exit $?, read $log" >&2; failed=1; }
        logs+=("$log")
    done
    python3 -I scripts/ui-sim-lint.py "${logs[@]}" || failed=1
    echo "pictures: $OUT"
    return "$failed"
}

command="${1:-}"
[[ -n "$command" ]] && shift
[[ "$command" == shots || $# == 0 ]] || usage
[[ "$command" =~ ^(setup|test|shots)$ ]] || usage
need git rsync timeout realpath flock
[[ -n "$unsandboxed" ]] || need bwrap

# Runs share the simulator's cache, which two of them at once lock each other out of.
mkdir -p "$ROOT"
exec 9>"$ROOT/lock"
if ! flock -n 9; then
    echo "ui-sim: waiting for another run" >&2
    flock 9
fi

case "$command" in
    setup)
        mkdir -p "$ROOT/home" "$OUT"
        fetch_program
        fetch_font
        if ! ready; then
            stage .tools/ui-sim/tests/zz-coverage.lua
            LIMIT=600 sim yes no run-tests BattleBuddy > "$OUT/setup.log" 2>&1 || tail -20 "$OUT/setup.log"
        fi
        ready || die "setup failed, read $OUT/setup.log"
        echo "ready"
        ;;
    test)
        require_ready
        run_tests
        ;;
    shots)
        require_ready
        draw "$@"
        ;;
esac
