extends RefCounted
## Builds scenes/levels/gauntlet.tscn, the obstacle race track, from Oasis Camp's layers (its HD desert TileSet, water
## shader and grade). Run once; afterwards the scene is an ordinary painted level: edit it in the editor like any other
## (docs/iso_level_editing.md). Rerunning this overwrites those edits.
## Run it through the override.cfg harness (it needs the project's autoloads): an autoload that calls
## `preload("res://tools/levels/build_gauntlet.gd").build()` and quits.
##
## The track, start to finish (world px; widths are half-widths on the 2:1 floor, see Terrain.inside):
##   Start plaza > Reed Road (reeds, quicksand) > CP1 > Geyser Causeway (narrow planks, 3 geysers) > CP2 >
##   Fire Corridor > CP3 > Island Hop (dash the gaps) or the Long Way round > CP4 > Final Road (the Sand Cut shortcut
##   across the water, or the loop) > FINISH.

const TEMPLATE := "res://scenes/levels/oasis_camp.tscn"
const OUT := "res://scenes/levels/gauntlet.tscn"
const PROP := "res://scenes/levels/iso_prop.tscn"
const SWAY := preload("res://scenes/levels/plant_sway.tres")
const FEATURE := preload("res://scripts/world/terrain_feature.gd")
const SAND := 0
const TEXTURED := 1
const DARK := 2
const PAVE := 3
const WATER := 4
const PLANK := 5

const START := Vector2(800, 2300)
const CP := [Vector2(2150, 1350), Vector2(4050, 1350), Vector2(5800, 2400), Vector2(5800, 3850), Vector2(2100, 3900)]

## [kind, a, b, half-width, ground row]; "disc" uses a only. Later shapes paint over earlier ones.
static func shapes() -> Array:
	var out: Array = [
		["seg", START, CP[0], 250.0, TEXTURED],              # Reed Road
		["seg", CP[0], CP[1], 150.0, PLANK],                 # Geyser Causeway (bots need >= 150 here)
		["seg", CP[1], CP[2], 190.0, DARK],                  # Fire Corridor
		["seg", CP[2], Vector2(7000, 3080), 150.0, SAND],    # the Long Way round the islands
		["seg", Vector2(7000, 3080), CP[3], 150.0, SAND],
		["seg", CP[3], Vector2(4300, 3850), 200.0, SAND],    # Final Road
		["seg", Vector2(4300, 3850), Vector2(3300, 4420), 180.0, TEXTURED],
		["seg", Vector2(3300, 4420), CP[4], 180.0, TEXTURED],
		["seg", Vector2(4300, 3850), CP[4], 80.0, DARK],     # the Sand Cut: shorter, narrow, slow
		["disc", START, START, 430.0, PAVE],
		["disc", CP[0], CP[0], 300.0, PAVE],
		["disc", CP[1], CP[1], 330.0, PAVE],
		["disc", CP[2], CP[2], 300.0, PAVE],
		["disc", CP[3], CP[3], 320.0, PAVE],
		["disc", CP[4], CP[4], 380.0, PAVE],
	]
	for i in 4:   # Island Hop: islands straight down from CP3 to CP4, gaps of about 140 px to dash over
		var at := Vector2(5800, 2720 + i * 280)
		out.append(["disc", at, at, 110.0, SAND])
	return out

static func floor_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := 0.0 if ab.length_squared() == 0.0 else clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	var d := p - (a + ab * t)
	return Vector2(d.x, d.y * 2.0).length()

## The ground row painted at `p`, or -1 for water.
static func row_at(p: Vector2) -> int:
	var row := -1
	for s: Array in shapes():
		if floor_dist(p, s[1], s[2]) <= s[3]:
			row = s[4]
	return row

