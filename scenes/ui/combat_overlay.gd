extends Node
## The prototype's combat extras that are not part of a bar: the slam callouts (3 2 1, FIGHT!, SPLASH!), the blurred
## scrim behind the countdown, the "N kills from winning" strip, the red low-health glow and the green heal glow.

const CU := preload("res://scripts/ui/chita_ui.gd")
const T := preload("res://scripts/ui/chita_theme.gd")
const SCRIM := preload("res://scripts/ui/scrim.gdshader")
const VIG := preload("res://scripts/ui/vignette.gdshader")
const NOTICE := {"splash": Color("#46e2c6"), "crown": Color("#ffd982"), "regicide": Color("#ff6a4d"), "drop": Color("#9fdc6f")}   ## strip colours by kind
const LOW_BELOW := 0.35            ## the red glow starts under this share of health
const HEAL_MIN := 0.04             ## a heal smaller than this share of max health does not flash
const HEAL_TIME := 1.1

var arena: Node
var _scrim: ColorRect
var _low: ColorRect
var _heal: ColorRect
var _fx: CanvasLayer
var _back: CanvasLayer
var _callout: Control
var _warn: Control
var _watched: Player
var _toast: Control
var _was_ready := false
var _heal_t := 0.0
var _low_a := 0.0
var _clock := 0.0

func _ready() -> void:
	var back := CanvasLayer.new()   # under the HUD, over the world: the scrim blurs the arena but not the bars
	back.layer = 7
	add_child(back)
	_back = back
	_scrim = ColorRect.new()
	_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = SCRIM
	mat.set_shader_parameter("tint", Color(5 / 255.0, 12 / 255.0, 18 / 255.0, 0.5))
	_scrim.material = mat
	_scrim.modulate.a = 0.0
	back.add_child(_scrim)
	_fx = CanvasLayer.new()
	_fx.layer = 9
	add_child(_fx)
	_low = _glow(Color(1.0, 0.16, 0.24))
	_heal = _glow(Color(0.43, 1.0, 0.59))

