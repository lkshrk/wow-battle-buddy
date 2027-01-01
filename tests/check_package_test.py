import stat
import subprocess
import sys
import tempfile
import unittest
import warnings
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "support"))

import kit  # noqa: E402

SCRIPT = str(kit.ROOT / "scripts" / "check-package.py")
VERSION = "v1.2.3"
SOURCE = {
    "BattleBuddy.toc": "## Interface: 120100\n## Version: @project-version@\n\nA.lua\nScript\\B.lua\n",
    "A.lua": "local a = 1\n",
    "Script/B.lua": "local b = 1\n",
    "Bindings.xml": "<Bindings/>\n",
    "LICENSE": "license\n",
    "Licenses/PBS-LICENSE.md": "pbs license\n",
}


CHANGELOG = "# What's new\n"


def packaged(name, text, version):
    # The packager writes CRLF into text files and leaves LICENSE alone.
    if name.endswith((".lua", ".md", ".toc", ".xml")):
        return text.replace("@project-version@", version).replace("\n", "\r\n")
    return text


def good_entries(version=VERSION):
    files = dict(SOURCE, **{"CHANGELOG.md": CHANGELOG})
    return {"BattleBuddy/" + name: packaged(name, text, version) for name, text in files.items()}


class CheckPackageTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.tmp = Path(tmp.name)
        self.source = self.tmp / "source"
        for name, text in SOURCE.items():
            path = self.source / "BattleBuddy" / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text, encoding="utf-8")
        (self.source / "CHANGELOG.md").write_text(CHANGELOG, encoding="utf-8")
        kit.git(self.source, "init", "-q")
        kit.git(self.source, "add", "-A")

    def zip(self, entries, name="BattleBuddy-%s.zip" % VERSION):
        path = self.tmp / name
        with zipfile.ZipFile(path, "w") as archive:
            archive.writestr("BattleBuddy/", "")
            for entry, data in entries.items():
                archive.writestr(entry, data)
        return path

    def check(self, path, version=VERSION):
        args = [sys.executable, "-I", SCRIPT, str(path), "--source", str(self.source)]
        if version:
            args += ["--version", version]
        return subprocess.run(args, capture_output=True, text=True, env=kit.env())

    def assert_rejected(self, path, message, version=VERSION):
        result = self.check(path, version)
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn(message, result.stderr)

    def test_good_zip_passes(self):
        result = self.check(self.zip(good_entries()))
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_branch_build_passes_without_an_expected_version(self):
        result = self.check(self.zip(good_entries("9f41a2b"), "BattleBuddy-9f41a2b.zip"), version=None)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_missing_files_are_rejected(self):
        for name in SOURCE:
            with self.subTest(name=name):
                entries = good_entries()
                del entries["BattleBuddy/" + name]
                self.assert_rejected(self.zip(entries), "missing file: " + name)

    def test_missing_changelog_is_rejected(self):
        entries = good_entries()
        del entries["BattleBuddy/CHANGELOG.md"]
        self.assert_rejected(self.zip(entries), "missing file: CHANGELOG.md")

    def test_toc_entry_without_a_file_is_rejected(self):
        entries = good_entries()
        entries["BattleBuddy/BattleBuddy.toc"] += "Gone.lua\n"
        self.assert_rejected(self.zip(entries), "TOC lists a missing file: Gone.lua")

    def test_empty_licence_is_rejected(self):
        entries = good_entries()
        entries["BattleBuddy/LICENSE"] = ""
        self.assert_rejected(self.zip(entries), "empty file: LICENSE")

    def test_licence_dropped_from_the_source_is_rejected(self):
        for name in ("LICENSE", "Licenses/PBS-LICENSE.md"):
            with self.subTest(name=name):
                kit.git(self.source, "rm", "-q", "--cached", "BattleBuddy/" + name)
                entries = good_entries()
                del entries["BattleBuddy/" + name]
                self.assert_rejected(self.zip(entries), "missing licence: " + name)
                kit.git(self.source, "add", "-A")

    def test_changed_contents_are_rejected(self):
        toc = packaged("BattleBuddy.toc", SOURCE["BattleBuddy.toc"], VERSION)
        cases = {
            "emptied Lua": ("A.lua", ""),
            "garbage Lua": ("Script/B.lua", "\x00garbage("),
            "TOC cut to one entry": ("BattleBuddy.toc", toc.replace("Script\\B.lua\r\n", "")),
            "other Interface": ("BattleBuddy.toc", toc.replace("120100", "11508")),
            "other bindings": ("Bindings.xml", "<Bindings></Bindings>\r\n"),
            "other changelog": ("CHANGELOG.md", "# Old news\r\n"),
            "other licence": ("LICENSE", "another license\n"),
            "rewritten licence": ("LICENSE", "license\r\n"),
        }
        for case, (name, text) in cases.items():
            with self.subTest(case=case):
                entries = good_entries()
                self.assertNotEqual(entries["BattleBuddy/" + name], text)
                entries["BattleBuddy/" + name] = text
                self.assert_rejected(self.zip(entries), "content differs from the source: " + name)

    def test_dev_files_are_rejected(self):
        for extra in ("BattleBuddy/tests/a_test.lua", "BattleBuddy/.luacheckrc", "BattleBuddy/AGENTS.md"):
            with self.subTest(extra=extra):
                entries = good_entries()
                entries[extra] = "x"
                self.assert_rejected(self.zip(entries), "unexpected file: " + extra[len("BattleBuddy/"):])

    def test_leftover_folder_is_rejected(self):
        entries = good_entries()
        entries["BattleBuddy/docs/"] = ""
        self.assert_rejected(self.zip(entries), "unexpected folder: docs/")

    def test_files_outside_the_addon_folder_are_rejected(self):
        for extra in ("README.md", "Other/Other.toc", "BattleBuddy/../escape.lua"):
            with self.subTest(extra=extra):
                entries = good_entries()
                entries[extra] = "x"
                self.assert_rejected(self.zip(entries), "entry outside the BattleBuddy folder: " + extra)

    def test_symlink_is_rejected(self):
        path = self.zip(good_entries())
        link = zipfile.ZipInfo("BattleBuddy/Link.lua")
        link.external_attr = (stat.S_IFLNK | 0o777) << 16
        with zipfile.ZipFile(path, "a") as archive:
            archive.writestr(link, "A.lua")
        self.assert_rejected(path, "symlink: BattleBuddy/Link.lua")

    def test_duplicate_entry_is_rejected(self):
        path = self.zip(good_entries())
        with warnings.catch_warnings():
            warnings.simplefilter("ignore", UserWarning)
            with zipfile.ZipFile(path, "a") as archive:
                archive.writestr("BattleBuddy/A.lua", "x")
        self.assert_rejected(path, "duplicate entry: BattleBuddy/A.lua")

    def test_unsubstituted_token_is_rejected(self):
        entries = good_entries()
        entries["BattleBuddy/BattleBuddy.toc"] = SOURCE["BattleBuddy.toc"]
        self.assert_rejected(self.zip(entries), "unsubstituted keyword in BattleBuddy.toc", version=None)

    def test_wrong_version_is_rejected(self):
        path = self.zip(good_entries("v1.2.2"), "BattleBuddy-v1.2.2.zip")
        self.assert_rejected(path, "TOC version is v1.2.2, expected v1.2.3")

    def test_zip_name_without_the_version_is_rejected(self):
        self.assert_rejected(self.zip(good_entries(), "BattleBuddy-9f41a2b.zip"), "does not match TOC version")

    def test_not_a_zip_is_rejected(self):
        path = self.tmp / "BattleBuddy-v1.2.3.zip"
        path.write_text("not a zip", encoding="utf-8")
        self.assert_rejected(path, "check-package:")

    def test_source_without_addon_files_is_rejected(self):
        kit.git(self.source, "rm", "-q", "-r", "--cached", "BattleBuddy")
        self.assert_rejected(self.zip(good_entries()), "no tracked files")


if __name__ == "__main__":
    unittest.main()
