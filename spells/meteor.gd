class_name Meteor extends Spell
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

## Where it lands for a cast from `from` aimed at `aim_pos`.
static func spot(from: Vector2, aim_pos: Vector2) -> Vector2:
	return from + (aim_pos - from).limit_length(MAX_RANGE)

## Foes the impact at `at` catches.
static func caught(at: Vector2, foes: Array[Node2D]) -> Array[Node2D]:
	var out: Array[Node2D] = []
	for e in foes:
		if e.global_position.distance_to(at) <= RADIUS + 14.0:
			out.append(e)
	return out

## Launch for a foe `off` away from the centre: strongest dead centre, LAUNCH_EDGE of that at the rim, always outward.
static func launch(off: Vector2) -> Vector2:
	var k := clampf(off.length() / RADIUS, 0.0, 1.0)
	var dir := off.normalized() if off.length() > 1.0 else Vector2.RIGHT
	return dir * SHOVE * lerpf(1.0, LAUNCH_EDGE, k)

class Strike extends Node2D:
	## Looks (visual only; reference: Path of Exile 2's meteors): embers mark the hit circle and the rock's shadow
	## grows, the burning rock streaks in from the upper left and lands on the damage tick: a white flash, a fireball,
	## flame thrown across the circle and a ring racing round it, rocks, sparks and brands, a crater that cools.
	## One pixelfx sheet (tools/art/mage/pixelfx/meteor.js), drawn above the actors.
	var caster: Node2D
	var dmg := 40
	var _age := 0.0
	var _hit := false
	var _hit_at := 0.0
	var _drawn := -1

	func _ready() -> void:
		add_to_group("zones")   # bots keep out of it like an Ember Field
		Sfx.play("ult", global_position, -4.0, 1.2)   # a low toll: something is coming

	func _physics_process(delta: float) -> void:
		_age += delta
		if not _hit and _age >= DELAY:
			_hit = true
			_hit_at = _age
			_impact()
		if _hit and _age >= DELAY + 0.5 and is_in_group("zones"):
			remove_from_group("zones")   # bots: as before, the danger ends half a second after the hit
		if _age >= DELAY + TAIL:
			queue_free()
			return
		var d := _drawing()
		if d != _drawn:
			_drawn = d
			queue_redraw()

	## Held drawings: before the hit counted from the cast, after it re-phased so drawing 100 is the impact tick.
	func _drawing() -> int:
		if not _hit:
			return int(_age * FirePx.STEP)
		return 100 + int((_age - _hit_at) * FirePx.STEP)

	func _impact() -> void:
		Sfx.play("bomb_boom", global_position, 0.0, 0.8)
		var cam := get_tree().get_first_node_in_group("camera") as GameCamera
		if cam:
			cam.shake(0.45, global_position)
		if not is_instance_valid(caster):
			return
		for e in Meteor.caught(global_position, Spell.foes(caster)):
			if e.take_damage(dmg, global_position, false, caster, FirePx.METEOR_IMPACT):
				Spell.shove(e, Meteor.launch(e.global_position - global_position))

	## One pixelfx sheet for the whole ult (derived from its fire/meteor), landing on the damage tick at DELAY.
	func _draw() -> void:
		FirePx.frame(self, "meteor", int(_age * FirePx.STEP), Vector2.ZERO)

func _init() -> void:
	display_name = "Meteor"
	FirePx.warm()   # the kit's sheets, loaded before the first cast
	cooldown = 0.6     # the charge is the real gate; this only covers the cast lock
	damage = 40
	sfx = "fire"
	cast_pitch = 0.7

func ult_lock() -> float:
	return DELAY + 0.5

## Bots only: is anyone there to make it worth spending the charge? (Players can always cast it.)
func worth_casting(caster: Node2D, aim_pos: Vector2) -> bool:
	return not caught(spot(caster.global_position, aim_pos), Spell.foes(caster)).is_empty()

func cast(caster: Node2D, _aim_dir: Vector2, aim_pos: Vector2) -> float:
	var s := Strike.new()
	s.caster = caster
	s.dmg = damage
	s.position = spot(caster.global_position, aim_pos)
	s.z_index = 4
	caster.get_parent().add_child(s)
	return cooldown
