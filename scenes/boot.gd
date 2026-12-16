extends Control
## The first screen (the main scene): gets every shader the game uses ready before anything moves, then wipes to the
## main menu. A shader compiles the first time it is used, and on a cold shader cache (first launch, new GPU driver)
## that can freeze the game: ~220 ms for one hun0fx particle shader with turbulence, and a hit can use several. Here a
## freeze only holds the progress bar. On later launches Godot's shader cache makes this take about a second.
##   1. every hero's hun0fx effects: load + compile their materials (HunFXEffect.preload_effects, hurried)
##   2. every 2D shader in the game: drawn once on a speck nobody sees (ImpactFx.warm)
##   3. every hero effect drawn once in its own little 3D render, invisible: builds what only a real draw builds
##   4. every frame-sequence effect image read from disk and kept in memory (SheetFrames.preload_fx), alongside 1-3
## Anything that skips this screen (F6 on a scene, --solo) still warms the old way, a bit at a time, during play.

const T := preload("res://scripts/ui/chita_theme.gd")
const CU := preload("res://scripts/ui/chita_ui.gd")
const Bar := preload("res://scenes/loading.gd").Bar
const MageFx := preload("res://spells/mage_fx.gd")

const LOAD_SHARE := 0.85   ## of the bar: step 1, ~90% of the time on a cold cache (~5.5 s of ~6)
const ART_SHARE := 0.05    ## of the bar: step 4 (~0.3 s, on threads); step 3 has the rest (~0.6 s)
const PACE := 2.5          ## s: the bar also follows 1 - e^(-t / PACE), quick at first and slowing down (~0.33 at 1 s,
                           ## ~0.8 at 4 s), so it never sits still while the first, heaviest effects compile
const HOLD := 0.96         ## the bar stops here until everything is done
const SPEED := 2.5         ## bar/s at most
const BATCH := 4           ## effects drawn at a time in step 3
const DRAW_FRAMES := 4     ## frames each batch is drawn
const MIN_TIME := 0.6      ## seconds on screen at least, so a warm start does not just flash
const WIDTH := 640.0       ## of the logo and the bar

var _ids: Array[String] = []
var _drawn := 0
var _done := false
var _left := false
var _t := 0.0
var _start_ms := Time.get_ticks_msec()   ## the curve runs on the clock: after a freeze Godot reports a shorter delta
var _shown := 0.0
var _bar: Bar
var _stage: Node2D
var _under: Node2D   ## drawn first, under the opaque background: the warm-ups render but nobody sees them

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		if not Net.solo_auto:   # --solo has already sent us to the match: going to the menu would undo it
			get_tree().change_scene_to_file.call_deferred(Net.MENU_SCENE)   # nothing to draw
		return
	ResourceLoader.load_threaded_request(Net.MENU_SCENE)
	_build()
	_ids = ImpactFx.hero_fx_ids()
	HunFXEffect.preload_effects(_ids)
	SheetFrames.preload_fx()   # background threads, while the shaders compile here
	ImpactFx.warm(self, ImpactFx.canvas_shaders(), Vector2(4, 4))
	for mat: Material in [null, ImpactFx.additive()]:   # each blend material the game draws with, each kind of draw
		var sampler := Sampler.new()
		sampler.material = mat
		_under.add_child(sampler)
		ImpactFx._drop_after(sampler, 10)
	_run()

func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_under = Node2D.new()   # first child, so drawn first: the background paints over it. 2D draws what is covered anyway.
	add_child(_under)
	var back := ColorRect.new()
	back.color = T.BG
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	col.custom_minimum_size = Vector2(WIDTH, 0)
	col.position = Vector2(-WIDTH / 2.0, -90)
	col.add_theme_constant_override("separation", 40)
	add_child(col)
	col.add_child(TeamLogo.new())
	_bar = Bar.new()
	_bar.custom_minimum_size = Vector2(WIDTH, 18)
	col.add_child(_bar)
	var note := CU.text("Preparing effects", 15, T.MUTED, T.TEXT_600)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(note)
	_stage = Node2D.new()   # step 3's renders: under the background, but on screen so they are drawn
	_stage.position = Vector2(640, 360)
	_under.add_child(_stage)

