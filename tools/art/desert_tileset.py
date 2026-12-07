"""Builds the paintable HD desert TileSet (scenes/levels/desert_tileset.tres) from the art already cut into assets/desert:
  source 0  ground.png   128 px cells (sand, textured, dark sand, paving, water, planks; 4 turns each)
  source 1  overlay.png  128 px cells (dirt, dry grass, green grass, flowers, mounds, foam)
  source 2  props_atlas.png, packed here from assets/desert/props/*.png (256 px canvases, foot at (128, 208))
Isometric 128 x 64, diamond-down like iso_tileset.tres: draw the layers at scale 0.5 and cells match the arenas' grid.
Empty atlas cells get no tile, so the palette shows only real art. Run from the project root after adding a prop.
"""
import glob
import os

from PIL import Image

ART = "assets/desert/"
OUT = "scenes/levels/desert_tileset.tres"
COLS = 10   # props atlas columns
PLANTS = ("palm", "bush", "agave", "drygrass", "fern", "sprouts")   # props drawn with plant_sway.tres (wind)

props = sorted(glob.glob(ART + "props/*.png"))
rows = -(-len(props) // COLS)
atlas = Image.new("RGBA", (COLS * 256, rows * 256))
for i, f in enumerate(props):
    atlas.paste(Image.open(f).convert("RGBA"), ((i % COLS) * 256, (i // COLS) * 256))
atlas.save(ART + "props_atlas.png")
with open(ART + "props_atlas.txt", "w", newline="\n") as h:   # which prop is where, for finding one by name
    h.write("".join(f"{i % COLS},{i // COLS} {os.path.basename(f)[:-4]}\n" for i, f in enumerate(props)))


swaying = {(i % COLS, i // COLS) for i, f in enumerate(props) if os.path.basename(f).startswith(PLANTS)}


def tiles(png, cell, origin_y, sway=()):
    img = Image.open(png).convert("RGBA")
    out = []
    for y in range(img.height // cell):
        for x in range(img.width // cell):
            if img.crop((x * cell, y * cell, (x + 1) * cell, (y + 1) * cell)).getbbox():
                out += [f"{x}:{y}/0 = 0", f"{x}:{y}/0/texture_origin = Vector2i(0, {origin_y})"]
                if (x, y) in sway:
                    out.append(f'{x}:{y}/0/material = ExtResource("sway")')
    return "\n".join(out)


# texture_origin lifts the art so the tile's top-face centre (128 px cells: y 80) or a prop's foot (256: y 208) sits on
# the cell centre; Props then y-sort by their foot.
sources = [("ground.png", 128, 16), ("overlay.png", 128, 16), ("props_atlas.png", 256, 80)]
text = '[gd_resource type="TileSet" format=3]\n\n'
for i, (png, _, _) in enumerate(sources):
    text += f'[ext_resource type="Texture2D" path="res://{ART}{png}" id="{i}"]\n'
text += '[ext_resource type="Material" path="res://scenes/levels/plant_sway.tres" id="sway"]\n'
for i, (png, cell, oy) in enumerate(sources):
    text += (f'\n[sub_resource type="TileSetAtlasSource" id="src{i}"]\ntexture = ExtResource("{i}")\n'
             f"texture_region_size = Vector2i({cell}, {cell})\n{tiles(ART + png, cell, oy, swaying if i == 2 else ())}\n")
text += "\n[resource]\ntile_shape = 1\ntile_layout = 5\ntile_size = Vector2i(128, 64)\n"
text += "".join(f'sources/{i} = SubResource("src{i}")\n' for i in range(len(sources)))
with open(OUT, "w", newline="\n") as h:
    h.write(text)
print(f"{OUT}: {len(props)} props in a {COLS}x{rows} atlas")
