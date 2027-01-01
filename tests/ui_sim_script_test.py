import fcntl
import os
import shutil
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
PROGRAM = "wow-ui-sim-v0.1.42-linux-x86_64"
RUNNER = {"CI": "true", "GITHUB_ACTIONS": "true", "RUNNER_ENVIRONMENT": "github-hosted"}
CONTROLLED = ("CI", "GITHUB_ACTIONS", "RUNNER_ENVIRONMENT", "BB_UI_SIM_UNSANDBOXED", "BB_UI_SIM_LIMIT", "WOW_ROOT", "WOW_DIR")


class UiSimScriptTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.tmp = Path(folder.name)
        self.root = self.tmp / "cache"
        self.record = self.tmp / "record"
        self.fake(self.root / PROGRAM / "wow-sim", "direct")
        self.fake(self.tmp / "bin" / "bwrap", "sandbox")
        interface = self.root / "home/.cache/wow-ui-sim/blizzard-ui/retail/AddOns"
        interface.mkdir(parents=True)
        (interface / ".wow-ui-sim-blizzard-ui-complete").write_text("ok\n")

    def fake(self, path, name):
        path.parent.mkdir(parents=True)
        path.write_text('#!/bin/sh\necho %s "$@" >> "%s"\nexit 1\n' % (name, self.record))
        path.chmod(0o755)

    def checkout(self, name):
        copy = self.tmp / name
        for folder in ("scripts", ".tools", "BattleBuddy"):
            shutil.copytree(REPO / folder, copy / folder)
        subprocess.run(["git", "init", "-q", str(copy)], check=True)
        return copy

    def environment(self, extra):
        env = {key: value for key, value in os.environ.items() if key not in CONTROLLED}
        env["PATH"] = "%s:%s" % (self.tmp / "bin", env["PATH"])
        env["BB_UI_SIM_DIR"] = str(self.root)
        env["WOW_ROOT"] = str(self.tmp / "game")
        env.update(extra)
        return env

    def start(self, checkout, command="test", **env):
        return subprocess.Popen(["bash", str(checkout / "scripts/ui-sim.sh"), command], env=self.environment(env),
                                stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)

    def run_script(self, checkout, command="test", **env):
        process = self.start(checkout, command, **env)
        out, err = process.communicate(timeout=60)
        return process.returncode, out + err

    def calls(self):
        return self.record.read_text().splitlines() if self.record.exists() else []

    def ran_as(self, **env):
        self.record.unlink(missing_ok=True)
        status, output = self.run_script(self.tmp / "one", **env)
        self.assertNotEqual(status, 0, output)
        self.assertTrue(self.calls(), output)
        return self.calls()[0].split()[0]

    def test_only_a_github_hosted_runner_or_an_opt_in_runs_without_the_sandbox(self):
        self.checkout("one")
        self.assertEqual(self.ran_as(), "sandbox")
        self.assertEqual(self.ran_as(CI="true"), "sandbox")
        self.assertEqual(self.ran_as(CI="true", GITHUB_ACTIONS="true"), "sandbox")
        self.assertEqual(self.ran_as(CI="true", GITHUB_ACTIONS="true", RUNNER_ENVIRONMENT="self-hosted"), "sandbox")
        self.assertEqual(self.ran_as(**RUNNER), "direct")
        self.assertEqual(self.ran_as(BB_UI_SIM_UNSANDBOXED="1"), "direct")

    def test_shots_refuses_to_run_without_the_sandbox(self):
        status, output = self.run_script(self.checkout("one"), "shots", BB_UI_SIM_UNSANDBOXED="1")
        self.assertNotEqual(status, 0)
        self.assertIn("needs the sandbox", output)
        self.assertEqual(self.calls(), [])

    def staged(self, call):
        words = call.split()
        return Path(words[words.index("/addons") - 1])

    def test_each_checkout_stages_its_own_addon(self):
        folders = []
        for name in ("one", "two"):
            copy = self.checkout(name)
            with open(copy / "BattleBuddy/Config.lua", "a") as handle:
                handle.write("-- from %s\n" % name)
            self.record.unlink(missing_ok=True)
            self.run_script(copy)
            folders.append(self.staged(self.calls()[0]))
        self.assertNotEqual(folders[0], folders[1])
        self.assertIn("-- from one", (folders[0] / "BattleBuddy/Config.lua").read_text())
        self.assertIn("-- from two", (folders[1] / "BattleBuddy/Config.lua").read_text())

    def test_a_second_run_waits_for_the_one_holding_the_cache(self):
        copy = self.checkout("one")
        with open(self.root / "lock", "w") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            process = self.start(copy)
            time.sleep(2)
            self.assertIsNone(process.poll(), "the run did not wait")
            self.assertEqual(self.calls(), [])
        out, err = process.communicate(timeout=60)
        self.assertIn("waiting for another run", err)
        self.assertTrue(self.calls(), out + err)


if __name__ == "__main__":
    unittest.main()
