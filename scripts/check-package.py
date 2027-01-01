"""Validate the packaged zip: python3 -I scripts/check-package.py <zip> [--version vX.Y.Z]."""
import argparse
import re
import stat
import subprocess
import sys
import zipfile
from pathlib import Path

ADDON = "BattleBuddy"
PREFIX = ADDON + "/"
TOC = ADDON + ".toc"
LICENCES = ("LICENSE", "Licenses/PBS-LICENSE.md")
ROOT_FILES = {"CHANGELOG.md"}
# The packager writes these with CRLF and substitutes keywords; it copies every other file as it is.
TEXT_SUFFIXES = (".lua", ".md", ".toc", ".txt", ".xml")
KEYWORD = re.compile(rb"@project-[a-z-]+@")


def source_files(source):
    out = subprocess.run(
        ["git", "-C", str(source), "ls-files", "-z", "--", ADDON], capture_output=True, check=True
    ).stdout.decode()
    return {name[len(PREFIX):] for name in out.split("\0") if name}


def differs(source, name, data, version):
    path = Path(source) / name if name in ROOT_FILES else Path(source) / ADDON / name
    original = path.read_bytes()
    if name.endswith(TEXT_SUFFIXES):
        data, original = (text.replace(b"\r\n", b"\n") for text in (data, original))
        if version:
            original = original.replace(b"@project-version@", version.encode())
    return data != original


def toc_entries(text):
    lines = (line.strip() for line in text.splitlines())
    return [line.replace("\\", "/") for line in lines if line and not line.startswith("#")]


def problems(path, source, version=None):
    found = []
    tracked = source_files(source)
    if not tracked:
        return ["no tracked files under %s in %s" % (ADDON, source)]
    with zipfile.ZipFile(path) as archive:
        broken = archive.testzip()
        if broken:
            return ["corrupt entry: %s" % broken]
        files, folders, seen = {}, [], set()
        for info in archive.infolist():
            name = info.filename
            if name in seen:
                found.append("duplicate entry: %s" % name)
            seen.add(name)
            if not name.startswith(PREFIX) or ".." in name.split("/") or "\\" in name:
                found.append("entry outside the %s folder: %s" % (ADDON, name))
            elif stat.S_ISLNK(info.external_attr >> 16):
                found.append("symlink: %s" % name)
            elif info.is_dir():
                folders.append(name[len(PREFIX):])
            else:
                files[name[len(PREFIX):]] = archive.read(info)

    expected = tracked | ROOT_FILES
    found += ["missing file: %s" % name for name in sorted(expected - set(files))]
    found += ["unexpected file: %s" % name for name in sorted(set(files) - expected)]
    found += [
        "unexpected folder: %s" % folder
        for folder in folders
        if folder and not any(name.startswith(folder) for name in expected)
    ]
    found += ["empty file: %s" % name for name in (*LICENCES, "CHANGELOG.md") if files.get(name) == b""]
    found += ["missing licence: %s" % name for name in LICENCES if name not in files]
    found += ["unsubstituted keyword in %s" % name for name, data in sorted(files.items()) if KEYWORD.search(data)]

    toc = files.get(TOC, b"").decode("utf-8-sig")
    match = re.search(r"^## Version:[ \t]*(\S+)[ \t]*\r?$", toc, re.M)
    packaged = match.group(1) if match else None
    found += [
        "content differs from the source: %s" % name
        for name in sorted(expected & set(files))
        if differs(source, name, files[name], packaged)
    ]

    if TOC not in files:
        found.append("missing TOC: %s" % TOC)
        return found
    entries = toc_entries(toc)
    if not entries:
        found.append("TOC lists no files")
    found += ["TOC lists a missing file: %s" % name for name in entries if name not in files]
    if not packaged:
        found.append("TOC has no ## Version")
        return found
    if version is not None and packaged != version:
        found.append("TOC version is %s, expected %s" % (packaged, version))
    if Path(path).name != "%s-%s.zip" % (ADDON, packaged):
        found.append("zip name %s does not match TOC version %s" % (Path(path).name, packaged))
    return found


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("zip")
    ap.add_argument("--version")
    ap.add_argument("--source", default=Path(__file__).resolve().parents[1])
    args = ap.parse_args(argv)
    try:
        found = problems(args.zip, args.source, args.version)
    except (OSError, UnicodeError, zipfile.BadZipFile, subprocess.CalledProcessError) as e:
        found = [str(e)]
    for problem in found:
        print("check-package: %s" % problem, file=sys.stderr)
    if found:
        return 1
    print("check-package: %s ok" % args.zip)
    return 0


if __name__ == "__main__":
    sys.exit(main())
