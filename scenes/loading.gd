extends Control
## The loading screen shown between hero select and the arena (prototype: #loading). Every player's pick is revealed
## in the slot they held: covered panels slide in, then one by one the cover drops, the hero shows as a black
## silhouette and a light band sweeps down it. The bar tracks ResourceLoader.load_threaded_get_status, with a
## minimum on-screen time so the reveal always finishes.

const T := preload("res://scripts/ui/chita_theme.gd")
const CU := preload("res://scripts/ui/chita_ui.gd")
const SOFT := preload("res://assets/ui/menu/soft_dim.gdshader")

const MIN_TIME := 4.2      ## seconds on screen at least
const END_HOLD := 0.5      ## after the bar is full
const CARD_H := 440.0
const CARD_W := 270.0
const GAP := 20.0
const TIPS := ["Knock rivals into the sea: a ring-out scores the most.", "Hold the crown to earn points every second.",
	"Your ult charges when you deal or take damage.", "Dash through danger: it is a shared move, not a skill.",
	"Stand still while drawing to fill power skills faster."]

var _t := 0.0
var _cards: Array[Card] = []
var _bar: Bar
var _tip: Label
var _pct: Label
var _last_pct := -1
var _left := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	ResourceLoader.load_threaded_request(Net.MATCH_SCENE)
	var back := ColorRect.new()
	back.color = T.DEEP
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var shot := TextureRect.new()
	var path := "res://assets/ui/menu/arenas/arena_%d.jpg" % Net.arena
	shot.texture = load(path) if ResourceLoader.exists(path) else load("res://assets/ui/menu/arena.jpg")
	shot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	shot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shot.pivot_offset = Vector2(640, 360)
	shot.scale = Vector2.ONE * 1.06
	var mat := ShaderMaterial.new()
	mat.shader = SOFT
	mat.set_shader_parameter("bright", 0.3)
	shot.material = mat
	add_child(shot)
	var veil := Veil.new()
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)
	_header()
	_build_cards()
	_footer()

func _header() -> void:
	add_child(CU.heading("Get ready"))   # the same title as the other screens
	var row := HBoxContainer.new()
	row.position = Vector2(52, 88)
	row.size = Vector2(1176, 26)
	row.add_theme_constant_override("separation", 14)
	add_child(row)
	var chip := PanelContainer.new()
	chip.add_theme_stylebox_override("panel", T.box(T.GOLD, T.GOLD, 0, 0, Vector4(12, 1, 12, 3)))
	chip.add_child(CU.text("Free-for-all" if str(Net.settings.get("mode", "ffa")) == "ffa" else "Teams", 15, T.INK, T.TEXT_700))
	row.add_child(chip)
	var info := CU.text("%s · %s · Arena: %s" % ["Practice vs bots" if Net.solo else "Online match",
		str(GameMode.cfg(Net.mode).name), str(Arenas.info(Net.arena).name)], 15, T.MUTED, T.TEXT_600)
	info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(info)

func _build_cards() -> void:
	var rows: Array = Net.roster.keys().map(func(id: int) -> Dictionary:
		var r: Dictionary = Net.roster[id]
		return {"id": id, "slot": int(r.slot), "name": str(r.name), "hero": str(r.hero)})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.slot < b.slot)
	var n := rows.size()
	# up to 6 players fit one row (cards shrink); 7-8 go to two rows. Cards are always drawn 270 x 440 and scaled.
	var per := n if n <= 6 else ceili(n / 2.0)
	var nrows := ceili(float(n) / per)
	var area_h := 460.0
	var sc := minf(1.0, minf((1140.0 - (per - 1) * GAP) / (per * CARD_W), (area_h - (nrows - 1) * GAP) / (nrows * CARD_H)))
	var cw := CARD_W * sc
	var ch := CARD_H * sc
	var top := 128.0 if nrows == 1 and sc >= 1.0 else 128.0 + (area_h - (nrows * ch + (nrows - 1) * GAP)) / 2.0
	for i in n:
		var r: Dictionary = rows[i]
		var row := i / per
		var in_row := mini(per, n - row * per)
		var col := i % per
		var x0 := (1280.0 - (in_row * cw + (in_row - 1) * GAP)) / 2.0
		var c := Card.new()
		c.hero = Hero.by_id(r.hero)
		c.slot = int(r.slot)
		c.pname = "You" if r.id == Net.local_id() else r.name
		c.me = r.id == Net.local_id()
		c.size = Vector2(CARD_W, CARD_H)
		c.scale = Vector2(sc, sc)
		c.base = Vector2(x0 + col * (cw + GAP), top + row * (ch + GAP))
		c.position = c.base
		add_child(c)
		_cards.append(c)
		c.t_in = 0.12 + i * 0.11
		c.t_rv = 0.9 + i * 0.42 if n <= 4 else 0.9 + i * (1.68 / n)
		c.setup()