static func build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1717
	var root: Node2D = (load(TEMPLATE) as PackedScene).instantiate()
	root.name = "Gauntlet"
	for layer in ["Water", "Foam", "Ground", "Trails", "Decor", "Grass", "Props"]:
		(root.get_node(layer) as TileMapLayer).clear()
	for holder in ["FreeProps", "Features", "Spawns"]:
		for c in root.get_node(holder).get_children():
			root.get_node(holder).remove_child(c)
			c.free()
	var ground: TileMapLayer = root.get_node("Ground")
	var water: TileMapLayer = root.get_node("Water")
	var foam: TileMapLayer = root.get_node("Foam")

	# ground: every cell whose centre is on the track
	var land := {}
	for y in range(0, 4992, 16):
		for x in range(0, 7800, 32):
			var c := ground.local_to_map(Vector2(x, y) / ground.scale)
			if land.has(c):
				continue
			var centre := ground.map_to_local(c) * ground.scale
			var row := row_at(centre)
			if row >= 0:
				land[c] = row
	for c: Vector2i in land:
		ground.set_cell(c, 0, Vector2i(rng.randi_range(0, 3), land[c]))
	# water everywhere (the shader draws the shallows along the ground), foam on the cells touching land
	var wet := {}
	for y in range(-200, 5200, 16):
		for x in range(-300, 8100, 32):
			var c := water.local_to_map((Vector2(x, y) - water.position) / water.scale)
			if wet.has(c):
				continue
			wet[c] = true
			water.set_cell(c, 0, Vector2i(rng.randi_range(0, 3), WATER))
			var centre := water.map_to_local(c) * water.scale + water.position
			if row_at(centre) < 0:
				for o: Vector2 in [Vector2(64, 0), Vector2(-64, 0), Vector2(0, 32), Vector2(0, -32)]:
					if row_at(centre + o) >= 0:
						foam.set_cell(c, 1, Vector2i(rng.randi_range(0, 3), 6))
						break

	var center: Marker2D = root.get_node("Center")
	center.position = START
	var start := Marker2D.new()
	start.name = "Start"
	start.position = START
	root.add_child(start)
	start.owner = root
	var cps := Node2D.new()
	cps.name = "Checkpoints"   # in order; the last is the finish. meta "radius": how close counts as through
	root.add_child(cps)
	cps.owner = root
	for i in CP.size():
		var m := Marker2D.new()
		m.name = "Finish" if i == CP.size() - 1 else "CP%d" % (i + 1)
		m.position = CP[i]
		m.set_meta("radius", 230.0 if i < CP.size() - 1 else 260.0)
		cps.add_child(m)
		m.owner = root

	var spawns := [Vector2(980, 2160), CP[0], CP[1], Vector2(4925, 1880), CP[2], Vector2(6900, 3050), CP[3], Vector2(3300, 4420)]
	var sp_root := root.get_node("Spawns")
	for i in spawns.size():
		var m := Marker2D.new()
		m.name = "S%d" % (i + 1)
		m.position = spawns[i]
		sp_root.add_child(m)
		m.owner = root

	var feats := root.get_node("Features")
	var add_feature := func(kind: String, at: Vector2, r: float, phase := 0.0) -> void:
		var f := Node2D.new()
		f.set_script(FEATURE)
		f.name = "%s%d" % [kind.capitalize(), feats.get_child_count() + 1]
		f.position = at
		f.set("kind", kind)
		f.set("radius", r)
		f.set("phase", phase)
		feats.add_child(f)
		f.owner = root
	# Reed Road: reeds to hide in on both sides, quicksand in the middle of the line
	add_feature.call("reeds", Vector2(1260, 2080), 120.0)
	add_feature.call("reeds", Vector2(1780, 1520), 110.0)
	add_feature.call("sand", Vector2(1500, 1830), 120.0)
	# Geyser Causeway: three geysers in a rolling wave, so there is always one about to blow
	for i in 3:
		add_feature.call("geyser", Vector2(2650 + i * 500, 1350), 95.0, i * 2.6)
	# Fire Corridor: fires on alternate sides of the line
	var dir: Vector2 = (CP[2] - CP[1]).normalized()
	var side := Vector2(-dir.y, dir.x)
	for i in 4:
		add_feature.call("fire", CP[1].lerp(CP[2], 0.22 + i * 0.19) + side * (75.0 if i % 2 == 0 else -75.0), 72.0)
	# Island Hop: one island is a geyser; the Long Way has a spring to recover on
	add_feature.call("geyser", Vector2(5800, 3280), 70.0, 1.3)
	add_feature.call("spring", Vector2(7000, 3080), 80.0)
	# moving traps (T-002): sinking planks between the causeway's geysers, a sinking island, sweepers on the Long Way
	# and the Final Road, and a sinking patch on the Sand Cut
	add_feature.call("sinking", Vector2(2900, 1350), 150.0, 0.0)
	add_feature.call("sinking", Vector2(3400, 1350), 150.0, 3.5)
	add_feature.call("sinking", Vector2(5800, 3000), 125.0, 1.7)
	add_feature.call("sinking", Vector2(3300, 3880), 110.0, 2.2)
	add_feature.call("sweeper", Vector2(6400, 2740), 190.0)
	add_feature.call("sweeper", Vector2(5000, 3850), 260.0, 1.2)
	# the Sand Cut: shorter than the loop, but you wade through quicksand next to the water
	add_feature.call("sand", Vector2(3700, 3875), 130.0)

	var props := root.get_node("FreeProps")
	var add_prop := func(art: String, at: Vector2, s: float, solid: float) -> void:
		var p: Sprite2D = (load(PROP) as PackedScene).instantiate()
		p.name = "%s%d" % [art.capitalize().replace(" ", ""), props.get_child_count() + 1]
		p.position = at
		p.scale = Vector2.ONE * s
		p.texture = load("res://assets/desert/props/%s.png" % art)
		p.offset = Vector2(0, -80)
		p.region_enabled = false
		p.set("solid_radius", solid)
		p.flip_h = rng.randf() < 0.5
		props.add_child(p)
		p.owner = root
	# the start: banners and a gong; each checkpoint plaza gets its own landmark
	add_prop.call("banner", START + Vector2(-260, -120), 0.8, 18.0)
	add_prop.call("banner2", START + Vector2(240, 150), 0.8, 18.0)
	add_prop.call("gong", START + Vector2(-330, 90), 0.7, 22.0)
	add_prop.call("tower", CP[0] + Vector2(0, -190), 0.8, 40.0)
	add_prop.call("brazier", CP[1] + Vector2(-230, -60), 0.7, 20.0)
	add_prop.call("brazier", CP[1] + Vector2(230, 60), 0.7, 20.0)
	add_prop.call("arch", CP[2] + Vector2(150, -100), 0.8, 0.0)
	add_prop.call("crane", CP[3] + Vector2(-220, 90), 0.8, 30.0)
	add_prop.call("banner", CP[4] + Vector2(-200, -160), 0.9, 18.0)
	add_prop.call("banner2", CP[4] + Vector2(200, -160), 0.9, 18.0)
	add_prop.call("tower2", CP[4] + Vector2(-300, 120), 0.8, 40.0)
	# rocks at the road edges (solid, so the bonk-into-the-water lines have something to hide behind)
	# [segment index in shapes(), how far along, which side]: on the edge of the road, never across the lane
	for r: Array in [[0, 0.35, 1.0], [0, 0.7, -1.0], [2, 0.3, -1.0], [2, 0.65, 1.0], [3, 0.15, 1.0], [4, 0.5, -1.0], [5, 0.15, 1.0], [6, 0.5, -1.0]]:
		var sh: Array = shapes()[r[0]]
		var along: Vector2 = sh[1].lerp(sh[2], r[1])
		var d: Vector2 = (sh[2] - sh[1]).normalized()
		var perp := Vector2(-d.y, d.x)
		var edge: Vector2 = perp * (sh[3] * 0.7) / Vector2(perp.x, perp.y * 2.0).length()   # 70% of the half-width, on the floor
		add_prop.call("boulder" if rng.randf() < 0.5 else "boulder2", along + edge * r[2], 0.6, 24.0)
	# plants along the shores (walk-through)
	var plants := 0
	for i in 4000:
		if plants >= 90:
			break
		var at := Vector2(rng.randf_range(300, 7600), rng.randf_range(600, 4700))
		var r := row_at(at)
		if r < 0 or r == PAVE or r == PLANK or row_at(at + Vector2(0, 40)) >= 0 and row_at(at + Vector2(0, -40)) >= 0 and row_at(at + Vector2(90, 0)) >= 0 and row_at(at + Vector2(-90, 0)) >= 0:
			continue   # only on the edges of the open ground, never on the plazas or the planks
		plants += 1
		add_prop.call(["palm1", "palm3", "bush3", "agave2", "drygrass4", "cactus1"][rng.randi() % 6], at, rng.randf_range(0.5, 0.7), 0.0)
		if not props.get_child(props.get_child_count() - 1).texture.resource_path.contains("cactus"):
			props.get_child(props.get_child_count() - 1).material = SWAY   # plants move in the wind

	var scene := PackedScene.new()
	var err := scene.pack(root)
	if err == OK:
		err = ResourceSaver.save(scene, OUT)
	print("build_gauntlet: %s, %d ground cells, %d features, %d props -> %s" % [error_string(err), land.size(), feats.get_child_count(), props.get_child_count(), OUT])
	root.free()
