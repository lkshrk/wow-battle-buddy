import importlib.util
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("ui_sim_coverage", ROOT / "scripts" / "ui-sim-coverage.py")
coverage = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(coverage)


class UiSimCoverageTest(unittest.TestCase):
    def test_ui_files_are_those_that_draw(self):
        self.assertTrue(coverage.is_ui('local row = CreateFrame("Button", nil, parent)'))
        self.assertTrue(coverage.is_ui('local label = parent:CreateFontString(nil, "OVERLAY")'))
        self.assertFalse(coverage.is_ui('local events = CreateFrame("Frame")'))

    def test_the_addon_has_ui_files(self):
        files = coverage.ui_files()
        self.assertIn("Window.lua", files)
        self.assertNotIn("Queue.lua", files)

    def test_ran_functions_are_read_per_file(self):
        log = "BBRAN Window.lua:4\nBBRAN Script/Parser.lua:9\nBBRAN Window.lua:8\nnoise BBRAN x.lua:1\n"
        self.assertEqual(coverage.ran(log), {"Window.lua": {4, 8}, "Script/Parser.lua": {9}})

    def test_a_mostly_unused_file_fails(self):
        found = coverage.problems({"A.lua": 0.4, "B.lua": 0.5}, {})
        self.assertEqual(len(found), 1)
        self.assertIn("A.lua", found[0])

    def test_an_exception_allows_a_low_share_until_it_is_not_needed(self):
        self.assertEqual(coverage.problems({"A.lua": 0.1}, {"A.lua": "reason"}), [])
        self.assertIn("remove its exception", coverage.problems({"A.lua": 0.9}, {"A.lua": "reason"})[0])

    def test_an_exception_for_no_ui_file_fails(self):
        self.assertIn("Gone.lua", coverage.problems({}, {"Gone.lua": "reason"})[0])


if __name__ == "__main__":
    unittest.main()
