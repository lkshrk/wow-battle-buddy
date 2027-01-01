import contextlib
import importlib.util
import io
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("ui_sim_lint", ROOT / "scripts" / "ui-sim-lint.py")
lint = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(lint)

WINDOW = (1, 0, 0, "F", "Frame", 0, 0, 400, 300, 1, "Window")


def text(words, left, width, needs, bottom=100):
    return (0, 1, 0, "T", "LEFT", left, bottom, width, 14, 1, words, min(needs, width), needs, 12, 12)


def log(*rows):
    return "".join('  "x" [FontString] (1x1) visible text="%s" font="F"\n' % "\\t".join(map(str, row)) for row in rows)


def run(content, picture=True):
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder) / "journal.log"
        path.write_text(content)
        if picture:
            path.with_suffix(".png").write_bytes(b"png")
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            status = lint.main([str(path)])
        return status, out.getvalue()


class UiSimLintTest(unittest.TestCase):
    def test_a_clean_picture_is_ok(self):
        status, out = run(log(WINDOW, text("Teams", 10, 100, 40)))
        self.assertEqual(status, 0)
        self.assertIn("journal: ok", out)

    def test_layout_problems_are_listed_without_failing(self):
        status, out = run(log(WINDOW, text("A long team name", 10, 50, 120), text("Over it", 20, 80, 40),
                              text("Astray", 390, 80, 60, bottom=20)))
        self.assertEqual(status, 0)
        for problem in ("cut-off text", "text overlap", "outside the window"):
            self.assertIn(problem, out)

    def test_parallel_lines_are_listed(self):
        line = lambda bottom: (0, 1, 0, "X", "ARTWORK", 10, bottom, 200, 1, 1, "line")
        self.assertIn("two parallel lines", run(log(WINDOW, line(50), line(53)))[1])

    def test_a_picture_that_was_not_drawn_fails(self):
        self.assertEqual(run("nothing\n")[0], 1)
        self.assertEqual(run(log(WINDOW), picture=False)[0], 1)

    def test_a_lua_error_fails(self):
        status, out = run(log(WINDOW, (0, 0, 0, "E", "Window.lua:1: boom")))
        self.assertEqual(status, 1)
        self.assertIn("boom", out)
        self.assertEqual(run("Lua error: boom\n" + log(WINDOW))[0], 1)
        self.assertEqual(run("[exec-lua] error: Lua error: (string):3: boom\n" + log(WINDOW))[0], 1)


if __name__ == "__main__":
    unittest.main()
