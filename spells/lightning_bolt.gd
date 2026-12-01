class_name LightningBolt extends Spell
## Author: Trieu Lai
## Sorcerer right click (Zeus): a bolt from the sky on the cursor (up to MAX_RANGE). A ring shows the spot for DELAY
## seconds, then everyone within RADIUS takes `damage`, is slowed, and is REVEALED for REVEAL seconds: a Rogue in his
## Smoke Screen shows up and can be locked onto again. The Sorcerer's answer to the smoke.
##
## Look (visual only; reference: Path of Exile 2's Lightning Strike): a pixelfx sheet baked at STEP fps, played by the
## spell's own clock so it stays in sync with the damage. A sigil of turning dashes draws itself on the hit circle and
## charges while a stepped leader feels down from the sky and a streamer climbs to meet it; the drawing that holds the
## damage tick is a white return stroke, then two re-strikes flicker down the channel, arcs race out along cracks it
## splits in the floor, and the channel crumbles to a cooling scorch. Floor part under the bodies, the rest above.
## Sources: tools/art/sorcerer/pixelfx/. Gameplay timing, reach and hit area are unchanged.

const MAX_RANGE := 560.0
const RADIUS := 75.0
const DELAY := 0.3
const SLOW := Vector2(0.6, 1.0)
const REVEAL := 2.5

const LightningPx := preload("res://spells/lightning_px.gd")
const PX := 1.5                     ## world px per art px: the hero sheets play at Player.SPRITE_SCALE
const STEP := 15.0                  ## drawings per second
const GROUND := Vector2(0, 14)      ## the ground point in node space (feet level)
const BODY := Vector2(0, -10)       ## a body's chest, art px from its node position (where hits and beams land)
const AIR := "lightning-strike-air"
const FLOOR := "lightning-strike-floor"
const WHITE := Color("ffffff")      ## the palette: pixelfx's VOLT ramp, so code-drawn arcs match the baked sheets
const C1 := Color("e4f6ff")
const C2 := Color("9ed8ff")
const C3 := Color("58a6ff")
const C4 := Color("5a62f0")
const C5 := Color("4630c0")
const BAYER := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
const IMPACT := "lightning_strike"   ## take_damage cause: Zap replaces the shared hit flash (Player.has_custom_impact)

static func spot(from: Vector2, aim_pos: Vector2, reach := MAX_RANGE) -> Vector2:
	return from + (aim_pos - from).limit_length(reach)

static func caught(at: Vector2, foes: Array[Node2D], hit_radius := RADIUS) -> Array[Node2D]:
	var out: Array[Node2D] = []
	for e in foes:
		if e.global_position.distance_to(at) <= hit_radius + 14.0:
			out.append(e)
	return out

static func bayer(x: int, y: int) -> float:
	return BAYER[posmod(y, 4) * 4 + posmod(x, 4)] / 16.0

class Strike extends Node2D:
	var caster: Node2D
	var dmg := 26
	var hit_radius := RADIUS
	var _age := 0.0
	var _hit := false
	var _drawn := -1
	var _floor: Node2D

	func _ready() -> void:
		_floor = Node2D.new()
		_floor.z_as_relative = false
		_floor.z_index = -1
		_floor.draw.connect(_draw_floor)
		add_child(_floor)

	func _physics_process(delta: float) -> void:
		_age += delta
		if not _hit and _age >= DELAY:
			_hit = true
			_strike()
		var d := int(_age * STEP)
		if d >= LightningPx.frames(AIR):
			queue_free()
			return
		if d != _drawn:   # held drawings: only redraw when the step changes
			_drawn = d
			queue_redraw()
			_floor.queue_redraw()

	func _strike() -> void:
		Sfx.play("zap", global_position)
		var cam := get_tree().get_first_node_in_group("camera") as GameCamera
		if cam:
			cam.shake(0.2, global_position)
		if not is_instance_valid(caster):
			return
		for e in LightningBolt.caught(global_position, Spell.foes(caster), hit_radius):   # veiled players are still in foes()
			if e.has_method("reveal"):
				e.reveal(REVEAL)
			if Spell.hit(self, e, dmg, global_position, false, caster, IMPACT) and e.has_method("apply_slow"):
				e.apply_slow(SLOW.x, SLOW.y)

	func _draw() -> void:
		LightningPx.frame(self, AIR, int(_age * STEP), GROUND / PX)

	func _draw_floor() -> void:
		var scale_factor := hit_radius / RADIUS
		_floor.draw_set_transform(GROUND, 0.0, Vector2.ONE * scale_factor)
		LightningPx.frame(_floor, FLOOR, int(_age * STEP), Vector2.ZERO)

## Confirmed-hit art on a struck foe: the hit point overloads into a knot of crackling zigzags round a white heart
## (pixelfx sheet "zap-knot"). Routed through the authoritative result (Player.play_custom_impact) and replaces the
## shared impact flash, so the hit reads once. `small`: the basic's version (Chain Lightning) skips the opening flash.
static func victim_impact(victim: Node2D, small := false) -> void:
	var z := Knot.new()
	z.victim = victim
	z.start = 2 if small else 0
	z.z_index = 7
	z.global_position = victim.global_position
	victim.get_parent().add_child(z)   # a sibling, not a child: the victim's hit flash would tint it

class Knot extends Node2D:
	var victim: Node2D
	var start := 0
	var _age := 0.0
	var _drawn := -1

	func _process(delta: float) -> void:
		_age += delta
		var d := start + int(_age * STEP)
		if d >= LightningPx.frames("zap-knot") or not is_instance_valid(victim):
			queue_free()
			return
		global_position = victim.global_position   # rides on the victim through knockback and the slow
		if d != _drawn:
			_drawn = d
			queue_redraw()

	func _draw() -> void:
		LightningPx.frame(self, "zap-knot", start + int(_age * STEP), BODY)

var hit_radius := RADIUS
var cast_range := MAX_RANGE

func _init(variant := "") -> void:
	LightningPx.warm()   # the kit's sheets, loaded before the first cast
	display_name = "Lightning Strike"
	cooldown = 6.0
	damage = 26
	match variant:
		"strike_bolt":
			display_name = "Strike Bolt"
			damage = 32
			hit_radius = 60.0
		"storm_bolt":
			display_name = "Storm Bolt"
			damage = 22
			cooldown = 7.0
			hit_radius = 90.0
	sfx = "zap"
	cast_pitch = 1.1

func cast(caster: Node2D, _aim_dir: Vector2, aim_pos: Vector2) -> float:
	var s := Strike.new()
	s.caster = caster
	s.dmg = damage
	s.hit_radius = hit_radius
	s.position = spot(caster.global_position, aim_pos, cast_range)
	s.z_index = 6
	Spell.spawn(caster, caster.get_parent(), s)
	return cooldown
