class_name DesertSkin extends RefCounted
## Dresses a hand-painted arena (iso_level.gd, `skin = "desert"`) with the HD desert pack (assets/desert, see its README),
## composed the way the pack's own showcase scenes are: layered ground (orange trails, dry grass, green banks), foam on
## every shore, and a lived-in far shore across an oasis lake (a market, a temple, a camp, a fort or fishing isles, one
## per arena: THEMES). Looks only: the painted Ground / Water layers stay underneath and keep deciding where you can
## stand, and every solid cover keeps its spot and its collision, just wearing the theme's art.

const GROUND := preload("res://assets/desert/ground.png")
const OVERLAY := preload("res://assets/desert/overlay.png")
const CELL := 128            ## atlas cell; the tile's top-face centre sits 16 px below the cell centre
const SEA_DROP := 10.0       ## world px the water sits below the sand, so the banks show their edge
const SEA_TINT := Color(0.55, 1.35, 0.95)   ## the pack's water is a flat slate blue; pull it toward an oasis teal
const FAR := 620.0           ## world px of lake between the arena and the far shore: a launched hero sinks long before
const MARGIN_CELLS := 22     ## the far shore runs on past the painted water, so the camera never sees the void
const PROP_FOOT := Vector2(0, -80)   ## props stand on (128, 208) of their 256 px canvas

enum { SAND, TEXTURED, DARK, PAVING, WATER, PLANKS, PATH }
const VARIANTS := [4, 4, 4, 12, 4, 8]   ## ground.png tiles per row (PATH is sand with a dirt overlay)
## Painted arena_surfaces.png row -> desert material. The painted maps use rows as regions (fields, paths, plazas,
## bridges): grass is sand, the dark grass ring textured sand, paths and dirt orange trails, stone paving, planks wood.
const MATERIAL := {0: SAND, 1: PAVING, 2: PLANKS, 3: PATH, 4: PAVING, 5: SAND, 6: TEXTURED, 9: PATH, 10: SAND}

## overlay.png: each name is four turns (S, E, N, W) starting at this cell.
const OV := {"dirt": Vector2i(0, 0), "dirt_edge": Vector2i(4, 0), "dirt_corner": Vector2i(8, 0),
	"dirt_blob": Vector2i(0, 1), "dirt_dense": Vector2i(4, 1), "dirt_speck": Vector2i(8, 1),
	"dry": Vector2i(0, 2), "dry_edge": Vector2i(4, 2), "dry_corner": Vector2i(8, 2),
	"dry_bits": Vector2i(0, 3), "dirt_sparse": Vector2i(4, 3), "mound": Vector2i(8, 3),
	"green": Vector2i(0, 4), "green_edge": Vector2i(4, 4), "green_corner": Vector2i(8, 4),
	"green_bits": Vector2i(0, 5), "flowers": Vector2i(4, 5), "flowers_few": Vector2i(8, 5),
	"foam": Vector2i(0, 6), "mound2": Vector2i(4, 6), "foam_ring": Vector2i(8, 6)}
## Where each turn's paint sits, from the tile's centre (measured from the art): the turn whose lean best matches the
## direction of the patch is the one that hugs it.
const LEAN := {
	"dirt_edge": [Vector2(-22.2, -1.9), Vector2(0.4, 8.6), Vector2(21.4, -2.8), Vector2(-0.3, -13.4)],
	"dirt_corner": [Vector2(-19.1, 8.8), Vector2(23.1, 6.6), Vector2(18.2, -13.4), Vector2(-23.9, -11.3)],
	"dry_edge": [Vector2(-2.4, 8.5), Vector2(20.6, -1.1), Vector2(2.8, -13.1), Vector2(-21.8, -3.6)],
	"dry_corner": [Vector2(19.8, 5.2), Vector2(15.9, -12.2), Vector2(-20.9, -10.4), Vector2(-16.4, 7.2)],
	"green_edge": [Vector2(-1.3, 7.5), Vector2(20.4, -2.5), Vector2(3.4, -13.7), Vector2(-21.7, -4.6)],
	"green_corner": [Vector2(19.9, 4.3), Vector2(16.2, -12.7), Vector2(-20.6, -11.2), Vector2(-15.6, 6.5)],
	"foam": [Vector2(15.0, 7.1), Vector2(14.6, -8.2), Vector2(-16.0, -8.1), Vector2(-15.6, 7.2)]}

