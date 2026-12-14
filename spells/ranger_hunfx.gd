extends RefCounted
## Author: Trieu Lai
## The Ranger's effects, drawn with the hun0fx pack (stylized, smooth) in place of the painted arrow streak and the pixel burst:
##  - arrow: a glowing arrow riding on the projectile (Pierce_Holy; Power Arrow is the same, bigger)
##  - hit: the flash where an arrow stops (Hit_01_Light, bigger for a Power Arrow)
##  - aura: the full-draw glow around the Ranger while a Power Arrow is held (Buff_01_light, a loop)
##  - mark: Focus Volley's ring on the focused foe (AOE_01_Light_loop, laid on the 2:1 ground)
## Same rules as the other heroes: the class colour (cream-gold, Hero basic_color), low bloom, dimmed layers, floor pieces under
## everything standing on them and only the hit flash above.

const MageFx := preload("res://spells/mage_fx.gd")
const KnightFx := preload("res://spells/knight_fx.gd")
const IDS := ["Pierce_Holy", "Hit_01_Light", "Buff_01_light", "AOE_01_Light_loop"]

const GLOW := 0.15
const INTENSITY := 0.6
const SAT := 0.5
const HUE := -12.0          ## the pack's holy yellow-green (~58 deg) -> cream-gold (~45)

const PPM_ARROW := 12.0
const ARROW_TEMPO := 0.3    ## the effect plays through a thrust and a burst: slowed, a whole flight stays in the "arrow" part
const PPM_HIT := 12.0
const PPM_AURA := 10.0
const PPM_MARK := 13.0

static func _tint(fx: HunFX2D, sat := SAT) -> HunFX2D:
	fx.hue_shift = HUE
	fx.saturation = sat
	fx.intensity = INTENSITY
	if fx._env:
		fx._env.glow_intensity *= GLOW
	return fx

static func warm() -> void:
	HunFXEffect.preload_effects(IDS)

## A soft drop shadow under the arrow, laid on the 2:1 ground: a thin dark ellipse along the flight, a little below the shaft.
class Shadow extends Node2D:
	var length := 70.0
	var width := 4.0
	func _ready() -> void:
		z_as_relative = false
		z_index = -1   # on the floor layer: under everything standing on it
	func _process(_d: float) -> void:
		queue_redraw()
	func _draw() -> void:
		var proj := get_parent()
		var a: float = proj.velocity.angle() if "velocity" in proj else 0.0
		var pts := PackedVector2Array()
		for i in 20:
			var t := TAU * i / 20.0
			var q := Vector2(cos(t) * length * 0.5, sin(t) * width).rotated(a)
			pts.append(Vector2(q.x, q.y * 0.5) + Vector2(-length * 0.3, 0).rotated(a) * Vector2(1.0, 0.5) + Vector2(0, SHADOW_DROP))
		draw_colored_polygon(pts, Color(0.0, 0.0, 0.0, SHADOW_ALPHA))

const SHADOW_DROP := 16.0   ## px the shadow sits below the shaft
const SHADOW_ALPHA := 0.2

## The arrow, a child of the projectile; `power` 0..1 grows it. The caller turns it (rotation) to the flight.
static func arrow(proj: Node2D, power := 0.0) -> HunFX2D:
	var sh := Shadow.new()
	sh.length = 70.0 * lerpf(1.0, 1.6, power)
	sh.width = 4.0 * lerpf(1.0, 1.4, power)
	proj.add_child(sh)
	var fx := _tint(MageFx.play("Pierce_Holy", proj, Vector2.ZERO, PPM_ARROW * lerpf(1.0, 1.6, power), HunFX2D.View.TOP_DOWN, 512, ARROW_TEMPO))
	fx.auto_free = false
	fx.z_index = 4
	return fx

## The flash where an arrow stops; `power` > 0 for a Power Arrow.
static func hit(parent: Node, at: Vector2, power := 0.0) -> void:
	_tint(MageFx.play("Hit_01_Light", parent, at, PPM_HIT * lerpf(1.0, 2.0, power), HunFX2D.View.THREE_QUARTER, 512)).z_index = 18

## Focus Volley's ring under the focused foe, until `secs` run out.
static func mark(target: Node2D, secs: float) -> void:
	var fx := _tint(MageFx.play("AOE_01_Light_loop", target, Vector2(0, 14), PPM_MARK, HunFX2D.View.TOP_DOWN, 512))
	fx.auto_free = false
	fx.scale.y *= KnightFx.GROUND_SCALE.y
	fx.z_as_relative = false
	fx.z_index = -1
	var t := target.get_tree().create_timer(maxf(secs - 0.4, 0.1))
	t.timeout.connect(func() -> void:
		if is_instance_valid(fx):
			fx.stop())
	var t2 := target.get_tree().create_timer(secs + 0.8)
	t2.timeout.connect(func() -> void:
		if is_instance_valid(fx):
			fx.queue_free())

## The full-draw glow. Power Shot's draw_charge calls this every frame while held; the aura frees itself when the calls stop.
class Aura extends Node2D:
	var fx: HunFX2D
	var seen := 0
	func _process(_d: float) -> void:
		if Time.get_ticks_msec() - seen > 150:
			if is_instance_valid(fx):
				fx.stop()
			set_process(false)
			get_tree().create_timer(0.8).timeout.connect(queue_free)

static func aura(canvas: Node2D) -> void:
	# untyped on purpose: the last charge's aura frees itself, and a freed object can't go in a typed variable
	var old: Variant = canvas.get_meta("pw_aura") if canvas.has_meta("pw_aura") else null
	if is_instance_valid(old) and old.is_processing():
		old.seen = Time.get_ticks_msec()
		return
	var a := Aura.new()
	a.seen = Time.get_ticks_msec()
	canvas.set_meta("pw_aura", a)
	canvas.add_child.call_deferred(a)
	a.set_deferred("z_index", 3)
	(func() -> void:
		if is_instance_valid(a) and a.is_inside_tree():
			a.fx = _tint(MageFx.play("Buff_01_light", a, Vector2(0, -10), PPM_AURA, HunFX2D.View.THREE_QUARTER, 512))
			a.fx.auto_free = false).call_deferred()