func _footer() -> void:
	var box := Control.new()
	box.position = Vector2(52, 720 - 34 - 56)
	box.size = Vector2(1176, 56)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_tip = CU.text(TIPS.pick_random(), 16, T.CREAM, T.TEXT_600)
	_tip.position = Vector2(0, 0)
	box.add_child(_tip)
	_pct = CU.text("0%", 16, T.MUTED, T.TEXT_600)
	_pct.position = Vector2(1176 - 60, 0)
	_pct.size = Vector2(60, 24)
	_pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	box.add_child(_pct)
	_bar = Bar.new()
	_bar.position = Vector2(0, 38)
	_bar.size = Vector2(1176, 18)
	box.add_child(_bar)

func _process(delta: float) -> void:
	_t += delta
	var prog := []
	var status := ResourceLoader.load_threaded_get_status(Net.MATCH_SCENE, prog)
	var loaded := status == ResourceLoader.THREAD_LOAD_LOADED
	var real: float = 1.0 if loaded else (float(prog[0]) if prog.size() > 0 else 0.0)
	var timed := clampf((_t - 0.4) / (MIN_TIME - 0.4), 0.0, 1.0)
	var f := minf(timed, real if not loaded else 1.0)
	_bar.frac = floorf(f * 24.0) / 24.0   # 24 steps, like the prototype's steps(24)
	_bar.queue_redraw()
	var pct := int(floorf(f * 10.0)) * 10
	if pct != _last_pct:
		_last_pct = pct
		_pct.text = "%d%%" % pct
		if pct > 0 and (pct / 10) % 3 == 0:
			_tip.text = TIPS.pick_random()
	for c in _cards:
		c.tick(_t)
	var fx_ready := HunFXEffect.catch_up() and SheetFrames.fx_loaded()   # normally done on the boot screen; matters only when it was skipped (--solo)
	if not _left and _t >= MIN_TIME + END_HOLD and loaded and fx_ready:
		_left = true
		var scene := ResourceLoader.load_threaded_get(Net.MATCH_SCENE) as PackedScene
		Wipe.to(func() -> void: get_tree().change_scene_to_packed(scene))

## Soft dark edges: clear in the middle, 75% deep sea at the border (an elliptical radial, like the prototype's veil).
class Veil extends TextureRect:
	func _init() -> void:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		g.colors = PackedColorArray([Color(0.02, 0.047, 0.07, 0.0), Color(0.02, 0.047, 0.07, 0.0), Color(0.02, 0.047, 0.07, 0.75)])
		var tex := GradientTexture2D.new()
		tex.gradient = g
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.45)
		tex.fill_to = Vector2(1.15, 0.45)
		tex.width = 256
		tex.height = 256
		texture = tex
		expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		stretch_mode = TextureRect.STRETCH_SCALE

## The stepped gold progress bar: ink well, 3 px padding, 9 px gold / 3 px dark-gold stripes.
class Bar extends Control:
	var frac := 0.0
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), T.INK)
		var inner := Rect2(6, 6, size.x - 12, size.y - 12)
		var w := inner.size.x * frac
		var x := 0.0
		while x < w:
			draw_rect(Rect2(inner.position.x + x, inner.position.y, minf(9.0, w - x), inner.size.y), T.GOLD)
			if x + 9.0 < w:
				draw_rect(Rect2(inner.position.x + x + 9.0, inner.position.y, minf(3.0, w - x - 9.0), inner.size.y), Color("#d99a2c"))
			x += 12.0

