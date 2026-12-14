class_name ChainLightning extends Spell
## Author: Trieu Lai
## Sorcerer basic: an instant zap at the foe nearest the cursor (or in the aim cone) within range_px, which then jumps to
## the nearest foe not yet hit within JUMP of the last one, CHAINS targets in all, each jump weaker (FALLOFF).
## No foe in reach: a short fizzle toward the aim, so a miss still reads. The chain is picked on every peer from the
## same positions (like Shadow Dance); the victim's own peer decides each hit.

const RANGE := 380.0   ## default; the hero's attack_range overrides it through range_px
var range_px := RANGE
const JUMP := 230.0
const CHAINS := 3
const FALLOFF := 0.75        ## each jump deals this much of the one before
const BOLT := Color(0.55, 0.75, 1.0)   ## the kit's old smooth tint (Ball Lightning still uses it)
const SorcererHunFx := preload("res://spells/sorcerer_hunfx.gd")
const StormPx := preload("res://spells/storm_px.gd")
const LightningPx := preload("res://spells/lightning_px.gd")
const FRAME := 30.0                      ## Arc drawings per second: one link per drawing
const IMPACT := "chain_lightning"        ## take_damage cause: a small crackle replaces the shared hit flash
const LOCK_RADIUS := 150.0
const ASSIST := 0.55

## The chain from `from`: `first`, then repeatedly the nearest unhit foe within JUMP of the last link, up to `count`.
static func chain(first: Node2D, foes: Array[Node2D], count: int) -> Array[Node2D]:
	var out: Array[Node2D] = []
	if first == null:
		return out
	out.append(first)
	while out.size() < count:
		var last: Node2D = out.back()
		var best: Node2D = null
		var best_d := JUMP
		for e in foes:
			if e in out:
				continue
			var d := e.global_position.distance_to(last.global_position)
			if d <= best_d:
				best_d = d
				best = e
		if best == null:
			break
		out.append(best)
	return out

## Damage of link `i` (0 = the first target).
static func link_damage(base: int, i: int) -> int:
	return maxi(roundi(base * pow(FALLOFF, i)), 1)

class Arc extends Node2D:
	## One hun0fx beam per link (SorcererHunFx.beam), link i lighting up i/FRAME seconds after the one before so the chain
	## jumps. Damage is already dealt (instantly) when this is made; the whole chain is gone in about a second.
	var points: PackedVector2Array
	var big := false
	var fizzle := false   ## no foe: the last point is just where the zap died

	func _ready() -> void:
		z_index = 6
		for i in range(1, points.size()):
			var a := points[i - 1]
			var b := points[i]
			get_tree().create_timer((i - 1) / FRAME).timeout.connect(func() -> void:
				if is_inside_tree():
					SorcererHunFx.beam(self, to_local(a), to_local(b)))
		get_tree().create_timer(points.size() / FRAME + 1.2).timeout.connect(queue_free)

## The jump's hit knot, `delay` seconds from now (when its link lands in the Arc).
static func knot_later(caster: Node2D, delay: float, victim: Node2D) -> void:
	caster.get_tree().create_timer(delay).timeout.connect(func() -> void:
		if is_instance_valid(victim):
			LightningBolt.victim_impact(victim, true))

func _init() -> void:
	SorcererHunFx.warm()
	display_name = "Chain Lightning"
	cooldown = 0.55
	damage = 11
	sfx = "zap"
	cast_pitch = 1.35

func reach() -> float:
	return range_px

func target(caster: Node2D, aim_pos: Vector2, dir: Vector2) -> Node2D:
	if caster.get("ai"):
		return null
	return Spell.pick_foe(caster, aim_pos, dir, LOCK_RADIUS, ASSIST, range_px)

func cast(caster: Node2D, aim_dir: Vector2, aim_pos: Vector2) -> float:
	var from: Vector2 = caster.global_position + Vector2(0, -20)
	var foes := Spell.foes(caster)
	var first: Node2D = lock if is_instance_valid(lock) else Spell.pick_foe(caster, aim_pos, aim_dir, LOCK_RADIUS, ASSIST, range_px)
	var links := chain(first, foes, CHAINS)
	var pts := PackedVector2Array([from])
	for i in links.size():
		var e := links[i]
		pts.append(e.global_position + LightningBolt.BODY * StormPx.PX)
		Player.basic_hit = true
		e.take_damage(link_damage(damage, i), from if i == 0 else links[i - 1].global_position, i > 0, caster, IMPACT)
		if i > 0:   # the jumps are silent hits (no confirmed-hit art): the knot plays here, as the link lands
			knot_later(caster, i / FRAME, e)
		Player.basic_hit = false
	if links.is_empty():   # a fizzle: the zap goes a little way and dies
		pts.append(from + aim_dir.normalized() * range_px * 0.35)
	var arc := Arc.new()
	arc.points = pts
	arc.fizzle = links.is_empty()
	caster.get_parent().add_child(arc)
	return cooldown
