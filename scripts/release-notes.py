"""Write CHANGELOG.md from the commits since the last tag: python3 -I scripts/release-notes.py [--check]."""
import argparse
import os
import re
import subprocess
import sys
from pathlib import Path

TAG = re.compile(r"v\d+\.\d+\.\d+")
TRAILER = re.compile(r"(?:[A-Za-z][A-Za-z0-9-]*|BREAKING CHANGE): \S")
APPENDED = re.compile(r"-{3,}$|Co-authored-by: ", re.I)
ENTRY = re.compile(r"(feat|fix)(?:\([^)]*\))?!?: +(\S.*)")
PR_NUMBER = re.compile(r" \(#\d+\)$")
SEPARATOR = "\x1e"
HEADER = "# What's new\n"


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


def skipped(message):
    paragraphs = [
        [line.strip() for line in paragraph.split("\n")] for paragraph in re.split(r"\n\s*\n", message.strip())[1:]
    ]
    # A GitHub squash appends its co-author block below the message's own trailers.
    while paragraphs and all(APPENDED.match(line) for line in paragraphs[-1]):
        paragraphs.pop()
    last = paragraphs[-1] if paragraphs else []
    return "Release-Notes: skip" in last and all(TRAILER.match(line) for line in last)


def render(msgs):
    features, fixes = [], []
    for message in msgs:
        entry = ENTRY.match(message.split("\n", 1)[0])
        if not entry or skipped(message):
            continue
        kind, title = entry.groups()
        title = PR_NUMBER.sub("", title.rstrip())
        (fixes if kind == "fix" else features).append("- " + title[0].upper() + title[1:])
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