## Painted prop -> desert art, for the details every theme shares (keyed by iso_prop `tile`).
const DETAILS := {43: ["drygrass1", "drygrass2", "drygrass3", "drygrass4", "drygrass5", "drygrass6"],
	29: ["bush5", "bush4", "bush2"], 33: ["bush1", "bush3", "bush2"],
	41: ["agave3", "sprouts", "fern"], 44: ["agave1", "agave2"], 46: ["agave2", "sprouts", "agave3"],
	53: ["rock_small", "bones", "rubble"]}

## One row per arena (by its scene file; a match renames the root node). cover: what each solid cover becomes (by iso_prop `tile` or
## texture file); sets: far-shore set pieces, each [art, dx, dy, scale] around an anchor ("npc1".."npc3" = a
## townsperson, "fire" / "torch" / "windmill" = animated); palms / greenery: how lush the lake shores are; boats.
const THEMES := {
	"iso_arena": {   # Four Quarters: an oasis market at a crossroads
		"cover": {51: ["hay3", "hay2"], 54: ["pots2", "pots", "barrels"], 64: ["stall_goods", "stall_red", "stall_blue", "stall_yellow"],
			66: ["palm1", "palm3", "palm2", "palm4"]},
		"sets": [
			[["stall_goods", 0, 0, 0.8], ["pots", -64, 30, 0.6], ["barrel", 56, 36, 0.55], ["npc1", 12, 58, 1.0]],
			[["wagon_covered", 0, 0, 0.8], ["hay2", -72, 22, 0.6], ["npc2", 60, 34, 1.0]],
			[["well", 0, 0, 0.7], ["pot", -44, 26, 0.5], ["banner", -60, -18, 0.7], ["npc3", 46, 24, 1.0]],
			[["stall_red", 0, 0, 0.8], ["stall_blue", 112, 42, 0.8], ["rug_red", 44, 74, 0.6], ["basket", -52, 40, 0.5], ["npc1", 64, 90, 1.0]],
			[["tent", 0, 0, 0.8], ["firewood", 62, 26, 0.5], ["urn", -52, 22, 0.55], ["fire", 30, 60, 1.0]],
			[["stall_yellow", 0, 0, 0.8], ["cart", -92, 32, 0.7], ["pots2", 62, 40, 0.55], ["npc2", -18, 72, 1.0]],
			[["windmill", 0, 0, 1.0], ["hay3", 90, 40, 0.6]]],
		"palms": 26, "greenery": 0.9, "boats": 2},
	"pillar_court": {   # a sunken temple court
		"cover": {"court_pillar": ["pillar"], "court_pillar_broken": ["pillar_broken"], 54: ["rubble2", "rubble"], 64: ["statue", "statue2"]},
		"sets": [
			[["obelisk", 0, 0, 0.85], ["brazier", -54, 30, 0.6], ["brazier", 54, 30, 0.6]],
			[["statue", 0, 0, 0.85], ["pillar", -76, -10, 0.7], ["pillar_broken", 74, 12, 0.7], ["rubble2", 0, 62, 0.6]],
			[["pillar", 0, 0, 0.75], ["pillar", 92, 46, 0.75], ["pillar", -92, 46, 0.75], ["pillar_broken", 0, 92, 0.75]],
			[["mummy", 0, 0, 0.75], ["grave", -52, 30, 0.6], ["urn", 52, 26, 0.55], ["torch", 0, 46, 1.0]],
			[["rubble", 0, 0, 0.7], ["ribcage", 64, 30, 0.6], ["skull_horn", -52, 30, 0.5]],
			[["arch", 0, 0, 0.85], ["brazier", 0, 56, 0.6]],
			[["statue2", 0, 0, 0.85], ["statue3", 90, 40, 0.75], ["pots2", -50, 36, 0.55], ["npc3", 20, 70, 1.0]]],
		"palms": 10, "greenery": 0.5, "boats": 0},
	"three_bridges": {   # a nomad camp at the river crossing
		"cover": {53: ["hay1", "firewood"], 54: ["firewood", "hay2"], 64: ["teepee", "yurt", "tent2", "teepee2"], 66: ["wagon_covered", "wagon"]},
		"sets": [
			[["teepee", 0, 0, 0.8], ["teepee2", 92, 42, 0.75], ["fire", 40, 74, 1.0], ["npc1", -22, 92, 1.0], ["firewood", 104, 98, 0.5]],
			[["yurt", 0, 0, 0.8], ["wagon_covered", -104, 42, 0.75], ["npc2", 32, 78, 1.0]],
			[["ribcage", 0, 0, 0.85], ["skull_big", -62, 32, 0.6], ["cactus2", 72, -10, 0.7]],
			[["tent2", 0, 0, 0.8], ["rack", 72, 30, 0.6], ["trough", -62, 36, 0.6], ["npc3", 10, 72, 1.0]],
			[["cactus1", 0, 0, 0.75], ["cactus3", 62, 30, 0.7], ["roots1", -52, 40, 0.6]],
			[["spine", 0, 0, 0.8], ["bones", 62, 30, 0.55], ["deadtree", -40, -10, 0.75]]],
		"palms": 8, "greenery": 0.6, "boats": 1},
	"wheel": {   # a caravanserai fort
		"cover": {54: ["hay2", "barrels"], 64: ["brazier"], 66: ["tower", "tower2"]},
		"sets": [
			[["tower", 0, 0, 0.9], ["banner", 62, 32, 0.75], ["banner2", -62, 32, 0.75]],
			[["crane", 0, 0, 0.8], ["hay3", 72, 30, 0.6], ["barrels", -62, 36, 0.55], ["npc1", 22, 72, 1.0]],
			[["gong", 0, 0, 0.75], ["torch", -52, 22, 1.0], ["torch", 52, 22, 1.0], ["rack", 0, 62, 0.6]],
			[["windmill", 0, 0, 1.0], ["hay1", -80, 40, 0.55]],
			[["wagon", 0, 0, 0.8], ["hay1", -62, 30, 0.55], ["trough", 62, 36, 0.55], ["npc2", 0, 72, 1.0]],
			[["tent", 0, 0, 0.8], ["firewood", 62, 30, 0.5], ["fire", 12, 62, 1.0], ["npc3", -40, 60, 1.0]]],
		"palms": 12, "greenery": 0.5, "boats": 1},
	"archipelago": {   # fishing isles
		"cover": {51: ["boat"], 53: ["barrels", "barrel"], 64: ["boulder", "boulder2"], 66: ["palm1", "palm2", "palm3", "palm4"]},
		"sets": [
			[["palm1", 0, 0, 0.75], ["palm3", 62, 40, 0.7], ["boat", -84, 42, 0.7]],
			[["stall_tent", 0, 0, 0.8], ["rack", 70, 30, 0.6], ["barrels", -60, 36, 0.55], ["npc1", 14, 70, 1.0]],
			[["crane", 0, 0, 0.8], ["barrels", 62, 36, 0.55], ["npc3", -32, 62, 1.0]],
			[["windmill", 0, 0, 1.0], ["palm2", 96, 30, 0.7]],
			[["palm2", 0, 0, 0.75], ["palm4", -70, 36, 0.7], ["agave1", 40, 50, 0.6]],
			[["rack", 0, 0, 0.7], ["basket", 52, 30, 0.5], ["fire", -30, 40, 1.0], ["npc2", 30, 66, 1.0]]],
		"palms": 36, "greenery": 1.0, "boats": 4},
}
const FAR_SCATTER := ["cactus1", "cactus2", "cactus3", "deadtree", "roots2", "roots3", "rockspire1", "rockspire2", "boulder2",
	"bones", "drygrass2", "drygrass6", "bush3"]

