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
const BURST_SLOW := [0.4, 1.4]   ## [speed multiplier, seconds] on everyone the eruption hits
const FirePx := preload("res://spells/fire_px.gd")

class Zone extends Node2D:
	var caster: Node2D
	var dmg := 16
	var _age := 0.0
	var _boomed := false
	var _tick := 0.0
	var _seed := 0
	var _drawn := -1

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
		if _age >= DELAY + LINGER:
			queue_free()
		var d := int(_age * FirePx.STEP)
		if d != _drawn:   # held pixel drawings: redraw on the step
			_drawn = d
			queue_redraw()

	func inside() -> Array[Node2D]:
		var out: Array[Node2D] = []
		if not is_instance_valid(caster):
			return out
		for e in Spell.foes(caster):
			if e.global_position.distance_to(global_position) <= RADIUS + 14.0:
				out.append(e)
		return out

	func _burst() -> void:
		Sfx.play("fire", global_position, 2.0, 0.75)
		var cam := get_tree().get_first_node_in_group("camera") as GameCamera
		if cam:
			cam.shake(0.25, global_position)
		for e in inside():
			if e.take_damage(dmg, global_position, false, caster, FirePx.ORB_IMPACT) and e.has_method("apply_slow"):
				e.apply_slow(BURST_SLOW[0], BURST_SLOW[1])   # every peer may call it; only the victim's own peer moves it

	## Looks (visual only; reference: Path of Exile 2's ignited ground): one pixelfx sheet for the whole field, in step
	## with the gameplay: embers rise and the ring of the hit circle draws itself in over the wind-up, the patch erupts
	## on the eruption tick (DELAY) in a white flash and a sheet of flame, fires burn all over it with embers rising,
	## and they die out one by one before it ends (DELAY + LINGER). Source: tools/art/mage/pixelfx/ember-field.js.
	func _draw() -> void:
		FirePx.frame(self, "ember-field", int(_age * FirePx.STEP), Vector2.ZERO)

func _init() -> void:
	display_name = "Ember Field"
	FirePx.warm()   # the kit's sheets, loaded before the first cast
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
