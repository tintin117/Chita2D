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
const SorcererHunFx := preload("res://spells/sorcerer_hunfx.gd")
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
const LIFE := 1.3                   ## seconds the sky bolt's art lives
const IMPACT := "lightning_strike"   ## take_damage cause: Zap replaces the shared hit flash (Player.has_custom_impact)

static func spot(from: Vector2, aim_pos: Vector2) -> Vector2:
	return from + (aim_pos - from).limit_length(MAX_RANGE)

static func caught(at: Vector2, foes: Array[Node2D]) -> Array[Node2D]:
	var out: Array[Node2D] = []
	for e in foes:
		if e.global_position.distance_to(at) <= RADIUS + 14.0:
			out.append(e)
	return out

static func bayer(x: int, y: int) -> float:
	return BAYER[posmod(y, 4) * 4 + posmod(x, 4)] / 16.0

class Strike extends Node2D:
	var caster: Node2D
	var dmg := 26
	var _age := 0.0
	var _hit := false
	var _ring: HunFX2D
	var _stopped := false

	func _ready() -> void:
		_ring = SorcererHunFx.field(self, Vector2(0, 14), RADIUS)   # Combo_ThunderField on the spot; the damage lands at DELAY

	func _physics_process(delta: float) -> void:
		_age += delta
		if not _hit and _age >= DELAY:
			_hit = true
			SorcererHunFx.blast(self, Vector2(0, 14))   # the strike down, the same Blast_Electricity_01 (and size) as the Thunderstorm's
			_strike()
		if not _stopped and _age >= LIFE - 0.5 and is_instance_valid(_ring):
			_stopped = true
			_ring.stop()
		if _age >= LIFE:
			queue_free()

	func _strike() -> void:
		Sfx.play("zap", global_position)
		var cam := get_tree().get_first_node_in_group("camera") as GameCamera
		if cam:
			cam.shake(0.2, global_position)
		if not is_instance_valid(caster):
			return
		for e in LightningBolt.caught(global_position, Spell.foes(caster)):   # veiled players are in foes(): only lock-on skips them
			if e.has_method("reveal"):
				e.reveal(REVEAL)
			if e.take_damage(dmg, global_position, false, caster, IMPACT) and e.has_method("apply_slow"):
				e.apply_slow(SLOW.x, SLOW.y)

## Confirmed-hit art on a struck foe (SorcererHunFx.hit). Routed through the authoritative result (Player.play_custom_impact)
## and replaces the shared impact flash, so the hit reads once. `small`: the basic's version (Chain Lightning).
static func victim_impact(victim: Node2D, small := false) -> void:
	SorcererHunFx.hit(victim.get_parent(), victim.global_position + Vector2(0, -16), small)

func _init() -> void:
	SorcererHunFx.warm()
	display_name = "Lightning Strike"
	cooldown = 6.0
	damage = 26
	sfx = "zap"
	cast_pitch = 1.1

func cast(caster: Node2D, _aim_dir: Vector2, aim_pos: Vector2) -> float:
	var s := Strike.new()
	s.caster = caster
	s.dmg = damage
	s.position = spot(caster.global_position, aim_pos)
	s.z_index = 6
	caster.get_parent().add_child(s)
	return cooldown
