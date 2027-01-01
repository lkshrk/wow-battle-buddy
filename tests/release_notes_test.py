import importlib.util
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "support"))

import kit  # noqa: E402

SCRIPT = str(kit.ROOT / "scripts" / "release-notes.py")
spec = importlib.util.spec_from_file_location("release_notes", SCRIPT)
notes = importlib.util.module_from_spec(spec)
spec.loader.exec_module(notes)


class RenderTest(unittest.TestCase):
    def test_feat_and_fix_titles_are_the_entries(self):
        out = notes.render(
            ["feat(queue): add the leveling queue (#7)\n", "fix(teams): keep team names (#9)\n", "feat: search pets\n"]
        )
        self.assertEqual(
            out,
            "# What's new\n\n## Features\n\n- Add the leveling queue\n- Search pets\n\n## Bug fixes\n\n- Keep team names\n",
        )

    def test_only_the_first_letter_is_uppercased(self):
        out = notes.render(["feat: import PBS scripts\n"])
        self.assertEqual(out, "# What's new\n\n## Features\n\n- Import PBS scripts\n")

    def test_only_the_trailing_pr_number_is_removed(self):
        out = notes.render(["fix: handle (#3) in names (#9)\n"])
        self.assertEqual(out, "# What's new\n\n## Bug fixes\n\n- Handle (#3) in names\n")

    def test_body_lines_are_ignored(self):
        body = "\n\n* feat: sub commit\n\n- Detail.\n- Fixed: review finding.\n\n* fix: review fix\n"
        self.assertEqual(notes.render(["feat: one entry (#3)" + body]), "# What's new\n\n## Features\n\n- One entry\n")

    def test_breaking_change_marker_still_counts(self):
        out = notes.render(["feat!: drop old teams\n", "fix(store)!: migrate data\n"])
        self.assertEqual(out, "# What's new\n\n## Features\n\n- Drop old teams\n\n## Bug fixes\n\n- Migrate data\n")

    def test_other_titles_are_left_out(self):
        types = ("build", "chore", "ci", "docs", "refactor", "style", "test", "perf", "revert", "feature")
        titles = ["%s(x): hidden" % kind for kind in types] + ["chore!: hidden", "Build the Teams panel"]
        titles += ['Revert "feat: hidden"']
        self.assertEqual(notes.render([title + "\n\n- Hidden.\n" for title in titles]), "# What's new\n")

    def test_skip_trailer_drops_the_commit(self):
        out = notes.render(["feat: tool\n\nRelease-Notes: skip \nSigned-off-by: x\n", "feat: kept\n"])
        self.assertEqual(out, "# What's new\n\n## Features\n\n- Kept\n")

    def test_skip_counts_beside_any_trailer(self):
        trailers = "Release-Notes: skip\nRefs: XXX-1\nBREAKING CHANGE: saved teams move\n"
        self.assertEqual(notes.render(["feat: tool\n\n" + trailers]), "# What's new\n")

    def test_skip_counts_above_the_co_author_block_of_a_squash(self):
        co_author = "Co-authored-by: A <a@example.invalid>\n"
        for appended in (co_author, "---------\n\n" + co_author, "---------\n\n" + co_author + co_author):
            with self.subTest(appended=appended):
                message = "feat: tool (#4)\n\n* feat: tool\n\nRelease-Notes: skip\n\n" + appended
                self.assertEqual(notes.render([message]), "# What's new\n")

    def test_skip_trailer_of_an_earlier_commit_keeps_the_pull_request(self):
        earlier = "* feat: tool\n\nRelease-Notes: skip\n\n* feat: the change"
        for ending in ("\n", "\n\nWhy it changed.\n", "\n\n---------\n\nCo-authored-by: A <a@example.invalid>\n"):
            with self.subTest(ending=ending):
                out = notes.render(["feat: kept (#5)\n\n" + earlier + ending])
                self.assertEqual(out, "# What's new\n\n## Features\n\n- Kept\n")

    def test_skip_line_outside_the_trailers_does_not_drop_the_commit(self):
        out = notes.render(["feat: kept\n\nRelease-Notes: skip\nis how to hide a commit.\n"])
        self.assertEqual(out, "# What's new\n\n## Features\n\n- Kept\n")


class ScriptTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.repo = Path(tmp.name)
        kit.git(self.repo, "init", "-q", "-b", "main")
        kit.commit(self.repo, "start")

    def script(self, *args):
        return subprocess.run(
            [sys.executable, "-I", SCRIPT, *args], cwd=self.repo, capture_output=True, text=True, env=kit.env()
        )

    def changelog(self):
        return (self.repo / "CHANGELOG.md").read_text(encoding="utf-8")

    def test_without_a_release_tag_exits_2_and_writes_nothing(self):
        kit.git(self.repo, "tag", "1.0.0")
        result = self.script()
        self.assertEqual(result.returncode, 2, result.stdout)
        self.assertFalse((self.repo / "CHANGELOG.md").exists())

    def test_writes_only_what_came_after_the_last_tag(self):
        kit.commit(self.repo, "feat: old\n\n- Old.")
        kit.git(self.repo, "tag", "v0.9.0")
        kit.commit(self.repo, "feat: also old\n\n- Also old.")
        kit.git(self.repo, "tag", "v0.10.0")
        kit.commit(self.repo, "feat: new")
        self.assertEqual(self.script().returncode, 0)
        self.assertEqual(self.changelog(), "# What's new\n\n## Features\n\n- New\n")

    def test_merge_commits_are_left_out(self):
        kit.git(self.repo, "tag", "v0.1.0")
        kit.git(self.repo, "checkout", "-q", "-b", "side")
        kit.commit(self.repo, "feat: side")
        kit.git(self.repo, "checkout", "-q", "main")
        kit.commit(self.repo, "feat: main")
        kit.git(self.repo, "merge", "-q", "--no-ff", "-m", "feat: merged", "side")
        self.assertEqual(self.script().returncode, 0)
        self.assertEqual(self.changelog(), "# What's new\n\n## Features\n\n- Side\n- Main\n")

    def test_check_detects_a_stale_file(self):
        kit.git(self.repo, "tag", "v0.1.0")
        kit.commit(self.repo, "feat: a\n\n- One.")
        self.assertEqual(self.script("--check").returncode, 1)
        self.assertEqual(self.script().returncode, 0)
        self.assertEqual(self.script("--check").returncode, 0)
        kit.commit(self.repo, "feat: b\n\n- Two.")
        result = self.script("--check")
        self.assertEqual(result.returncode, 1)
        self.assertIn("CHANGELOG.md is stale", result.stdout)


if __name__ == "__main__":
    unittest.main()
