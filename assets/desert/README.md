Desert dressing art, cut from the purchased "2D Desert Fantasy tileset v1.0" (SmallScaleInt; standard commercial
license: use and modify in this game, never redistribute the raw files). Used by scripts/world/desert_skin.gd.

- ground.png: 128 x 128 cells, each the bottom-middle of a 256 x 256 tile canvas (x 64..192, y 128..256), so the tile's
  top-face centre (the pack's pivot 0.5, 0.18) sits at (64, 80). Rows: 0 sand, 1 textured sand, 2 dark sand,
  3 sandstone paving, 4 water, 5 wooden planks. Four turns (S, E, N, W) of each tile side by side.
- overlay.png: same cells; the ground overlays (orange dirt, dry grass, green grass: full, edge, corner, bits; flowers,
  mounds, shore foam). Layout and the measured lean of each edge piece: OV and LEAN in desert_skin.gd.
- props/: whole 256 x 256 canvases (the object stands on (128, 208)), named for what they are.
- anim/fire, anim/torch, anim/windmill, ripple1, ripple2: frame folders (0001.png, 0003.png, ...).
- npc/: the pack's NPC1-3 Idle / Idle2 / Walk sheets (8 rows of facings x 15 frames of 128 px).
- props_atlas.png: every props/ canvas packed 10 to a row for desert_tileset.tres (source 2); props_atlas.txt lists
  which prop is in which cell. Rebuilt by tools/art/desert_tileset.py.
