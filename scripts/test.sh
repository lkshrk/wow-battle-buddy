#!/usr/bin/env bash
# Usage: scripts/test.sh   (runs every tests/*_test.lua and tests/*_test.py)
# Off Linux it leaves out the files in linux_only, and says so.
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

# scripts/ui-sim.sh is Linux only, and so are the tests that run it.
linux_only=(tests/ui_sim_script_test.py)
for t in "${linux_only[@]}"; do
    [[ -f "$t" ]] || { echo "test.sh: $t is listed as Linux only but does not exist" >&2; exit 1; }
done
system="$(uname -s)" && [[ -n "$system" ]] || { echo "test.sh: uname -s failed, cannot tell which system this is" >&2; exit 1; }
left_out=0
if [[ "$system" != Linux ]]; then
    kept=()
    for t in "${python[@]}"; do
        case " ${linux_only[*]} " in
            *" $t "*) echo "test.sh: not Linux, left out $t"; left_out=$((left_out + 1)) ;;
            *) kept+=("$t") ;;
        esac
    done
    # bash 3.2 calls an empty array unbound.
    python=(${kept[@]+"${kept[@]}"})
fi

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
for t in ${python[@]+"${python[@]}"}; do run "$t" python3 -IB "$t"; done
note=""
(( left_out == 0 )) || note=", $left_out left out"
echo "tests: $(( ${#lua[@]} + ${#python[@]} )) files, $failed failed$note"
(( failed == 0 ))
