import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "support"))

import kit  # noqa: E402

SCRIPT = str(kit.ROOT / "scripts" / "release.sh")
PASSED = ["completed success 7"]
FAKE_GH = """#!/usr/bin/env bash
echo "$*" >> "$GH_LOG"
git --git-dir="$ORIGIN" tag -l >> "$TAGS_SEEN"
head -n1 "$ANSWERS"
tail -n +2 "$ANSWERS" > "$ANSWERS.rest"
mv "$ANSWERS.rest" "$ANSWERS"
"""


class ReleaseScriptTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.tmp = Path(tmp.name)
        self.origin = self.tmp / "origin.git"
        self.work = self.tmp / "work"
        kit.git(self.tmp, "init", "-q", "--bare", "-b", "main", str(self.origin))
        kit.git(self.tmp, "clone", "-q", str(self.origin), str(self.work))
        kit.git(self.work, "checkout", "-q", "-B", "main")
        kit.commit(self.work, "one")
        kit.git(self.work, "tag", "v1.2.3")
        kit.git(self.work, "push", "-q", "origin", "main", "v1.2.3")
        self.head = kit.commit(self.work, "two")
        kit.executable(self.tmp / "tools" / "gh", FAKE_GH)

    def release(self, arg="patch", polls=PASSED, confirm="y"):
        answers = self.tmp / "answers"
        answers.write_text("".join(line + "\n" for line in polls), encoding="utf-8")
        env = kit.env(
            {
                "BATTLEBUDDY_CI_POLL": "0",
                "ORIGIN": str(self.origin),
                "TAGS_SEEN": str(self.tmp / "tags-seen"),
                "GH_LOG": str(self.tmp / "gh.log"),
                "ANSWERS": str(answers),
            }
        )
        env["PATH"] = "%s:%s" % (self.tmp / "tools", env["PATH"])
        return subprocess.run(
            ["bash", SCRIPT, arg], cwd=self.work, env=env, input=confirm + "\n",
            capture_output=True, text=True, timeout=60,
        )

    def tags(self, repo):
        return kit.git(repo, "tag", "-l").split()

    def assert_tagged(self, result, tag):
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.tags(self.origin), ["v1.2.3", tag])
        self.assertEqual(kit.git(self.origin, "rev-parse", tag + "^{commit}"), self.head)

    def assert_no_tag(self, result, message):
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn(message, result.stderr)
        self.assertEqual(self.tags(self.origin), ["v1.2.3"])
        self.assertEqual(self.tags(self.work), ["v1.2.3"])

    def test_tags_only_after_ci_passes(self):
        result = self.release(polls=["", "in_progress  7", "completed success 7"])
        self.assert_tagged(result, "v1.2.4")
        self.assertEqual((self.tmp / "tags-seen").read_text().split(), ["v1.2.3"] * 3)
        self.assertEqual(kit.git(self.origin, "rev-parse", "main"), self.head)
        call = (self.tmp / "gh.log").read_text().splitlines()[0]
        self.assertIn("--workflow check.yml --event push --branch main --commit " + self.head, call)

    def test_failed_ci_leaves_no_tag(self):
        result = self.release(polls=["completed failure 7"])
        self.assert_no_tag(result, "nothing was tagged")
        self.assertIn("gh run rerun 7 --failed", result.stderr)

    def test_minor_bump(self):
        self.assert_tagged(self.release("minor"), "v1.3.0")

    def test_major_bump(self):
        self.assert_tagged(self.release("major"), "v2.0.0")

    def test_explicit_version_gets_the_v_prefix(self):
        self.assert_tagged(self.release("1.5.0"), "v1.5.0")

    def test_declined_confirmation_pushes_nothing(self):
        before = kit.git(self.origin, "rev-parse", "main")
        result = self.release(confirm="n")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(kit.git(self.origin, "rev-parse", "main"), before)
        self.assertEqual(self.tags(self.origin), ["v1.2.3"])

    def test_version_ci_would_not_release_is_refused(self):
        self.assert_no_tag(self.release("v1.3.0-beta"), "is not vX.Y.Z")

    def test_existing_tag_is_refused(self):
        self.assert_no_tag(self.release("v1.2.3"), "already exists")

    def test_other_branch_is_refused(self):
        kit.git(self.work, "checkout", "-q", "-b", "side")
        self.assert_no_tag(self.release(), "releases are cut from main")


if __name__ == "__main__":
    unittest.main()
