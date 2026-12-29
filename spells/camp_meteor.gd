class_name CampMeteor extends Spell
## Author: Trieu Lai
## Mage ult: calls a meteor down on the cursor. A big circle and a falling shadow show where for DELAY seconds, then the
## impact hits everyone inside hard and LAUNCHES them outward: the Mage's ring-out tool (knockback already grows as HP
## drops, so a hurt foe near the shore goes for a swim). No stun: the 1 s telegraph is the counterplay, get out.
## Always casts (at full range toward a far cursor); bots only drop it on somebody (worth_casting).

const MAX_RANGE := 620.0
const RADIUS := 170.0
const DELAY := 1.0
const SHOVE := 950.0       ## at the centre; LAUNCH_EDGE of it at the rim
const LAUNCH_EDGE := 0.55
const FIRE := Color(1.0, 0.45, 0.15)
const FirePx := preload("res://spells/fire_px.gd")
const TAIL := 2.5          ## seconds of crater and smoke after the impact (visual only): the sheet runs 3.5 s
const STORM_CHARGE := 135.0
const STORM_STEP := 0.32
const STORM_SPREAD := 108.0
const REPEAT_STEP := 0.85

var hit_radius := RADIUS
var drops := 1
var repeat_chance_pct := 0
var _last_repeat_drops := 0

## Where it lands for a cast from `from` aimed at `aim_pos`.
static func spot(from: Vector2, aim_pos: Vector2) -> Vector2:
	return from + (aim_pos - from).limit_length(MAX_RANGE)

## Foes the impact at `at` catches.
static func caught(at: Vector2, foes: Array[Node2D], radius := RADIUS) -> Array[Node2D]:
	var out: Array[Node2D] = []
	for e in foes:
		if e.global_position.distance_to(at) <= radius + 14.0:
			out.append(e)
	return out

## Launch for a foe `off` away from the centre: strongest dead centre, LAUNCH_EDGE of that at the rim, always outward.
static func launch(off: Vector2, radius := RADIUS) -> Vector2:
	var k := clampf(off.length() / radius, 0.0, 1.0)
	var dir := off.normalized() if off.length() > 1.0 else Vector2.RIGHT
	return dir * SHOVE * lerpf(1.0, LAUNCH_EDGE, k)

class Strike extends Node2D:
	## Looks (visual only; reference: Path of Exile 2's meteors): embers mark the hit circle and the rock's shadow
	## grows, the burning rock streaks in from the upper left and lands on the damage tick: a white flash, a fireball,
	## flame thrown across the circle and a ring racing round it, rocks, sparks and brands, a crater that cools.
	## One pixelfx sheet (tools/art/mage/pixelfx/meteor.js), drawn above the actors.
	var caster: Node2D
	var dmg := 40
	var radius := CampMeteor.RADIUS
	var delay := CampMeteor.DELAY
	var launches := true
	var repeat := false
	var _age := 0.0
	var _hit := false
	var _drawn := -1

	func _ready() -> void:
		add_to_group("zones")   # bots keep out of it like an Ember Field
		if delay == CampMeteor.DELAY:
			Sfx.play("ult", global_position, -4.0, 1.2)

	func _physics_process(delta: float) -> void:
		_age += delta
		if not _hit and _age >= delay:
			_hit = true
			_impact()
		if _hit and _age >= delay + 0.5 and is_in_group("zones"):
			remove_from_group("zones")   # bots: as before, the danger ends half a second after the hit
		if _age >= delay + TAIL:
			queue_free()
			return
		var d := int(maxf(_age - (delay - CampMeteor.DELAY), 0.0) * FirePx.STEP)
		if d != _drawn:
			_drawn = d
			queue_redraw()

	func _impact() -> void:
		Sfx.play("bomb_boom", global_position, 0.0 if launches else -6.0, 0.8 if launches else 1.05)
		var cam := get_tree().get_first_node_in_group("camera") as GameCamera
		if cam:
			cam.shake(0.45 if launches else 0.2, global_position)
		if not is_instance_valid(caster) or (not launches and caster is Player and (caster.down or caster.peaceful)):
			return
		for e in CampMeteor.caught(global_position, Spell.foes(caster), radius):
			if e.take_damage(dmg, global_position, false, caster, FirePx.METEOR_IMPACT) and launches:
				Spell.shove(e, CampMeteor.launch(e.global_position - global_position, radius))

	## One pixelfx sheet for the whole ult (derived from its fire/meteor), landing on the damage tick at DELAY.
	func _draw() -> void:
		if not _hit and (not launches or radius != CampMeteor.RADIUS or repeat):
			if not repeat or _age >= delay - CampMeteor.DELAY:
				var tint := Color("#ffc377") if repeat else FIRE
				draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(tint, 0.7), 2.0, true)
		if _age < delay - CampMeteor.DELAY:
			return
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * (radius / CampMeteor.RADIUS))
		FirePx.frame(self, "meteor", maxi(_drawn, 0), Vector2.ZERO)

