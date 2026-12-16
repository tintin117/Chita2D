@tool
class_name TerrainFeature extends Node2D
## One piece of fighting terrain (see Terrain for the rules). Put it under a level's Features node and move it: the
## editor shows its area; in a match it draws itself with the desert pack's art, and the level registers it.

const ART := "res://assets/desert/"
const COLORS := {"reeds": Color(0.35, 0.8, 0.35), "sand": Color(0.85, 0.55, 0.25), "spring": Color(0.3, 0.9, 0.85),
	"fire": Color(1.0, 0.45, 0.15), "geyser": Color(0.9, 0.85, 0.7), "sweeper": Color(0.95, 0.3, 0.2),
	"sinking": Color(0.3, 0.55, 1.0)}

@export_enum("reeds", "sand", "spring", "fire", "geyser", "sweeper", "sinking") var kind := "reeds":
	set(v):
		kind = v
		queue_redraw()
@export var radius := 80.0:   ## world px across the floor (the area is a 2:1 ellipse, like the tiles)
	set(v):
		radius = v
		queue_redraw()
@export var phase := 0.0      ## geyser, sweeper, sinking: seconds ahead in its cycle, so two of them do not move together

var _cover: Node2D             ## reeds: the clumps, see-through while the local hero hides in them
var _dust: CPUParticles2D      ## geyser: the rumble, sand puffing up thicker as it gets ready
var _burst := -1               ## geyser: eruptions shown so far
var _registered: Dictionary    ## this feature's entry in Terrain.features

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	z_index = -8   # floor marks over the sand and its overlays, under everyone
	y_sort_enabled = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	match kind:
		"reeds": _build_reeds()
		"spring": _build_spring()
		"fire": _build_fire()
		"geyser": _build_geyser()

func registered(entry: Dictionary) -> void:
	_registered = entry

## The point at angle `a` round the floor ellipse, `s` of the way out.
func _ellipse(a: float, s: float) -> Vector2:
	return Vector2(cos(a), sin(a) * 0.5) * radius * s

func _hash(i: int) -> int:
	return absi(int(position.x) * 73856093 ^ int(position.y) * 19349663 ^ i * 83492791)

func _sprite(art: String, at: Vector2, s: float, parent: Node = self) -> Sprite2D:
	var sp := Sprite2D.new()
	sp.texture = load(ART + "props/%s.png" % art)
	sp.offset = DesertSkin.PROP_FOOT
	sp.position = at
	sp.scale = Vector2.ONE * s
	sp.flip_h = _hash(int(at.x * 7.0 + at.y)) % 2 == 0
	sp.z_as_relative = false   # stand among the heroes, not on the floor
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	parent.add_child(sp)
	return sp

## `dir`: a frame folder under assets/desert ("anim/fire", "ripple1").
func _anim(dir: String, at: Vector2, s: float, foot: Vector2, fps := 12.0, loop := true) -> AnimatedSprite2D:
	var a := AnimatedSprite2D.new()
	a.sprite_frames = SheetFrames.seq(ART + dir + "/", fps, loop)
	a.offset = foot
	a.position = at
	a.scale = Vector2.ONE * s
	a.z_as_relative = false
	a.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(a)
	a.play("fx")
	return a

## Tall green grass and agaves packed into the area, thicker in the middle.
func _build_reeds() -> void:
	_cover = Node2D.new()
	_cover.y_sort_enabled = true
	add_child(_cover)
	var n := int(radius * radius / 450.0) + 6
	var arts := ["agave2", "fern", "agave2", "agave1", "sprouts", "agave3"]
	for i in n:
		var a := (_hash(i) % 628) / 100.0
		var s := sqrt((_hash(i + 999) % 1000) / 1000.0) * 0.92
		_sprite(arts[_hash(i + 7) % arts.size()], _ellipse(a, s), 0.5 + (_hash(i + 3) % 25) * 0.01, _cover)