static var _set: TileSet

## Desert tiles at the painted 64 x 32 world size: 128 x 64 cells drawn at half scale. Source 0 = ground, 1 = overlay.
static func tile_set() -> TileSet:
	if _set:
		return _set
	_set = TileSet.new()
	_set.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	_set.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN   # as iso_tileset.tres, so cell coordinates carry over
	_set.tile_size = Vector2i(128, 64)
	for tex: Texture2D in [GROUND, OVERLAY]:
		var src := TileSetAtlasSource.new()
		src.texture = tex
		src.texture_region_size = Vector2i(CELL, CELL)
		_set.add_source(src)
		for row in tex.get_height() / CELL:
			for col in tex.get_width() / CELL:
				src.create_tile(Vector2i(col, row))
				src.get_tile_data(Vector2i(col, row), 0).texture_origin = Vector2i(0, 16)
	return _set

## Same cell, same pick on every peer and every load.
static func _hash(c: Vector2i, salt := 0) -> int:
	return absi((c.x * 73856093) ^ (c.y * 19349663) ^ (salt * 83492791))

## Everything the dressing needs to know about one level while it is being built.
class Job:
	var level: Node2D
	var theme: Dictionary
	var ground: TileMapLayer   ## the painted ground: the truth about where land is
	var land: TileMapLayer     ## arena sand
	var shore: TileMapLayer    ## the far shore's sand
	var sea: TileMapLayer
	var foam: Array[TileMapLayer] = []
	var props: Node2D
	var rect: Rect2i
	var dist: PackedFloat32Array   ## world px from each rect cell to the nearest arena ground
	var noise := FastNoiseLite.new()

	func at(c: Vector2i) -> Vector2:
		return land.transform * land.map_to_local(c)

	func d(c: Vector2i) -> float:
		if not rect.has_point(c):
			return INF
		return dist[(c.y - rect.position.y) * rect.size.x + (c.x - rect.position.x)]

	func is_arena(c: Vector2i) -> bool:
		return ground.get_cell_source_id(c) != -1

	func is_shore(c: Vector2i) -> bool:
		return rect.has_point(c) and not is_arena(c) and d(c) >= FAR

	func is_land(c: Vector2i) -> bool:
		return is_arena(c) or is_shore(c)

