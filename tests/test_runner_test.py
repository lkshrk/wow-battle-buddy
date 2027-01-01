import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

RUNNER = Path(__file__).resolve().parents[1] / "scripts" / "test.sh"
LINUX_ONLY = "tests/ui_sim_script_test.py"
FILES = ("tests/a_test.lua", "tests/b_test.py", "tests/ui_sim_check_test.py", LINUX_ONLY)


class TestRunnerTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.project = Path(folder.name)
        for sub in ("scripts", "tests", "bin"):
            (self.project / sub).mkdir()
        shutil.copy(RUNNER, self.project / "scripts" / "test.sh")
        for name in FILES:
            (self.project / name).write_text("")

    def run_on(self, system, body=None):
        uname = self.project / "bin" / "uname"
        uname.write_text("#!/bin/sh\n%s\n" % (body if body is not None else "echo " + system))
        uname.chmod(0o755)
        env = dict(os.environ, PATH="%s:%s" % (uname.parent, os.environ["PATH"]))
        result = subprocess.run(["bash", str(self.project / "scripts" / "test.sh")], env=env, capture_output=True, text=True)
        ran = [line.split()[1] for line in result.stdout.splitlines() if line.startswith(("ok ", "FAIL "))]
        return result.returncode, sorted(ran), result.stdout + result.stderr

    def test_linux_runs_every_file(self):
        status, ran, output = self.run_on("Linux")
        self.assertEqual((status, ran), (0, sorted(FILES)), output)
        self.assertNotIn("left out", output)

    def test_another_system_leaves_out_the_simulator_script_tests_only_and_names_them(self):
        status, ran, output = self.run_on("Darwin")
        self.assertEqual((status, ran), (0, sorted(set(FILES) - {LINUX_ONLY})), output)
        self.assertIn("test.sh: not Linux, left out %s\n" % LINUX_ONLY, output)
        self.assertIn("1 left out", output)

    def test_an_unknown_system_fails_instead_of_leaving_tests_out(self):
        for body in ("exit 1", "exit 0", "echo", "echo Linux; exit 1"):
            with self.subTest(body):
                status, ran, output = self.run_on(None, body)
                self.assertNotEqual(status, 0, output)
                self.assertNotIn("left out", output)
                self.assertIn("cannot tell which system this is", output)

    def test_a_failing_test_still_fails_on_another_system(self):
        (self.project / "tests" / "b_test.py").write_text("raise SystemExit(1)\n")
        status, _, output = self.run_on("Darwin")
        self.assertEqual(status, 1, output)

    def test_a_listed_file_that_is_gone_fails(self):
        (self.project / LINUX_ONLY).unlink()
        for system in ("Linux", "Darwin"):
            status, _, output = self.run_on(system)
            self.assertEqual(status, 1, output)
            self.assertIn(LINUX_ONLY, output)


if __name__ == "__main__":
    unittest.main()