func _init(storm := false) -> void:
	display_name = "Meteor Storm" if storm else "Meteor"
	FirePx.warm()   # the kit's sheets, loaded before the first cast
	cooldown = 6.0 if storm else 0.6
	damage = 16 if storm else 40
	if storm:
		hit_radius = 78.0
		drops = 2
	sfx = "fire"
	cast_pitch = 0.7

func ult_lock() -> float:
	return DELAY + STORM_STEP * (drops - 1) + REPEAT_STEP * _last_repeat_drops + 0.5

func bonus_drops(roll: float) -> int:
	@warning_ignore("integer_division")
	return repeat_chance_pct / 100 + int(roll * 100.0 < repeat_chance_pct % 100)

## Centre first, then fan around it. The full pattern stays in reach even at the arena edge.
func impact_points(origin: Vector2, aim_pos: Vector2) -> PackedVector2Array:
	var center := spot(origin, aim_pos)
	if drops == 1:
		return PackedVector2Array([center])
	# Keep the storm's centre inside cast range so the outer strikes don't collapse together on a distant aim.
	center = origin + (aim_pos - origin).limit_length(MAX_RANGE - STORM_SPREAD)
	var points := PackedVector2Array([center])
	var heading := (center - origin).angle()
	for i in drops - 1:
		points.append(center + Vector2.from_angle(heading + PI / 3.0 + i * TAU / (drops - 1)) * STORM_SPREAD)
	return points

## Bots only: is anyone there to make it worth spending the charge? (Players can always cast it.)
func worth_casting(caster: Node2D, aim_pos: Vector2) -> bool:
	var foes := Spell.foes(caster)
	for at in impact_points(caster.global_position, aim_pos):
		if not caught(at, foes, hit_radius).is_empty():
			return true
	return false

func cast(caster: Node2D, _aim_dir: Vector2, aim_pos: Vector2) -> float:
	var points := impact_points(caster.global_position, aim_pos)
	if drops == 2 and caster is Player and caster.evolved("ult_meteor_storm"):
		points.append(points[0] + (points[1] - points[0]).rotated(-2.0 * PI / 3.0))
	# Player seeds this RNG from the shared cast before every peer reaches here.
	_last_repeat_drops = bonus_drops(caster.rng.randf()) if caster is Player and repeat_chance_pct > 0 else 0
	for i in _last_repeat_drops:
		points.append(points[0])
	var parent := caster.get_parent()
	var space := parent as Node2D
	for i in points.size():
		var strike := Strike.new()
		strike.caster = caster
		strike.dmg = damage
		strike.radius = hit_radius
		strike.delay = DELAY + (REPEAT_STEP if drops == 1 else STORM_STEP) * i
		strike.launches = drops == 1
		strike.repeat = i >= drops
		strike.position = space.to_local(points[i]) if space else points[i]
		strike.z_index = 4
		parent.add_child(strike)
	return cooldown