static func apply(level: Node2D) -> void:
	var job := Job.new()
	job.level = level
	job.theme = THEMES.get(level.scene_file_path.get_file().get_basename(), THEMES["iso_arena"])
	job.ground = level.get_node("Ground")
	job.noise.seed = 7
	job.noise.frequency = 0.09
	job.land = _layer(job, job.ground, true)
	job.shore = _layer(job, job.ground, false)
	job.sea = _layer(job, level.get_node("Water"), false)
	job.sea.position.y += SEA_DROP
	job.sea.modulate = SEA_TINT
	for i in 2:
		var f := _layer(job, job.sea, false)
		f.position = job.sea.position
		f.z_index = job.sea.z_index + 1
		f.modulate = Color(1, 1, 1, 0.8)
		job.foam.append(f)
	job.props = Node2D.new()
	job.props.y_sort_enabled = true
	level.add_child(job.props)
	_own(level, job.props)
	job.rect = (level.get_node("Water") as TileMapLayer).get_used_rect().merge(job.ground.get_used_rect()).grow(MARGIN_CELLS)
	_distances(job)
	_paint_ground(job)
	_paint_overlays(job)
	_paint_foam(job)
	for n in ["Ground", "Water", "Decor", "ShoreFaces"]:
		if level.has_node(n):
			(level.get_node(n) as CanvasItem).visible = false
	if level.has_node("FreeProps"):
		var seen := {}
		for p in level.get_node("FreeProps").get_children():
			_dress_prop(job, p, seen)
	_dress_far_shore(job)
	_add_ripples(job)
	_add_boats(job)

## Nodes the level frees when it regenerates.
static func _own(level: Node2D, n: Node) -> void:
	if "_owned" in level:
		level._owned.append(n)

## A desert layer drawn like `like` (z, place) at the desert tile scale.
static func _layer(job: Job, like: TileMapLayer, y_sort: bool) -> TileMapLayer:
	var t := TileMapLayer.new()
	t.tile_set = tile_set()
	t.scale = like.scale * (Vector2(like.tile_set.tile_size) / Vector2(tile_set().tile_size))
	t.position = like.position
	t.z_index = like.z_index
	t.y_sort_enabled = y_sort   # the arena's slabs overlap the heroes' shadows correctly only y-sorted
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # HD art, shown smaller than drawn
	job.level.add_child(t)
	_own(job.level, t)
	return t

