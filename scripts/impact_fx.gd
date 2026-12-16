class_name ImpactFx extends RefCounted
## Fire-and-forget hit juice that the sprite sheets do not cover: a directional spark spray and a shockwave ring.

static var _dot: Texture2D

## A spray of sparks flying along `dir` (away from the attacker). `heavy` = more, faster, bigger.
static func sparks(parent: Node, pos: Vector2, dir: Vector2, color: Color, heavy := false) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var p := CPUParticles2D.new()
	p.position = pos
	p.z_index = 21
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 16 if heavy else 9
	p.lifetime = 0.32 if heavy else 0.24
	p.texture = _spark_texture()
	p.direction = dir if dir != Vector2.ZERO else Vector2.UP
	p.spread = 30.0 if dir != Vector2.ZERO else 180.0
	p.gravity = Vector2(0, 500)
	p.initial_velocity_min = 260.0 if heavy else 200.0
	p.initial_velocity_max = 620.0 if heavy else 420.0
	p.damping_min = 600.0
	p.damping_max = 900.0
	p.scale_amount_min = 0.5 if heavy else 0.35
	p.scale_amount_max = 1.0 if heavy else 0.7
	p.particle_flag_align_y = true   # streaks point the way they fly
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1))
	ramp.set_color(1, Color(color, 0.0))
	ramp.add_point(0.35, color.lightened(0.3))
	p.color_ramp = ramp
	parent.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)

const FLASH_SHADER := preload("res://scripts/flash_white.gdshader")

## The hit flash: `sprite` turns a solid white silhouette for `hold` s, then fades in 0.05 s (Wizard of Legend holds
## about 6 frames). Skips a sprite another shader owns (the Chaos Lord's phase, the Knight's jump).
static func flash_white(sprite: CanvasItem, hold := 0.07) -> void:
	if sprite == null or not sprite.is_inside_tree():
		return
	var m := sprite.material as ShaderMaterial
	if m == null:
		m = ShaderMaterial.new()
		m.shader = FLASH_SHADER
		sprite.material = m
	elif m.shader != FLASH_SHADER:
		return
	var old: Tween = sprite.get_meta("flash_tween") if sprite.has_meta("flash_tween") else null
	if old and old.is_valid():
		old.kill()
	m.set_shader_parameter("flash", 1.0)
	var t := sprite.create_tween()
	t.tween_interval(hold)
	t.tween_method(func(v: float) -> void: m.set_shader_parameter("flash", v), 1.0, 0.0, 0.05)
	sprite.set_meta("flash_tween", t)

## Chita: draws each of `shaders` a few times on a speck nobody sees, so their first real use (the first hit of a match)
## does not freeze the game while the GPU driver compiles them. A shader compiles on its first draw, not when it is
## loaded, and Godot never draws an item at alpha 0 or off screen: so the speck sits on screen at 1% alpha, under the floor.
## Call it with a parent that is on screen and in the same canvas as the real thing (GameCamera does it for every match).
## Any new shader used in combat (on a hit, a buff, a kill) belongs in a warm() call too.
static func warm(parent: Node, shaders: Array, at := Vector2.ZERO) -> void:
	if parent == null or not parent.is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	for s: Shader in shaders:
		var speck := Sprite2D.new()
		speck.texture = _spark_texture()
		speck.position = at
		speck.scale = Vector2.ONE * 0.25
		speck.modulate.a = 0.01   # Godot skips items under 0.007
		speck.z_as_relative = false
		speck.z_index = RenderingServer.CANVAS_ITEM_Z_MIN
		var m := ShaderMaterial.new()
		m.shader = s
		speck.material = m
		parent.add_child(speck)
		_drop_after(speck, 10)

## Every hero's hun0fx kit. Their particle shaders compile on first use, on the main thread (cold: ~35 ms each, ~220 ms
## with turbulence), and that froze the first hit of a match for up to a second. The boot screen (scenes/boot.gd) gets
## them all ready before the menu; warm_hero_fx() is the fallback when it was skipped (F6, --solo), and the kit of the
## hero being built still jumps that queue (each kit's warm()). A new hero's kit belongs in this list.
const HERO_FX_KITS := ["res://spells/knight_hunfx.gd", "res://spells/rogue_hunfx.gd", "res://spells/mage_fx.gd",
	"res://spells/ranger_hunfx.gd", "res://spells/paladin_hunfx.gd", "res://spells/shade_hunfx.gd", "res://spells/sorcerer_hunfx.gd"]
const GHOST_FX := "Knight_Slash"   ## small and without turbulence: cheap to draw for warm_3d

static func warm_hero_fx() -> void:
	HunFXEffect.preload_effects(hero_fx_ids())
	SheetFrames.preload_fx()   # the frame-sequence effect art too

## The additive 2D material (the ult burst), one for the whole run. Godot frees the shader behind a CanvasItemMaterial
## with the last material of its kind, so a new one per use compiled it again on every use (cold cache: ~30 ms).
## The boot screen draws with it once. Share materials like this one rather than making one per effect.
static var _additive: CanvasItemMaterial
static func additive() -> CanvasItemMaterial:
	if _additive == null:
		_additive = CanvasItemMaterial.new()
		_additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _additive

## Every hun0fx effect id the heroes play, each once.
static func hero_fx_ids() -> Array[String]:
	var ids: Array[String] = []
	for path: String in HERO_FX_KITS:
		for id: String in load(path).IDS:
			if not ids.has(id):
				ids.append(id)
	return ids