func _run() -> void:
	while not HunFXEffect.catch_up():
		await get_tree().process_frame
	for i in range(0, _ids.size(), BATCH):
		var batch: Array[HunFX2D] = []
		for id: String in _ids.slice(i, i + BATCH):
			var fx := MageFx.play(id, _stage, Vector2.ZERO, 100.0, HunFX2D.View.THREE_QUARTER, 512)   # the game's own path and size
			fx.auto_free = false
			fx.modulate.a = 0.01   # faint, yet drawn (Godot skips under 0.007): its 2D blend compiles too. Premultiplied
			# blending keeps the colour at full strength whatever the alpha, which is why it sits under the background.
			if is_instance_valid(fx.effect):
				fx.effect.emit_all_layers()   # late layers too, not only what the first frames of the timeline show
			batch.append(fx)
		for f in DRAW_FRAMES:
			await get_tree().process_frame
		for fx in batch:
			fx.queue_free()
		_drawn = mini(i + BATCH, _ids.size())
	while not SheetFrames.fx_loaded():
		await get_tree().process_frame
	_done = true

func _process(delta: float) -> void:
	if _bar == null:
		return
	_t += delta
	var real := 1.0
	var goal := 1.0
	if not _done:
		SheetFrames.fx_loaded()   # takes what the loader threads finished, so its progress counts from the start
		var n := maxf(1.0, _ids.size())
		real = LOAD_SHARE * (1.0 - HunFXEffect.pending() / n) + ART_SHARE * SheetFrames.fx_progress() \
			+ (1.0 - LOAD_SHARE - ART_SHARE) * _drawn / n
		goal = minf(HOLD, maxf(real, 1.0 - exp(-(Time.get_ticks_msec() - _start_ms) / 1000.0 / PACE)))   # real progress only ever pushes it ahead
	_shown = move_toward(_shown, goal, delta * SPEED)
	_bar.frac = floorf(_shown * 24.0) / 24.0   # stepped, like the loading screen
	_bar.queue_redraw()
	if _done and not _left and _t >= MIN_TIME and _shown >= 1.0:
		_left = true
		Wipe.scene(Net.MENU_SCENE)

