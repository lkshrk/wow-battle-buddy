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
    def test_splits_features_and_fixes(self):
        out = notes.render(["Find pets\n\n- One.\n- Two.\n", "Teams\n\n- Fixed: Three.\n", "Queue\n\n- Four.\n"])
        self.assertEqual(out, "# What's new\n\n## Features\n\n- One.\n- Two.\n- Four.\n\n## Bug fixes\n\n- Three.\n")

    def test_fix_commits_are_bug_fixes(self):
        out = notes.render(["fix(teams): keep names (#9)\n\n- Names stay.\n", "fix!: x\n\n- Y.\n"])
        self.assertEqual(out, "# What's new\n\n## Bug fixes\n\n- Names stay.\n- Y.\n")

    def test_internal_commit_types_are_left_out(self):
        types = ("build", "chore", "ci", "docs", "refactor", "style", "test")
        msgs = ["%s(x): internal\n\n- Hidden %s.\n" % (kind, kind) for kind in types]
        self.assertEqual(notes.render(msgs), "# What's new\n")

    def test_skip_trailer_drops_the_commit(self):
        out = notes.render(["feat: tool\n\n- Internal.\n\nRelease-Notes: skip \n", "feat: x\n\n- Three.\n"])
        self.assertEqual(out, "# What's new\n\n## Features\n\n- Three.\n")

    def test_only_dash_bullets_and_no_trailers_are_printed(self):
        out = notes.render(["feat: x\n\nProse.\n\n* feat: sub commit\n\n- Three.\n\nSigned-off-by: x\n"])
        self.assertEqual(out, "# What's new\n\n## Features\n\n- Three.\n")

    def test_mixed_final_paragraph_is_body(self):
        _, body, trailers = notes.split("x\n\n- Three.\n\nNote: keep this\nmore text\n")
        self.assertEqual(trailers, [])
        self.assertEqual(body[-2:], ["Note: keep this", "more text"])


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
        kit.commit(self.repo, "feat: new\n\n- New.")
        self.assertEqual(self.script().returncode, 0)
        self.assertEqual(self.changelog(), "# What's new\n\n## Features\n\n- New.\n")

    def test_merge_commits_are_left_out(self):
        kit.git(self.repo, "tag", "v0.1.0")
        kit.git(self.repo, "checkout", "-q", "-b", "side")
        kit.commit(self.repo, "feat: side\n\n- S.")
        kit.git(self.repo, "checkout", "-q", "main")
        kit.commit(self.repo, "feat: main\n\n- M.")
        kit.git(self.repo, "merge", "-q", "--no-ff", "-m", "Merge side\n\n- Merged.", "side")
        self.assertEqual(self.script().returncode, 0)
        self.assertNotIn("Merged", self.changelog())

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
