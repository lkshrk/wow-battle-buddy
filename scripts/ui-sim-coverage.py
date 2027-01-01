#!/usr/bin/env python3
"""Usage: ui-sim-coverage.py <test log> [--list]
Fails when the simulator tests leave a UI file mostly unused. --list prints every UI file's share."""
import re
import subprocess
import sys
from pathlib import Path

ADDON = Path(__file__).resolve().parents[1] / "BattleBuddy"
LEAST = 0.5
UI_CODE = re.compile(r"\bCreate(FontString|Texture)\(|\bCreateFrame\(\"(Button|CheckButton|EditBox|ScrollFrame|Slider)\"")
FUNCTION = re.compile(r"^function <.*:(\d+),\d+>", re.M)
RAN = re.compile(r"^BBRAN (.+\.lua):(\d+)$", re.M)
# file: (share it must keep, why it cannot reach LEAST)
EXCEPTIONS = {
    "BattlePanel.lua": (0.4, "its battle half needs pets in a battle, which the simulator cannot supply"),
}


def is_ui(source):
    return bool(UI_CODE.search(source))


def ui_files():
    listed = subprocess.run(
        ["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard", "--", "*.lua"],
        check=True, capture_output=True, text=True, cwd=ADDON,
    ).stdout.split("\0")
    return sorted(name for name in listed if name and (ADDON / name).is_file()
                  and is_ui((ADDON / name).read_text(encoding="utf-8")))


def functions(name):
    listing = subprocess.run(["luac5.1", "-l", "-p", name], check=True, capture_output=True, text=True, cwd=ADDON).stdout
    return {int(line) for line in FUNCTION.findall(listing)}


def ran(log):
    found = {}
    for name, line in RAN.findall(log):
        found.setdefault(name, set()).add(int(line))
    return found


def shares(names, log):
    used, result = ran(log), {}
    for name in names:
        known = functions(name)
        if known:
            result[name] = len(known & used.get(name, set())) / len(known)
    return result


def problems(share, exceptions):
    found = []
    for name, value in sorted(share.items()):
        if name in exceptions:
            floor = exceptions[name][0]
            if value >= LEAST:
                found.append("%s: %d%% covered, remove its exception" % (name, value * 100))
            elif value < floor:
                found.append("%s: %d%% covered, below its floor of %d%%" % (name, value * 100, floor * 100))
        elif value < LEAST:
            found.append("%s: the simulator tests use only %d%% of its functions, at least %d%% needed"
                         % (name, value * 100, LEAST * 100))
    found += ["%s: has an exception but is no UI file" % name for name in sorted(exceptions) if name not in share]
    return found


def summary(share, exceptions):
    said = ["ui coverage: %d UI files" % len(share)]
    said += ["exception %s %d%% (floor %d%%): %s" % (name, share[name] * 100, floor * 100, why)
             for name, (floor, why) in sorted(exceptions.items())]
    return "; ".join(said)


def main(argv):
    logs = [arg for arg in argv[1:] if arg != "--list"]
    if len(logs) != 1:
        sys.exit(__doc__)
    log = Path(logs[0]).read_text(encoding="utf-8", errors="replace")
    if not RAN.search(log):
        sys.exit("ui coverage: the test log names no BattleBuddy function")
    share = shares(ui_files(), log)
    if "--list" in argv:
        for name, value in sorted(share.items(), key=lambda item: item[1]):
            print("%3d%% %s" % (value * 100, name))
    found = problems(share, EXCEPTIONS)
    if found:
        sys.exit("ui coverage:\n  " + "\n  ".join(found))
    print(summary(share, EXCEPTIONS))


if __name__ == "__main__":
    main(sys.argv)