## World distance from every cell of the rect to the arena's ground: a two-pass chamfer over the 8 neighbours, each
## step costing its true world length, so the lake is the same width all round.
static func _distances(job: Job) -> void:
	var w := job.rect.size.x
	var h := job.rect.size.y
	job.dist = PackedFloat32Array()
	job.dist.resize(w * h)
	job.dist.fill(INF)
	for c in job.ground.get_used_cells():
		if job.rect.has_point(c):
			job.dist[(c.y - job.rect.position.y) * w + (c.x - job.rect.position.x)] = 0.0
	var back := [Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]   # already visited going forward
	var cost := []
	for o: Vector2i in back:
		cost.append((job.at(o) - job.at(Vector2i.ZERO)).length())
	for pass_i in 2:
		var sgn := 1 if pass_i == 0 else -1
		for yy in h:
			var y := yy if sgn > 0 else h - 1 - yy
			for xx in w:
				var x := xx if sgn > 0 else w - 1 - xx
				var i := y * w + x
				var best := job.dist[i]
				for k in back.size():
					var nx: int = x + back[k].x * sgn
					var ny: int = y + back[k].y * sgn
					if nx >= 0 and nx < w and ny >= 0 and ny < h:
						best = minf(best, job.dist[ny * w + nx] + cost[k])
				job.dist[i] = best

static func _paint_ground(job: Job) -> void:
	for c in job.ground.get_used_cells():
		var mat: int = MATERIAL.get(job.ground.get_cell_atlas_coords(c).y, SAND)
		var h := _hash(c)
		var row := SAND if mat == PATH else mat
		var col: int = h % VARIANTS[row]
		if mat == PLANKS:   # planks run along the bridge: pick the turn from the neighbours
			var along_x := _material(job, c + Vector2i(1, 0)) == PLANKS or _material(job, c - Vector2i(1, 0)) == PLANKS
			col = (h % 2) * 4 + (1 if along_x else 0)
		job.land.set_cell(c, 0, Vector2i(col, row))
	for y in job.rect.size.y:
		for x in job.rect.size.x:
			var c := job.rect.position + Vector2i(x, y)
			if job.is_arena(c):
				continue
			if job.d(c) < FAR:
				job.sea.set_cell(c, 0, Vector2i(_hash(c) % 4, WATER))
			else:
				var rough := job.noise.get_noise_2d(c.x * 0.7, c.y * 0.7) > 0.25
				job.shore.set_cell(c, 0, Vector2i(_hash(c) % 4, TEXTURED if rough else SAND))

static func _material(job: Job, c: Vector2i) -> int:
	if not job.is_arena(c):
		return -1
	return MATERIAL.get(job.ground.get_cell_atlas_coords(c).y, SAND)

## Ground layers, the way the showcase scenes are painted: orange trails where the painted map had paths and dirt,
## drifts of dry grass on open sand, green banks and flowers along the far shore. Each patch is a set of full tiles
## with its border cells autotiled (see _patch), so nothing reads as a square.
static func _paint_overlays(job: Job) -> void:
	var dirt := _layer(job, job.ground, false)
	var dry := _layer(job, job.ground, false)
	var green := _layer(job, job.ground, false)
	for t in [dirt, dry, green]:
		t.z_index = job.ground.z_index + 1
	var trail := {}
	var grass := {}
	var bank := {}
	for c in job.ground.get_used_cells():
		var mat := _material(job, c)
		if mat == PATH:
			trail[c] = true
		elif (mat == SAND or mat == TEXTURED) and job.noise.get_noise_2d(c.x, c.y) > 0.4:
			grass[c] = true
			if _hash(c, 13) % 100 < 18:   # a few standing clumps, so a drift reads as grass and not a mat
				_sprite(job, "drygrass%d" % (1 + _hash(c, 14) % 6), job.at(c), 0.3)
	var greenery: float = job.theme.greenery
	for y in job.rect.size.y:
		for x in job.rect.size.x:
			var c := job.rect.position + Vector2i(x, y)
			if not job.is_shore(c):
				continue
			var from_lake := job.d(c) - FAR
			var n := job.noise.get_noise_2d(c.x * 1.3 + 40.0, c.y * 1.3)
			if from_lake < 140.0 * greenery and n > -0.35:
				bank[c] = true
			elif n > 0.28:
				grass[c] = true
			elif job.noise.get_noise_2d(c.x + 90.0, c.y) > 0.45:
				trail[c] = true
	var ok := func(c: Vector2i) -> bool:   # a border piece only goes on plain sand
		var m := _material(job, c)
		return (m == SAND or m == TEXTURED) or job.is_shore(c)
	_patch(dirt, trail, "dirt", "dirt_edge", "dirt_corner", "dirt_speck", ok, job)
	_patch(dry, grass, "dry", "dry_edge", "dry_corner", "dry_bits", ok, job)
	_patch(green, bank, "green", "green_edge", "green_corner", "green_bits", ok, job)
	for c: Vector2i in bank:   # flowers in the lushest stretch of bank
		if _hash(c, 5) % 100 < 7:
			dry.set_cell(c, 1, _turn("flowers" if _hash(c, 6) % 2 else "flowers_few", _hash(c, 7) % 4))
	for c in job.ground.get_used_cells():   # a few blooms and mounds on the arena sand
		if not ok.call(c) or trail.has(c) or grass.has(c) or dry.get_cell_source_id(c) != -1:
			continue
		var h := _hash(c, 8) % 1000
		if h < 12:
			dry.set_cell(c, 1, _turn("mound" if h < 5 else "flowers_few", h % 4))

