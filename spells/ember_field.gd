class_name EmberField extends Spell
## Author: Trieu Lai
## Mage right click: marks a patch of ground at the cursor. After a short telegraph it erupts (damage + a heavy slow that
## outlasts the field, so a foe cannot just walk off your bolts), then smoulders for a few seconds, slowing and burning
## anyone inside. No stun (the stun diet: see docs/design_pillars_and_crown_mode.md). Every tick is a hit, so with
## Kindling (Mage passive) a foe that stays in the fire stacks Burn fast. Standing it on a pickup denies it. Never hurts its caster.

const MAX_RANGE := 460.0
const RADIUS := 125.0
const DELAY := 0.6
const LINGER := 3.5
const SLOW := 0.55          ## move speed multiplier inside the field
const TICK := 0.5
const TICK_DAMAGE := 4
const FIRE_FADE := 0.8       ## seconds before the end that the flames stop feeding
const BURST_SLOW := [0.4, 1.4]   ## [speed multiplier, seconds] on everyone the eruption hits
const FirePx := preload("res://spells/fire_px.gd")
const MageFx := preload("res://spells/mage_fx.gd")

class Zone extends Node2D:
	var caster: Node2D
	var dmg := 16
	var _age := 0.0
	var _boomed := false
	var _tick := 0.0
	var _seed := 0
	var _drawn := -1
	var _fire: Node2D
	var _dying := false

	func _ready() -> void:
		add_to_group("zones")   # bots keep out of enemy fields
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_seed = randi()

	func _physics_process(delta: float) -> void:
		_age += delta
		if not _boomed and _age >= DELAY:
			_boomed = true
			_burst()
		elif _boomed:
			_tick -= delta
			var tick := _tick <= 0.0
			if tick:
				_tick = TICK
			for e in inside():
				if e.has_method("apply_slow") and (e.owns() if e.has_method("owns") else false):
					e.apply_slow(SLOW, 0.25)
				if tick:
					e.take_damage(TICK_DAMAGE, global_position, true, caster, FirePx.FIELD_IMPACT)
		if _boomed and not _dying and _age >= DELAY + LINGER - FIRE_FADE and is_instance_valid(_fire):
			_dying = true
			_fire.call("stop")   # the loop dies down over the last stretch
		if _age >= DELAY + LINGER:
			queue_free()
		queue_redraw()   # the telegraph grows smoothly

	func inside() -> Array[Node2D]:
		var out: Array[Node2D] = []
		if not is_instance_valid(caster):
			return out
		for e in Spell.foes(caster):
			if ((e.global_position - global_position) / KnightFx.GROUND_SCALE).length() <= RADIUS + 14.0:   # the ground is 2:1
				out.append(e)
		return out

	func _burst() -> void:
		_fire = MageFx.field(self)   # the hun0fx lava fire: a child, gone with the field
		Sfx.play("fire", global_position, 2.0, 0.75)
		var cam := get_tree().get_first_node_in_group("camera") as GameCamera
		if cam:
			cam.shake(0.25, global_position)
		for e in inside():
			if e.take_damage(dmg, global_position, false, caster, FirePx.ORB_IMPACT) and e.has_method("apply_slow"):
				e.apply_slow(BURST_SLOW[0], BURST_SLOW[1])   # every peer may call it; only the victim's own peer moves it

	## Looks (visual only): the hit circle draws itself in over the wind-up (the telegraph, so the danger reads before
	## it lands), then the hun0fx flames (MageFx.field, spawned on the eruption tick) cover it; a thin ring keeps the
	## edge readable while it burns.
	func _draw() -> void:
		draw_set_transform(Vector2.ZERO, 0.0, KnightFx.GROUND_SCALE)   # the circle lies on the 2:1 ground
		if _boomed:
			draw_arc(Vector2.ZERO, RADIUS, 0.0, TAU, 64, Color(1.0, 0.5, 0.15, 0.3), 2.0)
			return
		var grow := clampf(_age / DELAY, 0.0, 1.0)
		draw_circle(Vector2.ZERO, RADIUS, Color(1.0, 0.4, 0.1, 0.05 + 0.1 * grow))
		draw_arc(Vector2.ZERO, RADIUS, 0.0, TAU, 64, Color(1.0, 0.6, 0.2, 0.85), 3.0)
		draw_arc(Vector2.ZERO, RADIUS * grow, 0.0, TAU, 64, Color(1.0, 0.85, 0.4, 0.8), 2.0)

func _init() -> void:
	display_name = "Ember Field"
	FirePx.warm()   # the kit's sheets, loaded before the first cast
	MageFx.warm()
	cooldown = 7.0
	damage = 16
	sfx = "fire"

func cast(caster: Node2D, _aim_dir: Vector2, aim_pos: Vector2) -> float:
	var z := Zone.new()
	z.caster = caster
	z.dmg = damage
	z.position = caster.global_position + (aim_pos - caster.global_position).limit_length(MAX_RANGE)
	z.z_index = -1
	caster.get_tree().current_scene.add_child(z)
	return cooldown
