class_name SmokeScreen extends Spell
const RogueHunFx := preload("res://spells/rogue_hunfx.gd")
const KnightFx := preload("res://spells/knight_fx.gd")
## Rogue ult (Riki-style): drop a cloud of smoke at the cursor for DURATION seconds.
##  - Foes inside swing blind: each of their hits has Player.SMOKE_MISS chance to miss.
##  - The Rogue inside is veiled: gone from everyone else's screen (sprite, name, bar), nothing can lock onto it, bots
##    lose it, and every stab counts as a backstab (Backstab passive).
## Area hits still find a veiled Rogue: an Ember Field or a Meteor thrown into the smoke is the counterplay, and so is
## leaving the cloud. Always fires: it is a zone, not a target.
## Note: the miss chance is output randomness, against pillar 2. Kept because asked; a deterministic version would be
## "every other hit from inside misses".

const MAX_RANGE := 500.0
const RADIUS := 200.0
const DURATION := 4.5
const REFRESH := 0.15   ## statuses granted per frame last this long: they drop almost at once after stepping out

static func spot(from: Vector2, aim_pos: Vector2) -> Vector2:
	return from + (aim_pos - from).limit_length(MAX_RANGE)

static func inside(at: Vector2, pos: Vector2) -> bool:
	return ((pos - at) / KnightFx.GROUND_SCALE).length() <= RADIUS   # the ground is drawn 2:1, so the cloud is an ellipse like the other zones

class Cloud extends Node2D:
	var caster: Node2D
	var _age := 0.0
	var _fx: HunFX2D

	func _ready() -> void:
		z_index = 8   # above the players: you cannot see who is in there
		add_to_group("zones")
		_fx = RogueHunFx.smoke(self, SmokeScreen.RADIUS)

	func _physics_process(delta: float) -> void:
		_age += delta
		if _fx and _age >= SmokeScreen.DURATION - 0.6:
			_fx.stop()   # let it thin out instead of cutting off
			_fx = null
		if _age >= SmokeScreen.DURATION:
			queue_free()
			return
		if is_instance_valid(caster) and not caster.down:
			if SmokeScreen.inside(global_position, caster.global_position) and caster.has_method("veil"):
				caster.veil(SmokeScreen.REFRESH)
			for e in Spell.foes(caster):
				if SmokeScreen.inside(global_position, e.global_position) and e.has_method("smoke"):
					e.smoke(SmokeScreen.REFRESH)
		queue_redraw()

## Bots: drop it on a fight, not on empty ground (a foe near the spot it lands).
func worth_casting(caster: Node2D, aim_pos: Vector2) -> bool:
	var at := spot(caster.global_position, aim_pos)
	for e in Spell.foes(caster):
		if e.global_position.distance_to(at) < RADIUS + 60.0:
			return true
	return false

func _init() -> void:
	display_name = "Smoke Cloud"
	RogueHunFx.warm()   # the kit's effects, made ready before the first cast
	cooldown = 0.6     # the charge is the real gate; this only covers the cast lock
	damage = 0
	sfx = "dash"
	cast_pitch = 0.6

func ult_lock() -> float:
	return DURATION + 0.5

func cast(caster: Node2D, _aim_dir: Vector2, aim_pos: Vector2) -> float:
	var c := Cloud.new()
	c.caster = caster
	c.position = spot(caster.global_position, aim_pos)
	caster.get_parent().add_child(c)
	return cooldown