static func _turn(name: String, turn: int) -> Vector2i:
	return OV[name] + Vector2i(turn, 0)

## The turn of `name` whose paint leans most toward `dir`.
static func _lean(name: String, dir: Vector2) -> int:
	var best := 0
	var best_dot := -INF
	for i in 4:
		var dot: float = (LEAN[name][i] as Vector2).normalized().dot(dir.normalized())
		if dot > best_dot:
			best_dot = dot
			best = i
	return best

## Fills `mask` with `full`, then autotiles the ring round it: a cell touching the patch on two neighbouring sides gets
## the half-tile `edge` leaning that way, one side the quarter-tile `corner`, only a tip the scattered `bits`; a cell
## hemmed in on opposite sides is filled. `ok` says which ring cells may take a piece.
static func _patch(layer: TileMapLayer, mask: Dictionary, full: String, edge: String, corner: String, bits: String, ok: Callable, job: Job) -> void:
	var sides := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var tips := [Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]
	var ring := {}
	for c: Vector2i in mask:
		layer.set_cell(c, 1, _turn(full, _hash(c, 1) % 4))
		for o: Vector2i in sides + tips:
			if not mask.has(c + o):
				ring[c + o] = true
	var origin := job.at(Vector2i.ZERO)
	for c: Vector2i in ring:
		if not ok.call(c) or layer.get_cell_source_id(c) != -1:
			continue
		var touching: Array[Vector2i] = []
		for o: Vector2i in sides:
			if mask.has(c + o):
				touching.append(o)
		var toward := Vector2.ZERO
		for o in touching:
			toward += job.at(o) - origin
		if touching.size() >= 3 or (touching.size() == 2 and toward.length() < 1.0):
			layer.set_cell(c, 1, _turn(full, _hash(c, 1) % 4))
		elif touching.size() == 2:
			layer.set_cell(c, 1, _turn(edge, _lean(edge, toward)))
		elif touching.size() == 1:
			layer.set_cell(c, 1, _turn(corner, _lean(corner, toward)))
		elif _hash(c, 2) % 3 == 0:
			layer.set_cell(c, 1, _turn(bits, _hash(c, 3) % 4))

## A foam lip on every water cell that touches land, leaning toward the land (two layers: a cell can face two banks).
static func _paint_foam(job: Job) -> void:
	var origin := job.at(Vector2i.ZERO)
	for c in job.sea.get_used_cells():
		var k := 0
		for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if k < job.foam.size() and job.is_land(c + o):
				job.foam[k].set_cell(c, 1, _turn("foam", _lean("foam", job.at(o) - origin)))
				k += 1

static func _sprite(job: Job, art: String, pos: Vector2, s: float, parent: Node = null) -> Sprite2D:
	var sp := Sprite2D.new()
	sp.texture = load("res://assets/desert/props/%s.png" % art)
	sp.offset = PROP_FOOT
	sp.position = pos
	sp.scale = Vector2.ONE * s
	sp.flip_h = _hash(Vector2i(roundi(pos.x), roundi(pos.y)), 4) % 2 == 0
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	(parent if parent else job.props).add_child(sp)
	return sp

