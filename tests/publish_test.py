import hashlib
import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "support"))

import kit  # noqa: E402

COMMIT = "a" * 40
RUNS_PATH = "repos/o/r/actions/workflows/check.yml/runs"
FAKE_GH = """#!/usr/bin/env python3
import json, os, subprocess, sys
args = sys.argv[1:]
with open(os.environ["GH_LOG"], "a") as log:
    log.write(json.dumps(args) + "\\n")
state = json.loads(os.environ["GH_STATE"])


def fail(status, message):
    print(json.dumps({"message": message, "status": str(status)}))
    sys.exit("gh: %s (HTTP %d)" % (message, status))


if args[:2] == ["release", "create"]:
    sys.exit(0)
path = next(a for a in args if a.startswith("repos/"))
if path.startswith("repos/o/r/commits/"):
    ref = path[len("repos/o/r/commits/"):]
    # The live API resolves tags/<name> only for lightweight tags.
    if ref.startswith("tags/"):
        tag = state["tags"].get(ref[len("tags/"):])
        tag = None if tag and tag["annotated"] else tag
    else:
        tag = state["tags"].get(ref[len("refs/tags/"):] if ref.startswith("refs/tags/") else ref)
    if tag is None:
        fail(422, "No commit found for SHA: " + ref)
    data = {"sha": tag["commit"]}
elif path == "repos/o/r/actions/workflows/check.yml/runs":
    # gh turns a request with fields into a POST unless told otherwise.
    if "-f" in args and "--method GET" not in " ".join(args):
        fail(404, "Not Found")
    data = {"workflow_runs": state["runs"]}
else:
    fail(404, "Not Found")
jq = ["jq", "-r", args[args.index("--jq") + 1]]
sys.exit(subprocess.run(jq, input=json.dumps(data), text=True).returncode)
"""


def run(number, status="completed", conclusion="success"):
    return {"run_number": number, "status": status, "conclusion": conclusion}


class PublishTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.tmp = Path(tmp.name)
        (self.tmp / "scripts").mkdir()
        shutil.copy(kit.ROOT / "scripts" / "publish.sh", self.tmp / "scripts")
        self.notes = self.tmp / "CHANGELOG.md"
        self.notes.write_text("# What's new\n", encoding="utf-8")
        self.dist = self.tmp / "dist"
        self.dist.mkdir()
        self.zip = self.dist / "BattleBuddy-v1.2.3.zip"
        self.zip.write_bytes(b"the checked zip")
        self.sha = hashlib.sha256(self.zip.read_bytes()).hexdigest()
        self.sum = self.dist / (self.zip.name + ".sha256")
        self.sum.write_text("%s  %s\n" % (self.sha, self.zip.name), encoding="utf-8")
        kit.executable(self.tmp / "tools" / "gh", FAKE_GH)
        self.log = self.tmp / "gh.log"

    def publish(self, tag="v1.2.3", tagged=COMMIT, runs=None, annotated=True, tags=None):
        if tags is None:
            tags = {"v1.2.3": {"commit": tagged, "annotated": annotated}}
        state = {"tags": tags, "runs": [run(1)] if runs is None else runs}
        env = kit.env(
            {
                "TAG": tag,
                "COMMIT": COMMIT,
                "SHA256": self.sha,
                "GITHUB_REPOSITORY": "o/r",
                "GH_STATE": json.dumps(state),
                "GH_LOG": str(self.log),
            }
        )
        env["PATH"] = "%s:%s" % (self.tmp / "tools", env["PATH"])
        return subprocess.run(
            ["bash", str(self.tmp / "scripts" / "publish.sh"), "dist"],
            cwd=self.tmp, capture_output=True, text=True, env=env,
        )

    def calls(self):
        if not self.log.exists():
            return []
        return [json.loads(line) for line in self.log.read_text(encoding="utf-8").splitlines()]

    def assert_refused(self, result, message):
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn(message, result.stderr)
        self.assertNotIn(["release", "create"], [call[:2] for call in self.calls()])

    def test_publishes_the_checked_zip_and_its_checksum(self):
        result = self.publish()
        self.assertEqual(result.returncode, 0, result.stderr)
        create = self.calls()[-1]
        self.assertEqual(
            create[:5],
            ["release", "create", "v1.2.3", "dist/BattleBuddy-v1.2.3.zip", "dist/BattleBuddy-v1.2.3.zip.sha256"],
        )
        self.assertIn("--verify-tag", create)
        self.assertEqual(Path(create[create.index("--notes-file") + 1]).resolve(), self.notes.resolve())
        runs = next(call for call in self.calls() if RUNS_PATH in call)
        for field in ("head_sha=" + COMMIT, "branch=main", "event=push"):
            self.assertIn(field, runs)

    def test_publishes_for_a_lightweight_tag(self):
        result = self.publish(annotated=False)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.calls()[-1][:3], ["release", "create", "v1.2.3"])

    def test_zip_changed_after_the_check_is_refused(self):
        self.zip.write_bytes(b"another zip")
        self.sum.write_text("%s  %s\n" % (hashlib.sha256(b"another zip").hexdigest(), self.zip.name))
        self.assert_refused(self.publish(), "is not the zip CI validated")

    def test_wrong_checksum_file_is_refused(self):
        self.sum.write_text("%s  %s\n" % ("0" * 64, self.zip.name))
        self.assert_refused(self.publish(), "does not match")

    def test_missing_checksum_file_is_refused(self):
        self.sum.unlink()
        self.assert_refused(self.publish(), "with its checksum")

    def test_missing_release_notes_are_refused(self):
        self.notes.unlink()
        self.assert_refused(self.publish(), "CHANGELOG.md is missing")

    def test_other_tag_format_is_refused(self):
        self.assert_refused(self.publish(tag="v1.2.3-beta"), "not a vX.Y.Z tag")

    def test_moved_tag_is_refused(self):
        self.assert_refused(self.publish(tagged="b" * 40), "but the zip was built from")

    def test_commit_without_a_main_run_is_refused(self):
        self.assert_refused(self.publish(runs=[]), "'missing none'")

    def test_failed_main_run_is_refused(self):
        self.assert_refused(self.publish(runs=[run(1, conclusion="failure")]), "'completed failure'")

    def test_running_main_run_is_refused(self):
        self.assert_refused(self.publish(runs=[run(1, "in_progress", None)]), "'in_progress none'")

    def test_newer_failure_supersedes_an_older_success(self):
        self.assert_refused(self.publish(runs=[run(2, conclusion="failure"), run(1)]), "'completed failure'")

    def test_github_api_error_is_refused(self):
        self.assert_refused(self.publish(tags={}), "HTTP 422")


if __name__ == "__main__":
    unittest.main()
