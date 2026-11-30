## Author: Trieu Lai
## FireFx (load with preload: `const FireFx := preload("res://spells/fire_fx.gd")`).
## The Mage kit's one-shot effect nodes, playing FirePx's baked sheets: the lick of flame on a burnt foe and the Fire
## Orb burst.

const FirePx := preload("res://spells/fire_px.gd")

## Confirmed-hit art on a burnt foe (replaces the shared hit flash): a flame up the body that flares and dies.
static func victim_impact(victim: Node2D, kind: String) -> void:
	var lick := Sheet.new()
	lick.sheet = "burn-hit"
	lick.victim = victim
	lick.start = 3 if kind == FirePx.FIELD_IMPACT else 0   # a field tick: just the tail of it
	lick.z_index = 7
	lick.global_position = victim.global_position
	victim.get_parent().add_child(lick)   # a sibling: the victim's hit flash would tint a child

## Fire Orb burst: a turbulent fireball, a spray of spark streaks (the firebolt nova), embers.
static func orb_burst(parent: Node, at: Vector2) -> void:
	var fx := Sheet.new()
	fx.sheet = "fire-orb-burst"
	fx.z_index = 6
	fx.position = at
	parent.add_child(fx)

## Plays one sheet once at FirePx.STEP, redrawing only when the frame changes; follows `victim` if set.
class Sheet extends Node2D:
	var sheet := ""
	var start := 0
	var victim: Node2D
	var _age := 0.0
	var _drawn := -1

	func _process(delta: float) -> void:
		_age += delta
		var f := start + int(_age * FirePx.STEP)
		if f >= FirePx.frames(sheet) or (victim != null and not is_instance_valid(victim)):
			queue_free()
			return
		if victim != null:
			global_position = victim.global_position
		if f != _drawn:
			_drawn = f
			queue_redraw()

	func _draw() -> void:
		FirePx.frame(self, sheet, start + int(_age * FirePx.STEP), Vector2(0, 9 if victim != null else 0))   # a victim's feet