## A painted FreeProp put in the theme's clothes. Cover (solid) keeps its spot and roughly its footprint; details
## (walk-through) become low desert plants, rocks and bones.
static func _dress_prop(job: Job, p: Node, seen: Dictionary) -> void:
	var s := p as Sprite2D
	if s == null:
		return
	var key: Variant = ""
	if "tile" in s:
		key = s.tile
	elif s.texture:
		key = s.texture.resource_path.get_file().get_basename()
	var solid: bool = s.get("solid_radius") != null and float(s.get("solid_radius")) > 0.0
	var arts: Array = job.theme.cover.get(key, []) if solid else DETAILS.get(key, [])
	if arts.is_empty() and solid:
		arts = DETAILS.get(key, ["boulder"])
	if arts.is_empty():
		return
	var n: int = seen.get(key, 0)
	seen[key] = n + 1
	var art: String = arts[n % arts.size()]
	var painted := s.scale.x
	s.texture = load("res://assets/desert/props/%s.png" % art)
	s.region_enabled = false
	s.offset = PROP_FOOT
	s.self_modulate = Color.WHITE   # the painted tints were there to vary the pixel greens
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if solid:
		s.scale = Vector2.ONE * clampf(painted * 0.2, 0.45, 0.75)
		if art == "brazier":
			_anim(job, "fire", Vector2(0, -112), 1.0, s)   # in canvas px: the brazier's bowl
	else:
		s.scale = Vector2.ONE * clampf(painted * 0.3, 0.34, 0.55)

## Frame-folder animation ("fire", "torch", "windmill") standing on `pos`.
static func _anim(job: Job, art: String, pos: Vector2, s: float, parent: Node = null) -> AnimatedSprite2D:
	var a := AnimatedSprite2D.new()
	a.sprite_frames = SheetFrames.seq("res://assets/desert/anim/%s/" % art, 12.0, true)
	a.offset = {"fire": Vector2(0, -30), "torch": PROP_FOOT, "windmill": Vector2(0, -164)}[art]
	a.position = pos
	a.scale = Vector2.ONE * s * (0.5 if parent == null else 1.0)
	a.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	(parent if parent else job.props).add_child(a)
	a.play("fx")
	a.frame = _hash(Vector2i(roundi(pos.x), roundi(pos.y))) % a.sprite_frames.get_frame_count("fx")
	return a

## A townsperson (NPC1-3 of the pack): idling where the set put them, or walking a short beat along the shore.
static func _npc(job: Job, which: int, pos: Vector2, walk_to := Vector2.INF) -> void:
	var base := "res://assets/desert/npc/npc%d_" % which
	var idle := base + ("idle.png" if _hash(Vector2i(roundi(pos.x), which)) % 2 else "idle2.png")
	var dirs := SheetFrames.build_dirs({"idle": [idle, 15, 10.0], "walk": [base + "walk.png", 15, 14.0]})
	var a := AnimatedSprite2D.new()
	a.offset = Vector2(0, -41)   # the pack's 128 px frames put the feet 41 px below the centre
	a.scale = Vector2.ONE * Player.SPRITE_SCALE
	a.position = pos
	a.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	job.props.add_child(a)
	if walk_to == Vector2.INF:   # idle, facing any way
		a.sprite_frames = dirs[_hash(Vector2i(roundi(pos.x), roundi(pos.y)), 9) % 8]
		a.play("idle")
		return
	a.sprite_frames = dirs[0]
	var go := func(to: Vector2, from: Vector2) -> void:
		SheetFrames.face(a, dirs, to - from, true)
		a.play("walk")
	var secs := pos.distance_to(walk_to) / 45.0
	var t := a.create_tween().set_loops()
	t.tween_callback(go.bind(walk_to, pos))
	t.tween_property(a, "position", walk_to, secs)
	t.tween_callback(func() -> void: a.play("idle"))
	t.tween_interval(1.5 + (which % 2))
	t.tween_callback(go.bind(pos, walk_to))
	t.tween_property(a, "position", pos, secs)
	t.tween_callback(func() -> void: a.play("idle"))
	t.tween_interval(2.0)

