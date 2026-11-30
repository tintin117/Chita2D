"""Builds the charcoal UI sheet from the pack's blue-and-gold one (same layout). Run from the project root."""
from PIL import Image

SRC = "assets/ui/ornate/royal_blue_sheet.png"
OUT = "assets/ui/ornate/charcoal_sheet%s.png"
NAVY, GOLD, BLUE = (32, 42, 66), (255, 215, 135), (53, 76, 135)


def ramp(navy, gold, blue):
    return {NAVY: navy, GOLD: gold, BLUE: blue}


# deep shadow / edge / face. The edge is lifted from the pack's #292929 so frames still read over the game world.
BASE = ramp((10, 10, 14), (116, 116, 122), (41, 41, 45))
# (x0, y0, x1, y1) on the 1x sheet; the first hit wins, everything else uses BASE.
REGIONS = [
    ((180, 0, 232, 90), ramp((52, 52, 58), (236, 234, 228), (128, 128, 134))),   # lit button: bone, for hover / focus
    ((182, 219, 227, 225), ramp((10, 10, 14), (206, 204, 198), (74, 74, 82))),   # slider fill
    ((132, 138, 180, 145), ramp((10, 10, 14), (255, 255, 255), (74, 74, 82))),   # slider fill, lit
    ((198, 100, 210, 118), ramp((10, 10, 14), (236, 234, 228), (128, 128, 134))),  # grabber
    ((112, 98, 232, 234), ramp((10, 10, 14), (176, 176, 180), (74, 74, 82))),    # tracks, scrollbar, dividers
    ((290, 0, 430, 95), ramp((10, 10, 14), (196, 196, 200), (86, 86, 94))),      # arrows: read on dark and on bone
    ((255, 140, 380, 210), ramp((10, 10, 14), (116, 116, 122), (116, 116, 122))),  # flourishes
]

sheet = Image.open(SRC).convert("RGBA")
pixels = sheet.load()
for y in range(sheet.height):
    for x in range(sheet.width):
        r, g, b, a = pixels[x, y]
        if not a:
            continue
        colours = next((c for (x0, y0, x1, y1), c in REGIONS if x0 <= x < x1 and y0 <= y < y1), BASE)
        pixels[x, y] = colours[(r, g, b)] + (a,)   # KeyError: the source sheet gained a colour
sheet.save(OUT % "")
sheet.resize((sheet.width * 2, sheet.height * 2), Image.NEAREST).save(OUT % "_2x")
