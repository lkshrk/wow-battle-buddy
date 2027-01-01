#!/usr/bin/env python3
"""Usage: ui-sim-lint.py <shot log> ...
Lists layout problems in the frame dumps that scripts/ui-sim.sh shots writes.
Exits 1 only when a picture is missing, empty or was drawn with a Lua error."""
import re
import sys
from pathlib import Path

ROW = re.compile(r'\[FontString\].*? text="(\d+\\t.*)" font=')
ERROR = re.compile(r"^(?:\[exec-lua\] error|(?:\[[^\]]*\] )?Lua [Ee]rror): .*", re.M)
SQUASHED = 24


def number(value):
    try:
        return float(value)
    except ValueError:
        return 0.0


def load(log):
    return [row.replace("\\t", "\t").replace('\\"', '"').split("\t") for row in ROW.findall(log)]


def text_box(cells, box):
    left, bottom, width, height, _ = box
    shown = min(number(cells[11]) or width, width or 1e9)
    offset = {"LEFT": 0, "RIGHT": width - shown}.get(cells[4], (width - shown) / 2)
    tall = min(number(cells[13]) or height, height or 1e9)
    return left + offset, bottom + (height - tall) / 2, shown, tall


def clipped(box, clip):
    """The part of a box its scroll area lets through."""
    if not clip:
        return box
    x, y = max(box[0], clip[0]), max(box[1], clip[1])
    return x, y, min(box[0] + box[2], clip[0] + clip[2]) - x, min(box[1] + box[3], clip[1] + clip[3]) - y


def visible(box, clip):
    return not clip or min(clipped(box, clip)[2:]) > 0


def text_problems(texts, frames):
    placed = []
    for cells, box, root in texts:
        if box[4] <= 0.05:
            continue
        needs = number(cells[12]) or number(cells[11])
        if box[2] > 0 and needs > box[2] + 1 and number(cells[13]) <= number(cells[14]) * 1.6:
            yield f"cut-off text: {cells[10][:50]!r} needs {needs:.0f}, has {box[2]:.0f}"
        if 0 < box[2] < SQUASHED and needs > box[2] * 2:
            yield f"squashed text: {cells[10][:50]!r} needs {needs:.0f}, has {box[2]:.0f}"
        x, y, w, h = text_box(cells, box)
        clip = frames.get(int(cells[2]))
        if visible((x, y, w, h), clip):
            placed.append((cells, *clipped((x, y, w, h), clip)))
        outer = frames.get(root)
        if cells[2] == "0" and outer:
            left, bottom, width, height, _ = outer
            if x < left - 1 or x + w > left + width + 1 or y < bottom - 1 or y + h > bottom + height + 1:
                yield f"outside the window: {cells[10][:50]!r}"
    for i, (cells, x, y, w, h) in enumerate(placed):
        for other, x2, y2, w2, h2 in placed[i + 1:]:
            across = min(x + w, x2 + w2) - max(x, x2)
            down = min(y + h, y2 + h2) - max(y, y2)
            if across > 2 and down > 3:
                yield f"text overlap: {cells[10][:28]!r} / {other[10][:28]!r} by {across:.0f}x{down:.0f}"


def line_problems(textures):
    lines = []
    for left, bottom, width, height, alpha in textures:
        if alpha <= 0.05:
            continue
        if height <= 2.1 and width > 60:
            lines.append(("horizontal", bottom, left, left + width))
        elif width <= 2.1 and height > 60:
            lines.append(("vertical", left, bottom, bottom + height))
    seen = set()
    for i, (kind, at, start, end) in enumerate(lines):
        for kind2, at2, start2, end2 in lines[i + 1:]:
            gap = abs(at - at2)
            key = (kind, round(min(at, at2)), round(max(at, at2)))
            if kind == kind2 and 0.6 < gap <= 7 and min(end, end2) - max(start, start2) > 60 and key not in seen:
                seen.add(key)
                yield f"two parallel lines {gap:.0f} px apart ({kind} at {min(at, at2):.0f})"


def lint(path):
    """(what makes the picture unusable, layout problems)"""
    log = Path(path).read_text(errors="replace")
    broken = ERROR.findall(log)
    if not Path(path).with_suffix(".png").exists():
        broken.append("no picture; read the log")
    rows = load(log)
    if not rows:
        return broken + ["no window drawn; read the log"], []
    frames, roots, texts, textures = {}, {}, [], []
    for cells in rows:
        cells += [""] * (15 - len(cells))
        if cells[3] == "E":
            broken.append("Lua error: " + cells[4])
            continue
        box = [number(cell) for cell in cells[5:10]]
        if cells[3] == "F":
            frame = int(cells[0])
            frames[frame] = box
            roots[frame] = roots.get(int(cells[1]), frame)
        elif cells[3] == "T":
            texts.append((cells, box, roots.get(int(cells[1]))))
        else:
            textures.append((box, int(cells[2])))
    lines = [box for box, clip in textures if visible(box, frames.get(clip))]
    return broken, list(text_problems(texts, frames)) + list(line_problems(lines))


def main(paths):
    status = 0
    for path in paths:
        broken, layout = lint(path)
        status = 1 if broken else status
        found = broken + layout
        print(f"== {Path(path).stem}: {'ok' if not found else len(found)}")
        for problem in found[:12]:
            print("  ", problem)
    return status


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
