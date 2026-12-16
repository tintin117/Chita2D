class_name GameCamera extends Camera2D
## Follows the midpoint of living players, zooms out to keep all in frame. shake() for impacts.

const MARGIN := Vector2(360, 260)
const MIN_ZOOM := 0.6
const MAX_ZOOM := 1.0
const SHAKE_PX := 36.0    ## offset at full trauma; it scales with trauma squared, so shake(0.3) is ~3 px and shake(0.6) ~13 px
const FELT := 3000.0      ## a blast further off than this (another creep yard) does not shake the screen

var target: Node2D        ## online: follow just this player at a fixed zoom instead of fitting everyone
var _trauma := 0.0
var _kick := Vector2.ZERO   ## directional jolt (see kick); springs back to zero
var _hurt: ColorRect        ## red screen edges when the local hero is hit (see hurt_flash)

func _init() -> void:
	process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS   # physics interpolation needs it; set before the tree warns about it

func _ready() -> void:
	add_to_group("camera")
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_hurt = ColorRect.new()
	_hurt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hurt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hurt.material = ShaderMaterial.new()
	_hurt.material.shader = HURT_SHADER
	_hurt.modulate.a = 0.0
	layer.add_child(_hurt)
	# compile the combat shaders now, not on the first hit (that froze the game for a moment on a cold shader cache)
	ImpactFx.warm(self, [ImpactFx.FLASH_SHADER])
	ImpactFx.warm(layer, [HURT_SHADER], Vector2(4, 4))
	ImpactFx.warm_3d(self)

## Follows in physics ticks, like the players it follows: with physics interpolation on, the camera and the players are
## then interpolated together, so a running hero stays still on screen instead of stepping at the 60 Hz tick rate.
func _physics_process(delta: float) -> void:
	if target != null:
		if is_instance_valid(target):
			global_position = global_position.lerp(target.global_position, 1.0 - exp(-10.0 * delta))
		return
	var alive := get_tree().get_nodes_in_group("players").filter(func(p: Player) -> bool: return not p.down)
	if not alive.is_empty():
		var bounds := Rect2(alive[0].global_position, Vector2.ZERO)
		for p: Player in alive:
			bounds = bounds.expand(p.global_position)
		for b: Node2D in get_tree().get_nodes_in_group("boss"):
			bounds = bounds.expand(b.global_position)
		var view := get_viewport_rect().size
		var fit := minf(view.x / (bounds.size.x + MARGIN.x), view.y / (bounds.size.y + MARGIN.y))
		var z := clampf(fit, MIN_ZOOM, MAX_ZOOM)
		var k := 1.0 - exp(-6.0 * delta)
		zoom = zoom.lerp(Vector2(z, z), k)
		global_position = global_position.lerp(bounds.get_center(), k)

func _process(delta: float) -> void:
	_trauma = maxf(_trauma - delta * 2.5, 0.0)
	_kick = _kick.lerp(Vector2.ZERO, 1.0 - exp(-14.0 * delta))
	offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * SHAKE_PX * _trauma * _trauma + _kick
	if _hurt and _hurt.modulate.a > 0.0:
		_hurt.modulate.a = maxf(_hurt.modulate.a - delta * 2.2, 0.0)

## `at`: where it happened, for effects that shake every screen near them.
func shake(amount := 0.4, at := Vector2.INF) -> void:
	if at.is_finite() and at.distance_to(global_position) > FELT:
		return
	_trauma = minf(_trauma + amount, 1.0)

## A jolt of `px` along `dir` (the way the hit travelled), springing back: hits read as coming from somewhere.
func kick(dir: Vector2, px := 6.0) -> void:
	_kick += dir.normalized() * px

## Red screen edges, `strength` 0..1: you got hurt.
func hurt_flash(strength := 0.5) -> void:
	if _hurt:
		_hurt.modulate.a = maxf(_hurt.modulate.a, clampf(strength, 0.0, 1.0))

const HURT_SHADER := preload("res://scenes/camera/hurt_vignette.gdshader")

## Brief freeze on impact. Lives here (not on the enemy) so freeing the caller can't leave time_scale stuck.
func hit_stop(duration := 0.05) -> void:
	if Engine.time_scale < 1.0:
		return
	Engine.time_scale = 0.1
	await get_tree().create_timer(duration, true, false, true).timeout
	Engine.time_scale = 1.0
