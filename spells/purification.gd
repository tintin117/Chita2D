class_name Purification extends Spell
## Paladin right click: a wave sweeps outward, then back toward him. Each pass can hit a foe once.

const RADIUS := 150.0
const HEAL := 30
const PASS_TIME := 0.38
const FADE_TIME := 0.14
const GROUND_SQUASH := 0.58
const HIT_MARGIN := 14.0
const BURST := SheetFrames.FX + "Spells/Paladin/Purification/"
const HEAL_ART := SheetFrames.FX + "Spells/Paladin/Heal.png"
const SPARK_ART := SheetFrames.FX + "Spells/Paladin/HolySpark.png"
const SPARK := preload(SPARK_ART)
const PaladinHunFx := preload("res://spells/paladin_hunfx.gd")
const ART_RADIUS := 50.0
const SHIELD_FLASH_TIME := 0.10
## Center of the raised shield in Paladin's CastSpell release, in the native 128 px cells, per facing (SE first).
const CAST_SHIELD: Array[Vector2] = [Vector2(83, 61), Vector2(72, 67), Vector2(56, 65), Vector2(51, 56),
	Vector2(53, 44), Vector2(56, 36), Vector2(71, 37), Vector2(81, 44)]

static func ground_distance(at: Vector2, point: Vector2) -> float:
	var offset := point - at
	return Vector2(offset.x, offset.y / GROUND_SQUASH).length()

func _init() -> void:
	display_name = "Purify"
	PaladinHunFx.warm()   # the kit's effects, made ready before the first cast
	cooldown = 8.0
	damage = HEAL
	sfx = "heal"
	cast_pitch = 1.0

func cast(caster: Node2D, _aim_dir: Vector2, _aim_pos: Vector2) -> float:
	var pulse := Pulse.new()
	pulse.caster = caster
	pulse.total = damage
	pulse.position = Vector2(0, 14)
	caster.add_child(pulse)
	return cooldown

class Pulse extends Node2D:
	var caster: Node2D
	var total := HEAL
	var _fx: HunFX2D
	var _pass := 0
	var _age := 0.0
	var _radius := 0.0
	var _hit: Dictionary[Node2D, bool] = {}

	func _ready() -> void:
		z_index = -1
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_fx = PaladinHunFx.burst(self)

	func _physics_process(delta: float) -> void:
		if caster.down:
			queue_free()
			return
		var remaining := delta
		while remaining > 0.0 and _pass < 2:
			var step := minf(remaining, PASS_TIME - _age)
			var last_radius := _radius
			var last_age := _age
			_age += step
			remaining -= step
			var progress := _age / PASS_TIME
			_radius = RADIUS * (progress if _pass == 0 else 1.0 - progress)
			@warning_ignore("integer_division")
			var half := total / 2
			var amount := half if _pass == 0 else total - half
			_sweep(last_radius, _radius, amount)
			if _age >= PASS_TIME:
				_settle(amount)
				_hit.clear()
				_pass += 1
				_age = 0.0
		if _pass == 2:
			_age += remaining
			if _age >= FADE_TIME:
				queue_free()

	func _sweep(start: float, finish: float, amount: int) -> void:
		var at := caster.global_position
		var near_edge := minf(start, finish) - HIT_MARGIN
		var far_edge := maxf(start, finish) + HIT_MARGIN
		for foe in Spell.foes(caster):
			if _hit.has(foe):
				continue
			var distance := Purification.ground_distance(at, foe.global_position)
			if distance < near_edge or distance > far_edge:
				continue
			_hit[foe] = true
			if foe.take_damage(amount, at, false, caster, Player.PURIFY_IMPACT):
				PaladinHunFx.hit(foe.get_parent(), foe.global_position + Vector2(0, -30))

	func _settle(amount: int) -> void:
		if not caster.owns() or not caster.has_method("heal"):
			return
		var before: int = caster.hp
		caster.heal(amount)
		var recovered: int = caster.hp - before
		if recovered <= 0:
			return
		caster.float_text("+%d" % recovered, Color(0.5, 1.0, 0.5), 20)
		if caster.online:
			caster._net_hp.rpc(caster.hp)
