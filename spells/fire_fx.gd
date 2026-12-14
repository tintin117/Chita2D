## Author: Trieu Lai
## FireFx (load with preload: `const FireFx := preload("res://spells/fire_fx.gd")`).
## The Mage kit's one-shot effect nodes: the lick of flame on a burnt foe (FirePx's baked sheet) and the Fire Orb
## burst (hun0fx, see MageFx).

const FirePx := preload("res://spells/fire_px.gd")
const MageFx := preload("res://spells/mage_fx.gd")

## Confirmed-hit art on a burnt foe (replaces the shared hit flash): a flame up the body that flares and dies.
static func victim_impact(victim: Node2D, kind: String) -> void:
	MageFx.hit(victim.get_parent(), victim.global_position + Vector2(0, -30), 9.0 if kind == FirePx.FIELD_IMPACT else 14.0)   # a field tick: a smaller flash

## Fire Orb burst: the hun0fx blast (MageFx).
static func orb_burst(parent: Node, at: Vector2) -> void:
	MageFx.orb_burst(parent, at)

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