func _glow(color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = VIG
	m.set_shader_parameter("col", color)
	r.material = m
	_back.add_child(r)   # under the bars, like the prototype's vignettes
	return r

func _local() -> Player:
	if arena == null:
		return null
	if "_players" in arena:
		return arena._players.get(Net.local_id())
	if "_player" in arena and is_instance_valid(arena._player):   # the gym keeps a single player, and respawns it on a hero change
		return arena._player
	return null

func _process(delta: float) -> void:
	_clock += delta
	var p := _local()
	if p != null and p != _watched:
		_watched = p
		p.healed.connect(_on_healed.bind(p))
		p.ult_cast.connect(_on_ult_cast)
		_was_ready = false
	if p != null:   # the ult just filled: a toast and a chime
		var full := p.ult_ready()
		if full and not _was_ready and not p.down:
			ult_ready_tag()
			Sfx.play("coin", Vector2.INF, -3.0, 1.3)
		_was_ready = full
	var low := 0.0
	if p != null and p.max_hp > 0 and not p.down:
		var ratio := clampf(float(p.hp) / p.max_hp, 0.0, 1.0)
		if ratio < LOW_BELOW:
			low = 1.0 - ratio / LOW_BELOW
	# low health: the prototype's red inset glow, wider and brighter the lower you are, breathing 1.3 s down to 0.5 s
	var period := 1.3 - low * 0.8
	var pulse := 0.5 - 0.5 * cos(_clock * TAU / period)
	var target := lerpf(0.3 + low * 0.45, 1.0, pulse) if low > 0.0 else 0.0
	_low_a = move_toward(_low_a, target, delta * 3.0)
	var lm: ShaderMaterial = _low.material
	lm.set_shader_parameter("col", Color(1.0, 40 / 255.0, 60 / 255.0, 0.45 + low * 0.5))
	lm.set_shader_parameter("start", 0.75 - low * 0.3)
	lm.set_shader_parameter("stop", 1.4)
	lm.set_shader_parameter("intensity", _low_a)
	# heal: a green flash that swells in 22% of 1.1 s and ebbs out
	_heal_t = maxf(_heal_t - delta, 0.0)
	var k := 1.0 - _heal_t / HEAL_TIME
	var op := 0.0
	if _heal_t > 0.0:
		op = k / 0.22 if k < 0.22 else pow(1.0 - (k - 0.22) / 0.78, 1.5)
	var hm: ShaderMaterial = _heal.material
	hm.set_shader_parameter("col", Color(110 / 255.0, 1.0, 150 / 255.0, 0.55))
	hm.set_shader_parameter("start", 0.45)
	hm.set_shader_parameter("stop", 1.3)
	hm.set_shader_parameter("intensity", op)

## The kit bar's ult tile in screen space (empty when there is no panel for the local player).
func _ult_rect() -> Rect2:
	if arena == null:
		return Rect2()
	for n in arena.find_children("*", "HeroPanel", true, false):
		if n.player == _watched:
			var c: int = n.columns().find(Player.ULT_SLOT)
			if c < 0:
				return Rect2()
			return n.get_global_transform() * n.column_rect(c)
	return Rect2()

## The ult just filled: a small gold tag rises over the tile and bobs there for a couple of seconds.
func ult_ready_tag() -> void:
	var r := _ult_rect()
	if r.size == Vector2.ZERO:
		return
	if is_instance_valid(_toast):
		_toast.queue_free()
	var t := ReadyTag.new()
	t.tile = r
	_fx.add_child(t)
	_toast = t

## Cast: the stored energy bursts out of the tile and the ult's name rises from it.
func _on_ult_cast(title: String, blurb: String) -> void:
	if is_instance_valid(_toast):
		_toast.queue_free()   # the READY tag goes with the charge
	var r := _ult_rect()
	if r.size == Vector2.ZERO:
		callout(title.to_upper(), blurb.get_slice(".", 0).strip_edges())
		return
	var b := UltBurst.new()
	b.tile = r
	b.title = title.to_upper()
	b.blurb = blurb.get_slice(".", 0).strip_edges()
	_fx.add_child(b)

class ReadyTag extends Control:
	var tile := Rect2()
	var _age := 0.0

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func _process(delta: float) -> void:
		_age += delta
		if _age >= 2.4:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		var inn := clampf(_age / 0.2, 0.0, 1.0)
		var out := clampf((2.4 - _age) / 0.25, 0.0, 1.0)
		modulate.a = minf(inn, out)
		var f := T.DISPLAY
		var label := "ULT READY"
		var tw := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		var bob := -3.0 if int(_age * 3.0) % 2 == 1 else 0.0
		var box := Rect2(Vector2(roundf(tile.get_center().x - (tw + 24.0) / 2.0), tile.position.y - 46.0 + bob + 12.0 * (1.0 - inn)), Vector2(tw + 24.0, 28.0))
		draw_rect(box.grow(3.0), T.INK)
		draw_rect(box, T.GOLD)
		draw_rect(Rect2(box.position, Vector2(box.size.x, 3.0)), T.GOLD_HI)
		draw_string_outline(f, box.position + Vector2(12.0, 20.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 3, T.INK)
		draw_string(f, box.position + Vector2(12.0, 20.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, T.CREAM)
		var tip := Vector2(box.get_center().x, box.end.y + 8.0)   # an arrow down at the tile
		draw_colored_polygon(PackedVector2Array([tip + Vector2(-9, -9), tip + Vector2(9, -9), tip + Vector2(0, 3)]), T.INK)
		draw_colored_polygon(PackedVector2Array([tip + Vector2(-6, -8), tip + Vector2(6, -8), tip + Vector2(0, -1)]), T.GOLD)

## The ult leaving its tile: an additive fireball (flash, shockwave, flames and embers) under the rising name.
class UltBurst extends Control:
	const LIFE := 1.6
	var tile := Rect2()
	var title := ""
	var blurb := ""
	var _age := 0.0

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var fx := UltFx.new()
		fx.tile = tile
		fx.seed_text = title
		var add := CanvasItemMaterial.new()
		add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		fx.material = add
		add_child(fx)

	func _process(delta: float) -> void:
		_age += delta
		if _age >= LIFE:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		var c := tile.get_center()
		var rise := clampf(_age / 0.5, 0.0, 1.0)
		var a2 := clampf((LIFE - _age) / 0.35, 0.0, 1.0) * clampf(_age / 0.08, 0.0, 1.0)
		var ty := tile.position.y - 22.0 - 36.0 * (1.0 - pow(1.0 - rise, 3.0))
		var f := T.DISPLAY
		var fs := int(24.0 * (1.0 + 0.35 * (1.0 - rise)))
		var tw := f.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var x := clampf(c.x - tw / 2.0, 8.0, size.x - tw - 8.0)
		draw_string_outline(f, Vector2(x, ty), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(T.INK, a2))
		draw_string(f, Vector2(x, ty), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(T.GOLD_HI, a2))
		if blurb != "":
			var sw := T.TEXT_600.get_string_size(blurb, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			var sx := clampf(c.x - sw / 2.0, 8.0, size.x - sw - 8.0)
			draw_string_outline(T.TEXT_600, Vector2(sx, ty + 18.0), blurb, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(T.INK, a2))
			draw_string(T.TEXT_600, Vector2(sx, ty + 18.0), blurb, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(T.CREAM, a2))

class UltFx extends Control:
	const LIFE := 1.2
	const S := 0.5   ## overall size of the burst (distances, radii and line widths)
	var tile := Rect2()
	var seed_text := ""
	var _age := 0.0
	var _flames: Array[Dictionary] = []
	var _embers: Array[Dictionary] = []

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(seed_text)
		for i in 46:   # flames: they leave the tile fast, slow down, and lick upward as they die
			var a := rng.randf_range(-PI * 0.97, -PI * 0.03) if i % 3 != 0 else rng.randf_range(0.0, TAU)
			_flames.append({"v": Vector2.from_angle(a) * rng.randf_range(60.0, 260.0), "life": rng.randf_range(0.45, 0.95),
				"r": rng.randf_range(7.0, 16.0), "d": rng.randf_range(0.0, 0.14), "o": rng.randf_range(0.0, TAU)})
		for i in 22:   # embers: small and bright, they arc up and fall
			var a := rng.randf_range(-PI * 0.9, -PI * 0.1)
			_embers.append({"v": Vector2.from_angle(a) * rng.randf_range(160.0, 380.0), "life": rng.randf_range(0.6, 1.1), "d": rng.randf_range(0.0, 0.2)})

	func _process(delta: float) -> void:
		_age += delta
		queue_redraw()

	## white-hot to yellow to orange to red to nothing.
	static func fire(t: float, alpha: float) -> Color:
		var stops: Array[Color] = [Color(1.0, 0.86, 0.4), Color(1.0, 0.6, 0.16), Color(0.95, 0.3, 0.08), Color(0.55, 0.1, 0.05)]
		var x := clampf(t, 0.0, 1.0) * 3.0
		var i := mini(int(x), 2)
		var c := stops[i].lerp(stops[i + 1], x - i)
		return Color(c, alpha)

	func _draw() -> void:
		var c := tile.get_center()
		# the flash: a hot core that blooms and collapses
		var kf := clampf(_age / 0.35, 0.0, 1.0)
		if kf < 1.0:
			var r := (26.0 + 70.0 * sqrt(kf)) * S
			for k in 5:
				draw_circle(c, r * (1.0 - k * 0.16), fire(0.2 + k * 0.12, (1.0 - kf) * 0.12))
		# shockwaves: thin rings of heat
		for k in 2:
			var t := clampf((_age - k * 0.1) / 0.55, 0.0, 1.0)
			if t <= 0.0 or t >= 1.0:
				continue
			var e := 1.0 - pow(1.0 - t, 3.0)
			draw_arc(c, (24.0 + 160.0 * e) * S, 0.0, TAU, 64, fire(0.2 + t * 0.4, (1.0 - t) * 0.8), (6.0 * (1.0 - t) + 1.0) * S + 0.5, true)
			draw_arc(c, (24.0 + 160.0 * e - 5.0) * S, 0.0, TAU, 64, fire(0.0, (1.0 - t) * 0.35), 2.0, true)
		# flames
		for fl: Dictionary in _flames:
			var life: float = fl.life
			var t := (_age - float(fl.d)) / life
			if t <= 0.0 or t >= 1.0:
				continue
			var v: Vector2 = fl.v
			var drag := 1.0 - pow(1.0 - t, 2.5)
			var wobble := sin(_age * 14.0 + float(fl.o)) * 6.0 * t * S
			var p := c + v * drag * 0.9 * S + Vector2(wobble, -70.0 * t * t * S)   # heat carries it up
			var r := float(fl.r) * (1.0 - t * 0.75) * S
			var tt := t * 0.9
			draw_circle(p, r * 1.6, fire(tt + 0.15, (1.0 - t) * 0.07))   # the soft halo
			draw_circle(p, r, fire(tt + 0.1, (1.0 - t) * 0.42))
			draw_circle(p, r * 0.45, fire(tt * 0.3, (1.0 - t) * 0.55))   # the hot heart
		# embers
		for em: Dictionary in _embers:
			var life: float = em.life
			var t := (_age - float(em.d)) / life
			if t <= 0.0 or t >= 1.0:
				continue
			var v: Vector2 = em.v
			var p := c + v * t * 0.9 * S + Vector2(0.0, 220.0 * t * t * S)
			draw_circle(p, 2.0 * (1.0 - t * 0.5), fire(0.1, 1.0 - t))
			draw_circle(p, 3.5 * (1.0 - t * 0.5), fire(0.4, (1.0 - t) * 0.25))

func _on_healed(amount: int, p: Player) -> void:
	if amount >= p.max_hp * HEAL_MIN:
		_heal_t = HEAL_TIME

## The word that slams in. "" (gold) and "count" (cream) are the big centre words of the countdown; every other kind is the
## small strip under the score plate, so a ring-out, a crown change or a big drop never covers the fight.
func callout(text: String, sub := "", kind := "", hold := 1.1) -> void:
	if is_instance_valid(_callout):
		_callout.queue_free()
	var vp := get_viewport().get_visible_rect().size
	var small_mode := kind != "" and kind != "count"   # every notice but 3-2-1-FIGHT! is the small strip
	var w := 700.0 if small_mode else 1100.0
	var h := 110.0 if small_mode else 300.0
	var c := Control.new()
	c.size = Vector2(w, h)
	c.position = Vector2(vp.x / 2.0 - w / 2.0, 158.0 if small_mode else vp.y * 0.38 - 150.0)
	c.pivot_offset = c.size / 2.0
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var px := 150 if kind == "count" else (40 if small_mode else 110)
	var col: Color = NOTICE.get(kind, T.GOLD_HI) if kind != "count" else T.CREAM
	var big := _label(text, px, col, T.DISPLAY, 5 if small_mode else 12)
	big.position = Vector2(0, 0 if small_mode else 40)
	big.size = Vector2(w, 56.0 if small_mode else 200.0)
	c.add_child(big)
	if sub != "":
		var line := _label(sub, 16 if small_mode else 24, T.CREAM, T.TEXT_600, 4 if small_mode else 6)
		line.position = Vector2(0, 54.0 if small_mode else 214.0)
		line.size = Vector2(w, 28.0 if small_mode else 40.0)
		c.add_child(line)
	c.scale = Vector2(2, 2) if small_mode else Vector2(3, 3)
	c.modulate.a = 0.0
	_fx.add_child(c)
	_callout = c
	var t := c.create_tween()   # slam in, hold, drift up and fade (the prototype's @keyframes slam, 0.9 s)
	t.tween_property(c, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(c, "modulate:a", 1.0, 0.16)
	t.tween_interval(0.56 if not small_mode else hold)
	t.tween_property(c, "position:y", c.position.y - (vp.y * 0.12 if not small_mode else 14.0), 0.18)
	t.parallel().tween_property(c, "modulate:a", 0.0, 0.18)
	t.tween_callback(c.queue_free)

func _label(text: String, px: int, col: Color, font: Font, outline: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", T.INK)
	l.add_theme_constant_override("outline_size", outline)
	return l

## 3, 2, 1 over a blurred arena with the kit bar dimmed; returns as FIGHT! lands, which is when the match is released.
func count_to_fight(goal := "") -> void:
	_scrim_to(1.0)
	_dim_bars(true)
	for n in [3, 2, 1]:
		await get_tree().create_timer(0.3 if n == 3 else 1.0).timeout
		callout(str(n), "Get ready", "count")
	await get_tree().create_timer(1.0).timeout
	callout("FIGHT!", goal)
	await get_tree().create_timer(0.9).timeout   # the match starts when FIGHT! has gone, so everyone leaves on the same beat
	_dim_bars(false)
	_scrim_to(0.0)

func _scrim_to(a: float) -> void:
	var t := _scrim.create_tween()
	t.tween_property(_scrim, "modulate:a", a, 0.3)

func _dim_bars(on: bool) -> void:
	for n in arena.find_children("*", "HeroPanel", true, false):
		n.modulate = Color(0.78, 0.78, 0.78) if on else Color.WHITE

## "X is N kills from winning": a plate under the score, three seconds. `mine` = it is you.
func warn(who: String, remaining: int, mine: bool) -> void:
	if is_instance_valid(_warn):
		_warn.queue_free()
	var w := Warn.new()
	w.text = "%s %d %s from winning" % ["You are" if mine else who + " is", remaining, "kill" if remaining == 1 else "kills"]
	w.col = T.GOLD_HI if mine else Color("#ff6a4d")
	_fx.add_child(w)
	_warn = w

class Warn extends Control:
	var text := ""
	var col := Color.WHITE
	var _age := 0.0

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func _process(delta: float) -> void:
		_age += delta
		if _age >= 3.0:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		var f := T.DISPLAY
		var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		var box := Rect2(roundf((size.x - tw - 32.0) / 2.0), 108.0, tw + 32.0, 40.0)
		CU.draw_plate(self, box, 1.0)
		var base := box.position.y + 26.0
		draw_string_outline(f, Vector2(box.position.x + 16.0, base), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 4, T.INK)
		draw_string(f, Vector2(box.position.x + 16.0, base), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, col)
