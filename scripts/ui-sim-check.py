#!/usr/bin/env python3
"""Usage: ui-sim-check.py <test log> <test file>...
       ui-sim-check.py --canary <canary log>
Fails unless every named file ran tests, all of them passed and the log shows no Lua error.
--canary fails unless the error raised through every callback route reached the log."""
import re
import sys
from pathlib import Path

ANSI = re.compile(r"\x1b\[[0-9;]*m")
LOADED = ("Failed during loading: 0", "Loaded with Lua errors during loading: 0")
ERROR = re.compile(r"^(?:\[[^\]]*\] )?Lua [Ee]rror: .*", re.M)
SUMMARY = re.compile(r"^(\d+) tests, (\d+) passed, (\d+) failed$", re.M)
FILE = re.compile(r"^\s*✓ (\S+) \((\d+) tests?\)$", re.M)
BROKEN = re.compile(r"^\s*✗ (\S+)", re.M)

CANARIES = (
    "hook", "method-hook", "widget-hook", "range", "secure-call", "secure-method", "registry", "registry-event",
    "addon-loaded", "addon-already-loaded", "row", "row-height", "scroll-callback", "menu", "menu-radio",
    "submenu-radio", "menu-tooltip", "menu-click", "dropdown", "event", "script", "hook-script", "timer",
)


def blind(log):
    errors = "\n".join(ERROR.findall(ANSI.sub("", log)))
    return ["an error raised as CANARY[%s] never reached the log" % kind
            for kind in CANARIES if "CANARY[%s]" % kind not in errors]


def report(found, passed):
    for problem in found:
        print("ui-sim: %s" % problem, file=sys.stderr)
    if found:
        return 1
    print("ui-sim: %s" % passed)
    return 0


def read(path):
    return Path(path).read_text(encoding="utf-8", errors="replace")


def problems(log, files):
    text = ANSI.sub("", log)
    if not files:
        return ["no test files named"]
    found = ["the log does not say %r" % line for line in LOADED if line not in text.splitlines()]
    found += list(dict.fromkeys(ERROR.findall(text)))[:10]
    summary = SUMMARY.search(text)
    if not summary:
        found.append("the run has no test summary")
    else:
        total, passed, failed = map(int, summary.groups())
        if not total:
            found.append("the simulator ran no test")
        elif failed or passed != total:
            found.append("%d of %d tests passed, %d failed" % (passed, total, failed))
    ran = {name: int(count) for name, count in FILE.findall(text)}
    broken = set(BROKEN.findall(text))
    found += ["%s: ran no test" % name for name in files if not ran.get(name) and name not in broken]
    return found


def main(argv):
    if len(argv) == 3 and argv[1] == "--canary":
        return report(blind(read(argv[2])), "%d callback routes report their errors" % len(CANARIES))
    if len(argv) < 2 or argv[1].startswith("-"):
        sys.exit(__doc__)
    log = read(argv[1])
    found = problems(log, argv[2:])
    passed = "" if found else "%s tests passed in %d files" % (SUMMARY.search(ANSI.sub("", log)).group(2), len(argv[2:]))
    return report(found, passed)


if __name__ == "__main__":
    sys.exit(main(sys.argv))