func _build_spring() -> void:
	for i in 2:
		var r := _anim("ripple%d" % (1 + i), _ellipse(i * 2.5, 0.3), 0.45, DesertSkin.PROP_FOOT, 9.0)
		r.z_index = -7
		r.modulate = Color(1, 1, 1, 0.7)
	var motes := CPUParticles2D.new()   # rising green motes: you heal here
	motes.amount = 10
	motes.lifetime = 1.6
	motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE_SURFACE
	motes.emission_sphere_radius = radius * 0.5
	motes.direction = Vector2.UP
	motes.spread = 10.0
	motes.gravity = Vector2.ZERO
	motes.initial_velocity_min = 18.0
	motes.initial_velocity_max = 34.0
	motes.scale_amount_min = 2.5
	motes.scale_amount_max = 4.0
	motes.color = Color(0.55, 1.0, 0.6, 0.8)
	motes.z_index = 2
	motes.z_as_relative = false
	add_child(motes)
	_sprite("sprouts", _ellipse(0.6, 1.05), 0.4)
	_sprite("agave3", _ellipse(3.6, 1.05), 0.45)

func _build_fire() -> void:
	_sprite("firewood", Vector2.ZERO, 0.6)
	var f := _anim("anim/fire", Vector2(0, -6), 1.25, Vector2(0, -30))
	f.frame = _hash(1) % 8

func _build_geyser() -> void:
	var pit := _sprite("pit", Vector2.ZERO, 0.5)
	pit.z_as_relative = true   # it is part of the floor
	_dust = CPUParticles2D.new()
	_dust.amount = 24
	_dust.lifetime = 0.9
	_dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	_dust.emission_sphere_radius = radius * 0.4
	_dust.direction = Vector2.UP
	_dust.spread = 25.0
	_dust.gravity = Vector2(0, 40)
	_dust.initial_velocity_min = 40.0
	_dust.initial_velocity_max = 110.0
	_dust.scale_amount_min = 5.0
	_dust.scale_amount_max = 11.0
	var fade := Gradient.new()
	fade.set_color(0, Color(0.93, 0.82, 0.62, 0.8))
	fade.set_color(1, Color(0.85, 0.72, 0.5, 0.0))
	_dust.color_ramp = fade
	_dust.emitting = false
	_dust.z_as_relative = false
	_dust.z_index = 2
	add_child(_dust)

func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	queue_redraw()
	if _cover:   # the reeds thin out round the local hero hiding in them, as in every bush game
		var me := Player._local_viewer(get_tree())
		var hiding := me != null and not me.down and Terrain.inside(_entry(), me.global_position + Vector2(0, 14))
		_cover.modulate.a = move_toward(_cover.modulate.a, 0.45 if hiding else 1.0, 0.1)
	if kind == "geyser":
		var e := _entry()
		var warn := Terrain.warning(e)
		_dust.emitting = warn > 0.0
		_dust.speed_scale = 0.6 + 1.4 * warn   # it boils harder the closer it is
		var n := Terrain.eruptions(e)
		if _burst >= 0 and n != _burst:
			_erupt()
		_burst = n

func _entry() -> Dictionary:
	if _registered.is_empty():
		_registered = {"kind": kind, "pos": global_position, "r": radius, "phase": phase}
	return _registered

func _erupt() -> void:
	var b := AnimatedSprite2D.new()
	b.sprite_frames = SheetFrames.seq(ART + "anim/burst/", 30.0, false)
	b.offset = Vector2(0, -60)
	b.scale = Vector2.ONE * radius / 260.0
	b.z_as_relative = false
	b.z_index = 3
	b.modulate = Color(1.0, 0.95, 0.8)
	add_child(b)
	b.play("fx")
	b.animation_finished.connect(b.queue_free)
	ImpactFx.ring(get_parent(), global_position, Color(1.0, 0.92, 0.7), radius * 1.3)
	Sfx.play("explosion", global_position, -6.0, 1.3)
	var cam := get_tree().get_first_node_in_group("camera") as GameCamera
	if cam:
		cam.shake(0.3, global_position)