## One player's panel: covered ("?"), then revealed.
class Card extends Control:
	var hero: Hero
	var slot := 0
	var pname := ""
	var me := false
	var base := Vector2.ZERO   ## resting position
	var t_in := 0.0   ## when it slides in
	var t_rv := 0.0   ## when the cover drops
	var _t := 0.0
	var _spr: AnimatedSprite2D
	var _played_in := false
	var _played_rv := false
	var _glow: GradientTexture2D

	func setup() -> void:
		clip_contents = false
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_spr = AnimatedSprite2D.new()
		_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_spr.visible = false
		var color: String = Hero.COLOR_ORDER[slot % Hero.COLOR_ORDER.size()]
		var dirs := hero.dir_frames(color)
		_spr.sprite_frames = dirs[SheetFrames.facing_index(Vector2.DOWN)]
		var tex := _spr.sprite_frames.get_frame_texture(&"idle", 0)
		if tex:
			var s := 256.0 / float(tex.get_height())
			_spr.scale = Vector2(s, s)
		_spr.position = Vector2(size.x * 0.5, 3.0 + 18.0 + 128.0)
		add_child(_spr)
		_spr.play(&"idle")
		_spr.frame = (slot * 3) % maxi(_spr.sprite_frames.get_frame_count(&"idle"), 1)
		modulate.a = 0.0
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.74])
		g.colors = PackedColorArray([Color("#0b141b").lerp(hero.basic_color, 0.55), Color("#0b141b")])
		_glow = GradientTexture2D.new()
		_glow.gradient = g
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.62)
		_glow.fill_to = Vector2(1.3, 0.62)
		_glow.width = 128
		_glow.height = 128

	func tick(t: float) -> void:
		_t = t
		var a := clampf((t - t_in) / 0.35, 0.0, 1.0)
		modulate.a = a
		position.y = base.y + (1.0 - _back(a)) * 24.0 * scale.y
		if a > 0.0 and not _played_in:
			_played_in = true
			UiTone.hover()
		if t >= t_rv and not _played_rv:
			_played_rv = true
			_spr.visible = true
			UiTone.tone(440 + slot * 110, 0.1, "square", 0.05)
			if me:
				UiTone.ok()
		# the silhouette: black for the first 35% of 0.8 s, then colour, in 8 steps
		var k := clampf((t - t_rv) / 0.8, 0.0, 1.0)
		var stepped := floorf(k * 8.0) / 8.0
		_spr.self_modulate = Color.BLACK if (t >= t_rv and stepped < 0.35) else Color.WHITE
		queue_redraw()

	static func _back(x: float) -> float:   # cubic-bezier(.2,1.5,.4,1) feel: overshoot then settle
		var c1 := 1.70158
		var c3 := c1 + 1.0
		return 1.0 + c3 * pow(x - 1.0, 3.0) + c1 * pow(x - 1.0, 2.0)

	func _draw() -> void:
		var hc: Color = hero.basic_color
		var shut := _t < t_rv
		var w := size.x
		# card: ink frame, slate body, a dark ledge below
		draw_rect(Rect2(0, 12, w, size.y - 4), Color(0, 0, 0, 0.4) if false else Color(0, 0, 0, 0))
		draw_rect(Rect2(0, 8, w, size.y), Color(0, 0, 0, 0.4))
		draw_rect(Rect2(Vector2.ZERO, size), T.INK)
		draw_rect(Rect2(3, 3, w - 6, size.y - 6), T.SLATE)
		if me:
			_frame(Rect2(Vector2.ZERO, size), 3, T.GOLD)
			_frame(Rect2(Vector2(-3, -3), size + Vector2(6, 6)), 3, T.INK)
		# the view: radial tint of the hero colour on near-black, faint rays
		var view := Rect2(3, 3, w - 6, 316)
		draw_rect(view, Color("#0b141b"))
		var centre := Vector2(w * 0.5, 3.0 + 316.0 * 0.62)
		draw_texture_rect(_glow, view, false)
		for i in 20:
			var a0 := deg_to_rad(i * 18.0)
			var a1 := deg_to_rad(i * 18.0 + 6.0)
			var p0 := centre + Vector2.from_angle(a0) * 400.0
			var p1 := centre + Vector2.from_angle(a1) * 400.0
			var tri := PackedVector2Array([centre, p0, p1])
			var clipped := Geometry2D.intersect_polygons(tri, PackedVector2Array([view.position, Vector2(view.end.x, view.position.y), view.end, Vector2(view.position.x, view.end.y)]))
			for poly in clipped:
				draw_colored_polygon(poly, Color(1, 1, 1, 0.05))
		if shut:
			_cover(view)
		else:
			_sweep(view)
		# slot badge
		var badge := Rect2(8, 8, 36, 24)
		draw_rect(badge, T.GOLD if me else Color(0.024, 0.063, 0.086, 0.75))
		if not me:
			_frame(badge, 2, T.INK)
		draw_string(T.TEXT_700, Vector2(8 + 18 - 12, 8 + 18), "P%d" % (slot + 1), HORIZONTAL_ALIGNMENT_CENTER, 24, 14, T.INK if me else T.CREAM)
		# name + class tag
		var nm := hero.display_name if not shut else "?"
		var shown := not shut and _t >= t_rv + 0.25
		var nk := clampf((_t - t_rv - 0.25) / 0.3, 0.0, 1.0)
		if not shut and nk > 0.0:
			var off := (1.0 - floorf(nk * 4.0) / 4.0) * 14.0
			var al := floorf(nk * 4.0) / 4.0
			draw_string(T.DISPLAY, Vector2(0, 330.0 + 28.0 + off), nm, HORIZONTAL_ALIGNMENT_CENTER, w, 30, Color(T.CREAM, al))
			var tag := hero.archetype if hero.archetype != "" else "Hero"
			var fs := T.DISPLAY
			var tw := fs.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 24.0
			var tx := (w - tw) * 0.5
			draw_rect(Rect2(tx, 330.0 + 40.0 + off, tw, 26), Color(hc, al))
			draw_string(fs, Vector2(tx, 330.0 + 40.0 + off + 19.0), tag, HORIZONTAL_ALIGNMENT_CENTER, tw, 15, Color(T.INK, al))
		# footer: who
		draw_rect(Rect2(3, size.y - 43, w - 6, 40), T.INK)
		draw_string(T.TEXT_600, Vector2(0, size.y - 43 + 26), pname, HORIZONTAL_ALIGNMENT_CENTER, w, 15, T.GOLD_HI if me else T.MUTED)

	func _frame(r: Rect2, th: float, col: Color) -> void:
		draw_rect(Rect2(r.position, Vector2(r.size.x, th)), col)
		draw_rect(Rect2(r.position + Vector2(0, r.size.y - th), Vector2(r.size.x, th)), col)
		draw_rect(Rect2(r.position, Vector2(th, r.size.y)), col)
		draw_rect(Rect2(r.position + Vector2(r.size.x - th, 0), Vector2(th, r.size.y)), col)

	## The covered panel: diagonal stripes and a big dim "?".
	func _cover(view: Rect2) -> void:
		draw_rect(view, Color("#13232e"))
		var span := view.size.x + view.size.y
		var x := 0.0
		var band := Color("#0f1c26")
		while x < span:
			# a 135deg stripe, 14 px wide every 28 px, clipped to the view
			var poly := PackedVector2Array([view.position + Vector2(x + 14.0, 0), view.position + Vector2(x + 28.0, 0),
				view.position + Vector2(x + 28.0 - view.size.y, view.size.y), view.position + Vector2(x + 14.0 - view.size.y, view.size.y)])
			var clip := Geometry2D.intersect_polygons(poly, PackedVector2Array([view.position, Vector2(view.end.x, view.position.y), view.end, Vector2(view.position.x, view.end.y)]))
			for p in clip:
				draw_colored_polygon(p, band)
			x += 28.0
		draw_string(T.DISPLAY, Vector2(0, view.position.y + view.size.y * 0.5 + 40.0), "?", HORIZONTAL_ALIGNMENT_CENTER, size.x, 120, Color(0.945, 0.918, 0.816, 0.22))

	## The light band that wipes down the silhouette as it turns to colour (70 px, 10 steps over 0.6 s).
	func _sweep(view: Rect2) -> void:
		var k := (_t - t_rv) / 0.6
		if k < 0.0 or k >= 1.0:
			return
		var s := floorf(k * 10.0) / 10.0
		var top := view.position.y - 70.0 + s * (316.0 + 70.0)
		var y0 := maxf(top, view.position.y)
		var y1 := minf(top + 70.0, view.end.y)
		if y1 <= y0:
			return
		var rows := 7
		for i in rows:
			var ya := top + 70.0 * i / rows
			var yb := top + 70.0 * (i + 1) / rows
			var a := 0.75 * sin(PI * (float(i) + 0.5) / rows)
			var ca := maxf(ya, view.position.y)
			var cb := minf(yb, view.end.y)
			if cb > ca:
				draw_rect(Rect2(view.position.x, ca, view.size.x, cb - ca), Color(1, 1, 1, a))