## One of each kind of 2D draw the game makes (lines, strips, arcs, raw primitives, polygons, text, Line2D...), at 1%
## alpha. 2D needs a GPU pipeline per kind of draw, built on its first use (~25 ms each, cold): a spell's first ring or
## trail would otherwise stutter the fight. A new kind of draw (e.g. draw_multimesh) belongs here.
class Sampler extends Node2D:
	func _init() -> void:
		position = Vector2(8, 8)
		modulate.a = 0.01   # Godot skips items under 0.007
		var line := Line2D.new()
		line.points = PackedVector2Array([Vector2.ZERO, Vector2(6, 2), Vector2(10, 0)])
		line.width = 3.0
		add_child(line)
		var round_line := Line2D.new()
		round_line.points = line.points
		round_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
		round_line.joint_mode = Line2D.LINE_JOINT_ROUND
		round_line.texture = ImpactFx._spark_texture()
		round_line.texture_mode = Line2D.LINE_TEXTURE_STRETCH
		add_child(round_line)
		var poly := Polygon2D.new()
		poly.polygon = PackedVector2Array([Vector2.ZERO, Vector2(8, 0), Vector2(4, 6)])
		add_child(poly)
		var label := Label.new()
		label.text = "0"
		add_child(label)
		for c: CanvasItem in get_children():
			c.use_parent_material = true   # drawn with the sampler's material too

	func _draw() -> void:
		var c := Color.WHITE
		var tex := ImpactFx._spark_texture()
		var pts := PackedVector2Array([Vector2.ZERO, Vector2(6, 2), Vector2(10, 0), Vector2(12, 6)])
		draw_rect(Rect2(0, 0, 4, 4), c)
		draw_rect(Rect2(0, 0, 4, 4), c, false)
		draw_rect(Rect2(0, 0, 4, 4), c, false, 2.0)
		draw_line(Vector2.ZERO, Vector2(8, 8), c)
		draw_line(Vector2.ZERO, Vector2(8, 8), c, 3.0)
		draw_line(Vector2.ZERO, Vector2(8, 8), c, 3.0, true)
		draw_dashed_line(Vector2.ZERO, Vector2(8, 0), c, 2.0)
		draw_polyline(pts, c)
		draw_polyline(pts, c, 3.0)
		draw_polyline(pts, c, 3.0, true)
		draw_polyline_colors(pts, PackedColorArray([c, c, c, c]), 3.0)
		draw_arc(Vector2.ZERO, 6.0, 0.0, TAU, 12, c)
		draw_arc(Vector2.ZERO, 6.0, 0.0, TAU, 12, c, 3.0)
		draw_arc(Vector2.ZERO, 6.0, 0.0, PI, 12, c, 3.0, true)
		draw_circle(Vector2.ZERO, 4.0, c)
		draw_circle(Vector2.ZERO, 4.0, c, false, 2.0)
		draw_multiline(pts, c)
		draw_multiline(pts, c, 2.0)
		draw_colored_polygon(pts, c)
		draw_colored_polygon(pts, c, PackedVector2Array([Vector2.ZERO, Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]), tex)
		draw_polygon(pts, PackedColorArray([c, c, c, c]))
		draw_primitive(PackedVector2Array([Vector2.ZERO]), PackedColorArray([c]), PackedVector2Array())
		draw_primitive(PackedVector2Array([Vector2.ZERO, Vector2(4, 0)]), PackedColorArray([c, c]), PackedVector2Array())
		draw_primitive(PackedVector2Array([Vector2.ZERO, Vector2(4, 0), Vector2(0, 4)]), PackedColorArray([c, c, c]),
			PackedVector2Array([Vector2.ZERO, Vector2(1, 0), Vector2(0, 1)]), tex)
		draw_primitive(pts, PackedColorArray([c, c, c, c]), PackedVector2Array())
		draw_texture(tex, Vector2.ZERO)
		draw_texture_rect(tex, Rect2(0, 0, 4, 4), true)
		draw_texture_rect_region(tex, Rect2(0, 0, 4, 4), Rect2(0, 0, 2, 2))
		draw_string(ThemeDB.fallback_font, Vector2(0, 8), "0")
		draw_string_outline(ThemeDB.fallback_font, Vector2(0, 8), "0", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 2)

## The team's logo (OPTICS, with its band jitter), playing in a loop. Godot has no GIF import, so
## assets/b-optics-band-jitter.gif was cut into assets/ui/optics/: cropped to the letters, the black keyed out to
## transparent (so it sits on any background), 960 px wide for a 1080p screen, each repeated frame stored once.
class TeamLogo extends TextureRect:
	const DIR := "res://assets/ui/optics/"
	const FRAMES := 41
	## The GIF's frames in order (an index into DIR) and how long each shows, in ms.
	const SEQ := [0,1,2,3,4,5,6,7,8,9,10,11,12,13,0,14,15,16,17,18,19,20,21,22,23,20,4,24,25,26,27,28,29,30,3,14,31,32,1,0,33,25,0,11,34,0,2,21,35,36,13,26,37,8,9,38,12,39,28,23,40,14,32,35,34,19,2,0]
	const MS := [330,60,40,50,40,70,40,120,50,40,80,40,50,140,290,40,50,40,50,40,30,60,40,210,80,60,70,50,90,40,50,80,180,40,50,40,70,60,130,460,50,40,130,50,40,180,70,40,60,30,40,40,70,50,110,70,40,160,40,40,70,40,40,260,50,60,120,170]

	var _tex: Array[Texture2D] = []
	var _at := 0
	var _left := 0.0

	func _init() -> void:
		for i in FRAMES:
			_tex.append(load(DIR + "%02d.png" % i))
		expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # smooth art, not pixel art (the project default is Nearest)
		custom_minimum_size = Vector2(WIDTH, WIDTH * _tex[0].get_height() / _tex[0].get_width())
		texture = _tex[SEQ[0]]
		_left = MS[0] / 1000.0

	func _process(delta: float) -> void:
		_left -= delta
		while _left <= 0.0:
			_at = (_at + 1) % SEQ.size()
			_left += MS[_at] / 1000.0
			texture = _tex[SEQ[_at]]
