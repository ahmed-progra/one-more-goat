"""Builds the Latin and Arabic pixel fonts with their widths from art_src/font.txt and font_ar.txt. Needs Pillow."""
import json
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
lines = (ROOT / "art_src/font.txt").read_text().splitlines()
glyphs = []
for i in range(0, len(lines), 8):
    rows = [line.split() for line in lines[i + 1:i + 8]]
    for n, char in enumerate(lines[i]):
        glyph = [row[n] for row in rows]
        assert len({len(r) for r in glyph}) == 1, char
        glyphs.append((char, glyph))
sheet = Image.new("RGBA", (6 * len(glyphs), 7))
for n, (_, glyph) in enumerate(glyphs):
    for y, row in enumerate(glyph):
        for x, c in enumerate(row):
            if c == "#":
                sheet.putpixel((n * 6 + x, y), (255, 255, 255, 255))
sheet.save(ROOT / "assets/font.png")
(ROOT / "assets/font.json").write_text(json.dumps({c: [n, len(g[0])] for n, (c, g) in enumerate(glyphs)}))

# Arabic: a shape is drawn once in art_src/font_ar.txt, the dots and hamzas are added per letter.
text = (ROOT / "art_src/font_ar.txt").read_text(encoding="utf-8")
text = "\n".join(line for line in text.splitlines() if not line.startswith(";"))
shapes, marks, arabic = {}, {}, {}
for head, *rows in (block.splitlines() for block in text.strip().split("\n\n")):
    kind, *head = head.split()
    if kind == "shape":
        columns = list(zip(*(row.split() for row in rows), strict=True))
        assert len(rows) == 13 and len(columns) == len(head[1]) and all(len({len(r) for r in c}) == 1 for c in columns), head
        shapes[head[0]] = dict(zip(head[1], columns))
    elif kind == "mark":
        marks[head[0]] = (head[1], rows)
    else:
        for *parts, letter in (row.split() for row in rows):
            for form, grid in ((f, g) for part in parts if part in shapes for f, g in shapes[part].items()):
                if letter + form in arabic: # noon and beh share the tooth, but each has its own tail
                    continue
                wide = len(grid[0])
                inked = {(x, y) for y, row in enumerate(grid) for x, c in enumerate(row) if c == "#"}
                for where, mark in (marks[part] for part in parts if part not in shapes):
                    (left, top), = ((x, y) for y, row in enumerate(grid) for x, c in enumerate(row) if c == {"above": "a", "below": "b"}[where])
                    left -= len(mark[0]) // 2
                    top -= len(mark) - 1 if where == "above" else 0
                    inked |= {(left + x, top + y) for y, row in enumerate(mark) for x, c in enumerate(row) if c == "#"}
                assert all(0 <= x < wide and 0 <= y < 13 for x, y in inked), (letter, form, "does not fit its cell")
                assert form in "02" or (wide - 1, 8) in inked, (letter, form, "does not reach the right edge")
                assert form in "01" or (0, 8) in inked, (letter, form, "does not reach the left edge")
                arabic[letter + form] = (wide, inked)
cell = max(wide for wide, _ in arabic.values())
sheet = Image.new("RGBA", (cell * len(arabic), 13))
for n, (_, inked) in enumerate(arabic.values()):
    for x, y in inked:
        sheet.putpixel((n * cell + x, y), (255, 255, 255, 255))
sheet.save(ROOT / "assets/font_ar.png")
(ROOT / "assets/font_ar.json").write_text(json.dumps(
    {"cell": [cell, 13], "glyphs": {key: [n, wide] for n, (key, (wide, _)) in enumerate(arabic.items())}}, ensure_ascii=False), encoding="utf-8")