## The far shore: palms and green along the bank, the theme's set pieces a little inland, people about, and the open
## desert beyond, thinning out.
static func _dress_far_shore(job: Job) -> void:
	var sets: Array = job.theme.sets
	var palms: int = job.theme.palms
	var walkers := 0
	var anchor_i := 0
	var windmills := 0
	for y in job.rect.size.y:
		for x in job.rect.size.x:
			var c := job.rect.position + Vector2i(x, y)
			if not job.is_shore(c):
				continue
			var from_lake := job.d(c) - FAR
			var h := _hash(c, 11)
			var pos := job.at(c) + Vector2((h % 25) - 12, ((h / 25) % 13) - 6)
			if from_lake < 110.0:
				if h % 100 < palms:
					_sprite(job, "palm%d" % (1 + h % 6), pos, 0.55 + (h % 20) * 0.01)
				elif h % 100 < palms + 12:
					_sprite(job, ["agave1", "agave2", "sprouts", "fern", "bush3"][h % 5], pos, 0.45)
				elif walkers < 3 and h % 100 > 97 and from_lake > 40.0:
					walkers += 1
					_npc(job, 1 + walkers % 3, pos, pos + Vector2(140, 70) * (1 if h % 2 else -1))
			elif from_lake < 560.0:
				if c.x % 6 == 0 and c.y % 6 == 0 and h % 10 < 6:   # a set piece on a loose lattice
					var pick: Array = sets[(anchor_i + h) % sets.size()]
					if pick[0][0] == "windmill":   # a landmark: two at most, or it stops being one
						windmills += 1
						if windmills > 2:
							pick = sets[(anchor_i + h + 1) % sets.size()]
					_set_piece(job, pick, pos)
					anchor_i += 1
				elif h % 100 < 4:
					_sprite(job, FAR_SCATTER[h % FAR_SCATTER.size()], pos, 0.55)
			elif from_lake < 1400.0 and h % 100 < 5:
				_sprite(job, FAR_SCATTER[h % FAR_SCATTER.size()], pos, 0.6)

static func _set_piece(job: Job, pieces: Array, at: Vector2) -> void:
	for item: Array in pieces:
		var art: String = item[0]
		var pos := at + Vector2(item[1], item[2])
		if art.begins_with("npc"):
			_npc(job, int(art.substr(3)), pos)
		elif art in ["fire", "torch", "windmill"]:
			_anim(job, art, pos, item[3])
		else:
			_sprite(job, art, pos, item[3])

## Slow rings on the water near the arena's sand. Looks only, so a plain hash picks the spots.
static func _add_ripples(job: Job) -> void:
	var spots: Array[Vector2i] = []
	for c in job.sea.get_used_cells():
		if job.d(c) < 120.0:
			spots.append(c)
	if spots.is_empty():
		return
	for i in 16:
		var c := spots[_hash(Vector2i(i, spots.size())) % spots.size()]
		var r := AnimatedSprite2D.new()
		r.sprite_frames = SheetFrames.seq("res://assets/desert/ripple%d/" % (1 + i % 2), 10.0, true)
		r.position = job.sea.transform * job.sea.map_to_local(c)
		r.offset = PROP_FOOT
		r.scale = Vector2.ONE * 0.5
		r.z_index = job.sea.z_index + 2
		r.modulate = Color(1, 1, 1, 0.45)   # a glint on the water, not a splash
		r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		job.level.add_child(r)
		_own(job.level, r)
		r.play("fx")
		r.frame = i % r.sprite_frames.get_frame_count("fx")

## Boats out on the lake, well clear of the arena (a hero knocked that far has already sunk), bobbing.
static func _add_boats(job: Job) -> void:
	var want: int = job.theme.boats
	var placed: Array[Vector2] = []
	for c in job.sea.get_used_cells():
		if placed.size() >= want:
			return
		var dd := job.d(c)
		if dd < 420.0 or dd > FAR - 120.0 or _hash(c, 12) % 400 != 0:
			continue
		var pos := job.sea.transform * job.sea.map_to_local(c)
		if placed.any(func(q: Vector2) -> bool: return q.distance_to(pos) < 900.0):
			continue
		placed.append(pos)
		var b := _sprite(job, "boat_sail" if placed.size() % 2 else "boat", pos, 0.7)
		b.z_index = job.sea.z_index + 3
		var t := b.create_tween().set_loops()
		t.tween_property(b, "offset:y", PROP_FOOT.y - 3.0, 1.6).set_trans(Tween.TRANS_SINE)
		t.tween_property(b, "offset:y", PROP_FOOT.y + 2.0, 1.6).set_trans(Tween.TRANS_SINE)
