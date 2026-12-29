class_name Thunderstorm extends Spell
## Author: Trieu Lai
## Sorcerer ult (Razor's Eye of the Storm): a storm follows you for DURATION seconds. Every STRIKE_EVERY seconds one
## bolt hits ONE foe within RADIUS: the one with the lowest health share (nearest breaks a tie), so it picks off the
## weak. Every strike on the same foe hits harder (+STACK per earlier strike on it, like Razor's armour shred).
## The storm's edge shows the reach: get out of it. Silent strikes: no knockback. Always casts; bots only start it with a foe in the ring (worth_casting).

const DURATION := 3.5
const RADIUS := 320.0
const STRIKE_EVERY := 0.45
const STACK := 1
const SorcererHunFx := preload("res://spells/sorcerer_hunfx.gd")
const IMPACT := "thunderstorm"          ## take_damage cause: the crackle replaces the shared hit flash

static func in_ring(at: Vector2, foes: Array[Node2D]) -> Array[Node2D]:
	var out: Array[Node2D] = []
	for e in foes:
		var d: Vector2 = (e.global_position - at) / KnightFx.GROUND_SCALE   # the reach lies on the 2:1 ground: an ellipse
		if d.length() <= RADIUS + 14.0:
			out.append(e)
	return out

## The foe the next bolt hits: lowest hp share in the ring, then nearest. Null if the ring is empty.
static func pick(at: Vector2, foes: Array[Node2D]) -> Node2D:
	var best: Node2D = null
	var best_k := INF
	for e in in_ring(at, foes):
		var share: float = float(e.hp) / maxf(e.max_hp, 1.0) if "hp" in e and "max_hp" in e else 1.0
		var k := share * 10000.0 + e.global_position.distance_to(at)
		if k < best_k:
			best_k = k
			best = e
	return best

## Damage of a strike on a foe already struck `n` times by this storm.
static func strike_damage(base: int, n: int) -> int:
	return base + STACK * n

## Strikes in a full storm.
static func strikes() -> int:
	return int(floor(DURATION / STRIKE_EVERY + 0.001))

class Storm extends Node2D:
	## Looks (visual only): a rain of lightning laid over the reach (SorcererHunFx.storm, a loop on the 2:1 ground) and a bolt
	## from the sky onto each struck foe (SorcererHunFx.strike), each with the confirmed-hit flash. The storm's art dies
	## down just before it ends.
	var caster: Node2D
	var dmg := 9
	var _age := 0.0
	var _next := STRIKE_EVERY
	var chain := false
	var _struck := {}                   ## foe -> strikes so far (the shred)
	var _fx: HunFX2D
	var _stopped := false

	func _ready() -> void:
		z_index = 5
		_fx = SorcererHunFx.range_fx(self, RADIUS)

	func _physics_process(delta: float) -> void:
		_age += delta
		if not is_instance_valid(caster) or caster.down or _age >= DURATION + 0.3:
			queue_free()
			return
		global_position = caster.global_position
		if not _stopped and _age >= DURATION - 0.4 and is_instance_valid(_fx):
			_stopped = true
			_fx.stop()
		if _age >= _next and _age <= DURATION:
			_next += STRIKE_EVERY
			var e := Thunderstorm.pick(global_position, Spell.foes(caster))
			if e:
				var n: int = _struck.get(e, 0)
				if e.take_damage(Thunderstorm.strike_damage(dmg, n), e.global_position, true, caster, IMPACT) and chain:
					Player.EVO.arc(caster, e.global_position, e, 185, 3)
				_struck[e] = n + 1
				SorcererHunFx.blast(get_parent(), e.global_position + Vector2(0, 14))
				LightningBolt.victim_impact(e)   # the strike is silent (no stagger), so it has no confirmed-hit art: the flash plays here
				Sfx.play("zap", global_position, -6.0, 1.25)

func _init() -> void:
	SorcererHunFx.warm()
	display_name = "Thunderstorm"
	cooldown = 0.6     # the charge is the real gate; this only covers the cast lock
	damage = 7
	sfx = "zap"
	cast_pitch = 0.9

func ult_lock() -> float:
	return DURATION + 0.5

## Bots only: is anyone there to make it worth spending the charge? (Players can always cast it.)
func worth_casting(caster: Node2D, _aim_pos: Vector2) -> bool:
	return not in_ring(caster.global_position, Spell.foes(caster)).is_empty()

func cast(caster: Node2D, _aim_dir: Vector2, _aim_pos: Vector2) -> float:
	var s := Storm.new()
	s.caster = caster
	s.chain = caster is Player and caster.evolved("ult_thunderstorm")
	s.dmg = damage
	s.global_position = caster.global_position
	caster.get_parent().add_child(s)
	return cooldown