## The floor mark: what this patch is, readable at a glance, and the geyser's warning.
func _draw() -> void:
	var col: Color = COLORS.get(kind, Color.WHITE)
	var pts := PackedVector2Array()
	for i in 40:
		pts.append(_ellipse(i * TAU / 40.0, 1.0))
	if Engine.is_editor_hint():   # the designer's view: the exact area and its name
		draw_colored_polygon(pts, Color(col, 0.25))
		pts.append(pts[0])
		draw_polyline(pts, col, 2.0)
		draw_string(ThemeDB.fallback_font, Vector2(-40, 4), kind, HORIZONTAL_ALIGNMENT_CENTER, 80, 14, col)
		return
	var t := Time.get_ticks_msec() / 1000.0
	match kind:
		"reeds":
			draw_colored_polygon(pts, Color(0.28, 0.5, 0.22, 0.35))
		"sand":   # loose, darker sand turning slowly (on any floor, paving included)
			draw_colored_polygon(pts, Color(0.8, 0.62, 0.4, 0.9))
			var core := PackedVector2Array()
			for i in 40:
				core.append(_ellipse(i * TAU / 40.0, 0.7))
			draw_colored_polygon(core, Color(0.62, 0.44, 0.26, 0.55))
			for k in 3:
				var a0 := t * 0.6 + k * TAU / 3.0
				var arc := PackedVector2Array()
				for j in 14:
					var a := a0 + j * 0.16
					arc.append(_ellipse(a, 0.25 + j * 0.045))
				draw_polyline(arc, Color(0.35, 0.22, 0.12, 0.45), 3.0)
		"spring":   # green bank, clear water
			draw_colored_polygon(pts, Color(0.35, 0.6, 0.3, 0.55))
			var water := PackedVector2Array()
			for i in 40:
				water.append(_ellipse(i * TAU / 40.0, 0.72))
			draw_colored_polygon(water, Color(0.25, 0.7, 0.72, 0.9))
			water.append(water[0])
			draw_polyline(water, Color(0.85, 1.0, 0.95, 0.7), 2.0)
		"fire":   # scorched ground and a warm glow
			draw_colored_polygon(pts, Color(0.3, 0.12, 0.06, 0.45))
			var glow := 0.16 + 0.06 * sin(t * 9.0)
			draw_circle(Vector2(0, -14), radius * 0.9, Color(1.0, 0.55, 0.2, glow))
		"sweeper":   # a striped log on a post; the faint ring is how far it reaches
			pts.append(pts[0])
			draw_polyline(pts, Color(1.0, 0.4, 0.3, 0.3), 3.0)
			var tip := to_local(Terrain.sweep_tip(_entry()))
			draw_line(Vector2.ZERO, tip, Color(0, 0, 0, 0.3), 30.0)   # its shadow on the floor
			var lift := Vector2(0, -18)
			draw_line(lift, tip + lift, Color(0.35, 0.2, 0.1), 24.0)
			for k in 6:   # red and white danger bands
				var a := lift.lerp(tip + lift, (k + 0.15) / 6.0)
				var b := lift.lerp(tip + lift, (k + 0.85) / 6.0)
				draw_line(a, b, Color(0.9, 0.2, 0.15) if k % 2 == 0 else Color(0.95, 0.92, 0.85), 18.0)
			draw_circle(lift, 18.0, Color(0.25, 0.15, 0.08))
			draw_circle(lift, 9.0, Color(0.6, 0.45, 0.25))
		"sinking":   # cracked ground; it shakes and flashes red, then it is open water
			var lvl := Terrain.sink_level(_entry())
			if lvl >= 1.0:
				draw_colored_polygon(pts, Color(0.12, 0.3, 0.58, 0.97))
				for k in 2:
					var s := fposmod(t * 0.7 + k * 0.5, 1.0)
					var ring := PackedVector2Array()
					for i in 41:
						ring.append(_ellipse(i * TAU / 40.0, 0.3 + 0.6 * s))
					draw_polyline(ring, Color(0.7, 0.85, 1.0, 0.6 * (1.0 - s)), 3.0)
			else:
				var shake := Vector2(sin(t * 55.0), cos(t * 47.0)) * 4.0 * lvl
				draw_set_transform(shake)
				if lvl > 0.0:
					draw_colored_polygon(pts, Color(1.0, 0.2, 0.1, 0.18 + 0.3 * absf(sin(t * 14.0))))
				pts.append(pts[0])
				draw_polyline(pts, Color(0.3, 0.18, 0.08, 0.8), 4.0)
				for k in 7:   # the cracks
					var a := _hash(k) % 628 / 100.0
					draw_line(_ellipse(a, 0.15), _ellipse(a + 0.3, 0.95), Color(0.3, 0.18, 0.08, 0.7), 3.0)
				draw_set_transform(Vector2.ZERO)
		"geyser":
			var warn := Terrain.warning(_entry())
			if warn > 0.0:   # the ring closes in as it gets ready to blow
				pts.append(pts[0])
				draw_polyline(pts, Color(1.0, 0.9, 0.6, 0.35 + 0.5 * warn), 2.0 + 3.0 * warn)
				var inner := PackedVector2Array()
				for i in 41:
					inner.append(_ellipse(i * TAU / 40.0, 1.0 - warn))
				draw_polyline(inner, Color(1.0, 0.75, 0.4, 0.9), 3.0)
