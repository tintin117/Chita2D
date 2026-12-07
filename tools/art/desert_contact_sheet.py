"""Contact sheets for the 2D Desert Fantasy pack's Environment/Sprites: one PNG per category, one row per family
(Wall A, Wall B, ...), each piece drawn once (its _S facing) and labelled with its number, so "Wall K14" can be found
by eye. Every piece in a sheet shares one scale and one crop, so relative sizes stay true.

    python tools/art/desert_contact_sheet.py "<pack>/Environment/Sprites" [out_dir]

out_dir defaults to tools/art/desert_sheets (Godot-ignored, reference only).
"""
import os
import re
import sys
from collections import defaultdict

from PIL import Image, ImageDraw, ImageFont

SRC = sys.argv[1]
OUT = sys.argv[2] if len(sys.argv) > 2 else os.path.join(os.path.dirname(__file__), "desert_sheets")
SCALE = 0.5          # 256 px canvas -> 128 px before cropping
LABEL_W, LABEL_H, PAD = 110, 18, 6
WRAP = 24            # a family longer than this continues on the next row (Misc B has 65)
BG, CELL_BG, INK = (52, 52, 58), (112, 112, 118), (235, 235, 235)
NAMED = re.compile(r"^(.+?) ([A-Z]+)(\d+)_S\.png$")    # "Wall K14_S.png" -> Wall, K, 14
SHADOW = re.compile(r"^(Shadow)()(\d+)_S\.png$")       # "Shadow7_S.png" has no family letter

font = ImageFont.load_default(14)
groups = defaultdict(lambda: defaultdict(list))         # category -> family -> [(number, file)]
for f in os.listdir(SRC):
    m = NAMED.match(f) or SHADOW.match(f)
    if m:
        cat, fam, num = m.groups()
        groups[cat][fam].append((int(num), f))
    elif f.lower().endswith(".png") and not re.search(r"_[NEW]\.png$", f):
        groups["Other"][""].append((0, f))              # one-offs with no facings: FirePlace, Torch East, ...

os.makedirs(OUT, exist_ok=True)
open(os.path.join(OUT, ".gdignore"), "w").close()
for cat, fams in sorted(groups.items()):
    imgs = {f: Image.open(os.path.join(SRC, f)).convert("RGBA") for fam in fams.values() for _, f in fam}
    boxes = [im.getbbox() for im in imgs.values() if im.getbbox()]
    crop = (min(b[0] for b in boxes), min(b[1] for b in boxes), max(b[2] for b in boxes), max(b[3] for b in boxes))
    cw, ch = round((crop[2] - crop[0]) * SCALE), round((crop[3] - crop[1]) * SCALE)
    rows = [(fam, i, sorted(fams[fam])[i:i + WRAP]) for fam in sorted(fams) for i in range(0, len(fams[fam]), WRAP)]
    cols = max(len(r[2]) for r in rows)
    sheet = Image.new("RGBA", (LABEL_W + cols * (cw + PAD) + PAD, len(rows) * (ch + LABEL_H + PAD) + PAD), BG)
    draw = ImageDraw.Draw(sheet)
    for r, (fam, start, pieces) in enumerate(rows):
        y = PAD + r * (ch + LABEL_H + PAD)
        if start == 0:
            draw.text((PAD, y + ch // 2), f"{cat} {fam}".strip(), fill=INK, font=font)
        for c, (num, f) in enumerate(pieces):
            x = LABEL_W + c * (cw + PAD)
            draw.rectangle((x, y, x + cw - 1, y + ch - 1), fill=CELL_BG)
            piece = imgs[f].crop(crop).resize((cw, ch), Image.LANCZOS)
            sheet.alpha_composite(piece, (x, y))
            draw.text((x + 2, y + ch + 1), f"{fam}{num}" if cat != "Other" else f[:-4][:16], fill=INK, font=font)
    path = os.path.join(OUT, f"{cat}.png")
    sheet.convert("RGB").save(path)
    print(f"{path}  {sum(len(v) for v in fams.values())} pieces, {sheet.width}x{sheet.height}")
