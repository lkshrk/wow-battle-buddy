"""Write CHANGELOG.md from the commits since the last tag: python3 -I scripts/release-notes.py [--check]."""
import argparse
import os
import re
import subprocess
import sys
from pathlib import Path

TAG = re.compile(r"v\d+\.\d+\.\d+")
TRAILER = re.compile(r"^(Release-Notes|Signed-off-by|Co-authored-by|Reviewed-by|Acked-by|Fixes|Change-Id): ", re.I)
INTERNAL = re.compile(r"(build|chore|ci|docs|refactor|style|test)(\([^)]*\))?!?: ")
FIX = re.compile(r"fix(\([^)]*\))?!?: ")
SEPARATOR = "\x1e"
HEADER = "# What's new\n"
FIXED = "Fixed:"


class GitError(Exception):
    pass


def git(args, cwd):
    p = subprocess.run(["git", *args], cwd=cwd, capture_output=True, text=True)
    if p.returncode != 0:
        raise GitError(p.stderr.strip() or "git %s failed" % " ".join(args))
    return p.stdout.rstrip("\n")


def last_tag(cwd):
    for tag in git(["tag", "--merged", "HEAD", "--sort=-version:refname"], cwd).split("\n"):
        if TAG.fullmatch(tag):
            return tag
    raise GitError("no release tag found; write CHANGELOG.md by hand for the first release")


def messages(base, head, cwd):
    out = git(["log", "--reverse", "--no-merges", "--format=%B" + SEPARATOR, "%s..%s" % (base, head)], cwd)
    return [m.strip("\n") + "\n" for m in out.split(SEPARATOR) if m.strip()]


def split(message):
    subject, _, rest = message.strip("\n").partition("\n")
    lines = rest.split("\n")
    while lines and not lines[0].strip():
        lines.pop(0)
    while lines and not lines[-1].strip():
        lines.pop()
    start = len(lines)
    while start > 0 and lines[start - 1].strip():
        start -= 1
    trailers = []
    if start < len(lines) and all(TRAILER.match(x) for x in lines[start:]):
        trailers = [x.strip() for x in lines[start:]]
        lines = lines[:start]
    while lines and not lines[-1].strip():
        lines.pop()
    return subject, lines, trailers


def render(msgs):
    features, fixes = [], []
    for m in msgs:
        subject, body, trailers = split(m)
        if "Release-Notes: skip" in trailers or INTERNAL.match(subject):
            continue
        for line in body:
            if not line.startswith("- "):
                continue
            text = line[2:]
            if text.startswith(FIXED):
                fixes.append("- " + text[len(FIXED):].lstrip())
            elif FIX.match(subject):
                fixes.append(line)
            else:
                features.append(line)
    parts = []
    if features:
        parts.append("## Features\n\n" + "\n".join(features) + "\n")
    if fixes:
        parts.append("## Bug fixes\n\n" + "\n".join(fixes) + "\n")
    if not parts:
        return HEADER
    return HEADER + "\n" + "\n".join(parts)


def current(cwd):
    return render(messages(last_tag(cwd), "HEAD", cwd))


def stale(path, cwd):
    return not path.exists() or path.read_text(encoding="utf-8") != current(cwd)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args(argv)
    cwd = os.getcwd()
    try:
        path = Path(git(["rev-parse", "--show-toplevel"], cwd)) / "CHANGELOG.md"
        if args.check:
            if stale(path, cwd):
                print("CHANGELOG.md is stale; run python3 -I scripts/release-notes.py")
                return 1
            return 0
        path.write_text(current(cwd), encoding="utf-8")
    except GitError as e:
        print("error: %s" % e)
        return 2
    print("wrote %s" % path)
    return 0


if __name__ == "__main__":
    sys.exit(main())