## Every 2D (canvas_item) shader in the game, found by walking res:// (the hun0fx pack's shaders are 3D, so addons/ is
## skipped). The boot screen draws each once, so a new shader is warmed without being listed anywhere. The list is kept for
## the whole run: a shader nothing holds is freed with its compiled code, and its next use would compile it again.
static var _canvas_shaders: Array[Shader] = []
static func canvas_shaders() -> Array[Shader]:
	if not _canvas_shaders.is_empty():
		return _canvas_shaders
	var out: Array[Shader] = _canvas_shaders
	var dirs: Array[String] = ["res://"]
	while not dirs.is_empty():
		var dir: String = dirs.pop_back()
		for sub in DirAccess.get_directories_at(dir):
			if not sub.begins_with(".") and not (dir == "res://" and sub in ["addons", "tests", "tools"]):
				dirs.append(dir.path_join(sub))
		for f in DirAccess.get_files_at(dir):
			f = f.trim_suffix(".remap")
			if f.get_extension() == "gdshader":
				var s := load(dir.path_join(f)) as Shader
				if s and s.get_mode() == Shader.MODE_CANVAS_ITEM:
					out.append(s)
	return out

## The first hun0fx effect drawn also sets up the 3D render the effects go through (~30 ms): a ghost does it at match
## start instead of on the first hit. The viewport renders even with the node at alpha 0.
static func warm_3d(parent: Node) -> void:
	if parent == null or not parent.is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	var fx := HunFX2D.new()
	fx.effect_id = GHOST_FX
	fx.canvas_size = Vector2i(64, 64)
	fx.modulate.a = 0.0
	parent.add_child(fx)
	_drop_after(fx, 10)

## Frames, not seconds: one long loading frame must not take the speck away before it was drawn.
static func _drop_after(n: Node, frames: int) -> void:
	var tree := n.get_tree()
	for i in frames:
		await tree.process_frame
	if is_instance_valid(n):
		n.queue_free()

## A speed streak along the hit's direction: a white slash that shoots through the target and thins out.
static func streak(parent: Node, pos: Vector2, dir: Vector2, color := Color(1, 1, 1, 0.95)) -> void:
	if parent == null or not parent.is_inside_tree() or dir == Vector2.ZERO:
		return
	var n := Line2D.new()
	n.points = PackedVector2Array([Vector2.ZERO, dir * 64.0])
	n.width = 6.0
	n.default_color = color
	n.begin_cap_mode = Line2D.LINE_CAP_ROUND
	n.end_cap_mode = Line2D.LINE_CAP_ROUND
	n.position = pos - dir * 40.0
	n.z_index = 21
	parent.add_child(n)
	var t := n.create_tween().set_parallel()
	t.tween_property(n, "position", n.position + dir * 36.0, 0.12).set_ease(Tween.EASE_OUT)
	t.tween_property(n, "width", 0.0, 0.12)
	t.chain().tween_callback(n.queue_free)

## An expanding ring on the ground (a launch, a heavy slam): flattened for the isometric floor.
static func ring(parent: Node, pos: Vector2, color: Color, radius := 70.0) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var n := Node2D.new()
	n.position = pos
	n.z_index = 5
	n.scale = Vector2(0.3, 0.3 * 0.55)
	n.draw.connect(func() -> void: n.draw_arc(Vector2.ZERO, radius, 0.0, TAU, 40, color, 10.0))
	parent.add_child(n)
	var t := n.create_tween().set_parallel()
	t.tween_property(n, "scale", Vector2(1.0, 0.55), 0.3).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	t.tween_property(n, "modulate:a", 0.0, 0.3).set_ease(Tween.EASE_IN)
	t.chain().tween_callback(n.queue_free)

## A crit / backstab: a sharp star flashes behind the body and snaps away. Reads as "that one hurt" without a word.
static func crit(target: Node2D, color: Color) -> void:
	if target == null or not target.is_inside_tree():
		return
	var n := Node2D.new()
	n.position = Vector2(0, -30)
	n.z_index = -1
	n.rotation = randf() * TAU
	n.draw.connect(func() -> void:
		var pts := PackedVector2Array()
		for i in 16:
			var a := i * TAU / 16.0
			pts.append(Vector2(cos(a), sin(a)) * (54.0 if i % 2 == 0 else 14.0))
		n.draw_colored_polygon(pts, color)
		n.draw_circle(Vector2.ZERO, 12.0, Color(1, 1, 1, 0.9)))
	n.scale = Vector2.ONE * 0.4
	target.add_child(n)
	var t := n.create_tween().set_parallel()
	t.tween_property(n, "scale", Vector2.ONE * 1.15, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(n, "modulate:a", 0.0, 0.22).set_delay(0.08)
	t.chain().tween_callback(n.queue_free)

## A soft-ended streak (8 x 24), white, tinted by the ramp.
static func _spark_texture() -> Texture2D:
	if _dot == null:
		var img := Image.create(8, 24, false, Image.FORMAT_RGBA8)
		for y in 24:
			for x in 8:
				var dx := absf(x - 3.5) / 4.0
				var dy := absf(y - 11.5) / 12.0
				img.set_pixel(x, y, Color(1, 1, 1, clampf(1.0 - maxf(dx * dx * 1.6, dy * dy), 0.0, 1.0)))
		_dot = ImageTexture.create_from_image(img)
	return _dot
