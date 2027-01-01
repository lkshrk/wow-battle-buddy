import importlib.util
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[1] / "scripts" / "ui-sim-check.py"
PASSED = """Failed during loading: 0
Loaded with Lua errors during loading: 0
Running 3 test file(s) from /addons/BattleBuddy/tests
  \x1b[32m✓\x1b[0m 00-kit.lua (0 tests)
  \x1b[32m✓\x1b[0m journal.lua (2 tests)
  \x1b[32m✓\x1b[0m pets.lua (1 tests)

3 tests, \x1b[32m3 passed\x1b[0m, \x1b[31m0 failed\x1b[0m
"""
FILES = ("journal.lua", "pets.lua")


def check(log, files=FILES):
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder) / "test.log"
        path.write_text(log, encoding="utf-8")
        return subprocess.run([sys.executable, "-I", str(SCRIPT), str(path), *files], capture_output=True, text=True)


class UiSimCheckTest(unittest.TestCase):
    def assert_fails(self, log, words, files=FILES):
        result = check(log, files)
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn(words, result.stderr)

    def test_a_clean_run_passes_and_says_how_many_ran(self):
        result = check(PASSED)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("3 tests passed", result.stdout)

    def test_a_failed_test_fails(self):
        self.assert_fails(PASSED.replace("3 passed", "2 passed").replace("0 failed", "1 failed"), "1 failed")

    def test_a_run_without_a_summary_fails(self):
        self.assert_fails(PASSED.split("\n3 tests")[0], "no test summary")

    def test_a_run_of_no_tests_fails(self):
        log = "Failed during loading: 0\nLoaded with Lua errors during loading: 0\n0 tests, 0 passed, 0 failed\n"
        self.assert_fails(log, "ran no test")

    def test_a_file_that_ran_no_test_fails(self):
        self.assert_fails(PASSED.replace("pets.lua (1 tests)", "pets.lua (0 tests)"), "pets.lua: ran no test")

    def test_a_file_that_was_not_run_fails(self):
        self.assert_fails(PASSED, "teams.lua: ran no test", (*FILES, "teams.lua"))

    def test_a_file_with_a_failed_test_is_not_called_empty(self):
        log = PASSED.replace("\x1b[32m✓\x1b[0m pets.lua (1 tests)", "\x1b[31m✗\x1b[0m pets.lua > rows").replace(
            "3 passed", "2 passed").replace("0 failed", "1 failed")
        result = check(log)
        self.assertEqual(result.returncode, 1)
        self.assertNotIn("ran no test", result.stderr)

    def test_no_test_files_fails(self):
        self.assert_fails(PASSED, "no test files", ())

    def test_an_error_while_loading_the_addon_fails(self):
        self.assert_fails(PASSED.replace("during loading: 0\nRunning", "during loading: 1\nRunning"), "during loading")

    def test_a_missing_load_summary_fails(self):
        self.assert_fails(PASSED.replace("Failed during loading: 0\n", ""), "Failed during loading: 0")

    def test_an_error_no_test_saw_fails(self):
        for line in (
            "Lua error: /addons/BattleBuddy/Window.lua:4: boom",
            "Lua error: [OnEvent] frame=#1 addon=BattleBuddy source=@/addons/BattleBuddy/Window.lua:1: boom",
            "[  1.2s] Lua Error: Blizzard_Collections/x.lua:1: boom",
        ):
            self.assert_fails(line + "\n" + PASSED, "boom")


class CanaryTest(unittest.TestCase):
    def run_canary(self, log):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "canary.log"
            path.write_text(log, encoding="utf-8")
            return subprocess.run([sys.executable, "-I", str(SCRIPT), "--canary", str(path)], capture_output=True, text=True)

    def lines(self, kinds):
        return "".join("Lua error: /addons/BattleBuddy/tests/canary.lua:1: CANARY[%s]\n" % kind for kind in kinds)

    def kinds(self):
        source = (SCRIPT.parents[1] / ".tools" / "ui-sim" / "canary.lua").read_text(encoding="utf-8")
        return re.findall(r'Boom\("([a-z-]+)"\)', source)

    def test_the_canary_file_raises_every_route_the_check_expects(self):
        spec = importlib.util.spec_from_file_location("ui_sim_check", SCRIPT)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        self.assertEqual(sorted(self.kinds()), sorted(module.CANARIES))

    def test_every_canary_in_an_error_line_passes(self):
        result = self.run_canary(self.lines(self.kinds()))
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_one_swallowed_canary_fails_and_is_named(self):
        for missing in self.kinds():
            result = self.run_canary(self.lines(kind for kind in self.kinds() if kind != missing))
            self.assertEqual(result.returncode, 1, missing)
            self.assertIn("CANARY[%s]" % missing, result.stderr)

    def test_a_marker_outside_an_error_line_does_not_count(self):
        log = self.lines(self.kinds()).replace("Lua error: ", "noise ")
        self.assertEqual(self.run_canary(log).returncode, 1)


if __name__ == "__main__":
    unittest.main()
