## Plays a hun0fx effect in a 2D game. The 3D effect renders into its own transparent SubViewport,
## seen from the side (platformer / fighting game), from above at an angle, or straight down, and the
## result is drawn as a sprite at this node. Live: tempo, intensity, hue and replay work as in 3D.
##
##     HunFX2D.spawn("Hit_01_Fire", self, enemy.global_position)
##     HunFX2D.spawn("Slash_fire", self, hero.global_position, hero.facing_left)
##
## Cost: one small 3D render per live effect. Keep `canvas_size` as small as the effect allows.
@tool
class_name HunFX2D
extends Node2D

enum View { SIDE, THREE_QUARTER, TOP_DOWN }

## Catalog id, e.g. "Hit_01_Fire".
@export var effect_id := "":
	set(v):
		effect_id = v
		if is_inside_tree() and Engine.is_editor_hint(): _rebuild()
## SIDE: camera level with the character, the effect's front points right.
## THREE_QUARTER: camera 35° above. TOP_DOWN: straight down, the effect's front points up (rotate this node to aim).
@export var view := View.SIDE:
	set(v):
		view = v
		if is_inside_tree(): _place_camera()
## Screen pixels per metre. hun0fx effects are authored around a ~1.8 m character: 100 → a 180 px tall hero.
@export var pixels_per_meter := 100.0:
	set(v):
		pixels_per_meter = max(1.0, v)
		if is_inside_tree(): _place_camera()
## Size of the render (pixels). Effects bigger than this are cut at the edges.
@export var canvas_size := Vector2i(512, 512):
	set(v):
		canvas_size = v
		if is_inside_tree(): _place_camera()
## Where the effect's origin sits inside the render (0..1). Ground effects want their origin near the bottom.
@export var origin := Vector2(0.5, 0.7):
	set(v):
		origin = v
		if is_inside_tree(): _place_camera()
## SIDE / THREE_QUARTER: mirror so the effect's front points left.
@export var facing_left := false:
	set(v):
		facing_left = v
		if is_inside_tree(): _place_effect()
## Glow inside the effect's render (threshold 1, as authored). Turn off on very low-end targets.
@export var glow := true:
	set(v):
		glow = v
		if _env: _env.glow_enabled = v
@export var autoplay := true
## Free this node when a one-shot effect has finished.
@export var auto_free := true
@export_range(0.25, 3.0) var tempo := 1.0:
	set(v): tempo = v; if is_instance_valid(effect): effect.tempo = v
@export_range(0.0, 3.0) var intensity := 1.0:
	set(v): intensity = v; if is_instance_valid(effect): effect.intensity = v
@export_range(-180.0, 180.0) var hue_shift := 0.0:
	set(v): hue_shift = v; if is_instance_valid(effect): effect.hue_shift = v
@export_range(0.0, 2.0) var saturation := 1.0:
	set(v): saturation = v; if is_instance_valid(effect): effect.saturation = v

signal finished

## The 3D effect inside the viewport (HunFXEffect).
var effect: HunFXEffect
var viewport: SubViewport
var sprite: Sprite2D
var _cam: Camera3D
var _env: Environment

## Create, place (global position) and play. `facing_left` mirrors side / three-quarter views.
static func spawn(id: String, parent: Node, at: Vector2, left := false, view_ := View.SIDE) -> HunFX2D:
	var n := HunFX2D.new()
	n.effect_id = id
	n.view = view_
	n.facing_left = left
	parent.add_child(n)
	n.global_position = at
	return n

func _ready() -> void:
	_build()

## Chita: one material for every effect's sprite, kept for the whole run. Godot builds a shader behind a CanvasItemMaterial
## and frees it with the last material of that kind; one material per effect meant it was compiled again (~40 ms on a cold
## shader cache) whenever an effect appeared after a moment with none on screen: the first hit, the first skill, the ult.
static var _premult_mat: CanvasItemMaterial
static func _premult() -> CanvasItemMaterial:
	if _premult_mat == null:
		_premult_mat = CanvasItemMaterial.new()
		_premult_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA   # the render is premultiplied: additive layers have alpha 0
	return _premult_mat

func _build() -> void:
	viewport = SubViewport.new()
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport, false, Node.INTERNAL_MODE_FRONT)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.near = 0.05
	_cam.far = 200.0
	viewport.add_child(_cam)
	_env = load("res://addons/hun0fx/hunfx_environment.tres").duplicate() if ResourceLoader.exists("res://addons/hun0fx/hunfx_environment.tres") else Environment.new()
	_env.background_mode = Environment.BG_CLEAR_COLOR
	_env.glow_enabled = glow
	var we := WorldEnvironment.new()
	we.environment = _env
	viewport.add_child(we)
	sprite = Sprite2D.new()
	sprite.texture = viewport.get_texture()
	sprite.material = _premult()
	add_child(sprite, false, Node.INTERNAL_MODE_FRONT)
	_place_camera()
	_rebuild()

func _rebuild() -> void:
	if not viewport: return
	if is_instance_valid(effect):
		effect.queue_free()
		effect = null
	if effect_id == "": return
	var sc := HunFXEffect.get_scene(effect_id)
	if sc == null: return
	effect = sc.instantiate() as HunFXEffect
	effect.auto_free = false
	effect.autoplay = autoplay and not Engine.is_editor_hint()
	if Engine.is_editor_hint(): effect.preview = true
	viewport.add_child(effect)
	effect.tempo = tempo; effect.intensity = intensity; effect.hue_shift = hue_shift; effect.saturation = saturation
	effect.finished.connect(_on_finished)
	_place_effect()

func _place_camera() -> void:
	if not viewport: return
	viewport.size = canvas_size
	var h := canvas_size.y / pixels_per_meter       # orthographic size = visible height in metres
	_cam.size = h
	_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	var w := canvas_size.x / pixels_per_meter
	var pitch := 0.0
	match view:
		View.SIDE: pitch = 0.0
		View.THREE_QUARTER: pitch = deg_to_rad(-35.0)
		View.TOP_DOWN: pitch = deg_to_rad(-90.0)
	var b := Basis(Vector3.RIGHT, pitch)
	# the effect origin lands at `origin` in the render: shift the camera along its own right / up axes
	var shift := b.x * ((0.5 - origin.x) * w) + b.y * ((origin.y - 0.5) * h)
	_cam.transform = Transform3D(b, b.z * 50.0 + shift)
	sprite.offset = Vector2.ZERO
	sprite.centered = true
	sprite.position = (Vector2(0.5, 0.5) - origin) * Vector2(canvas_size)

func _place_effect() -> void:
	if not is_instance_valid(effect): return
	var yaw := 0.0
	if view != View.TOP_DOWN:
		yaw = PI / 2.0 if facing_left else -PI / 2.0   # the effect's front (-Z) → screen right (or left)
	effect.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO)

## Restart from the beginning.
func play() -> void:
	if is_instance_valid(effect): effect.play()

## Stop emitting; live particles finish, then `finished` fires.
func stop(clear := false) -> void:
	if is_instance_valid(effect): effect.stop(clear)

func set_layer_visible(layer: String, visible_: bool) -> void:
	if is_instance_valid(effect): effect.set_layer_visible(layer, visible_)

func _on_finished() -> void:
	finished.emit()
	if Engine.is_editor_hint(): return
	if auto_free: queue_free()
