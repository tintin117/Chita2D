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
	## Pixel bolts along the chain points (world positions), inked like the pixelfx library's chain lightning: a deep
	## violet halo, a pale body and a white core, finely jagged, re-jagged every other drawing so it crackles. The
	## chain jumps: link i lights up FRAME-th of a second after link i-1, a white hero drawing, a bright one, two thin
	## ones, then it breaks up. Each foe gets the baked zap knot (LightningBolt.victim_impact): the first from its confirmed
	## hit, the silent jumps as their links land.
	## Damage is already dealt (instantly) when this draws; the whole chain is gone in about 0.23 s.
	var points: PackedVector2Array
	var big := false
	var fizzle := false   ## no foe: the last point is just where the zap died
	var _age := 0.0
	var _drawn := -1
	var _seed := 0

	func _ready() -> void:
		z_index = 6
		_seed = randi()

	func _process(delta: float) -> void:
		_age += delta
		var f := int(_age * FRAME)
		if f >= points.size() + 4:
			queue_free()
			return
		if f != _drawn:
			_drawn = f
			queue_redraw()

	func _draw() -> void:
		var f := int(_age * FRAME)
		var art := PackedVector2Array()
		for p in points:
			art.append((to_local(p) / StormPx.PX).round())
		if f < 3:   # the spark leaving the hand
			StormPx.blob(self, art[0], 3 - f, 3 - f, LightningBolt.C2)
			StormPx.blob(self, art[0], 2 - f, 2 - f, LightningBolt.WHITE)
		for i in range(1, art.size()):
			var age := f - (i - 1)
			if age < 0:
				break
			var rng := RandomNumberGenerator.new()
			rng.seed = _seed + i * 13 + (age >> 1)
			var path := StormPx.jag(rng, art[i - 1], art[i], 6.0, 4)
			var thin := 0 if i == 1 or big else 2   # later links a touch thinner: the falloff
			if age < 2:
				for k in StormPx.forks(rng, path, 2 - (thin >> 1)):
					StormPx.layered(self, k, [3, 1], [LightningBolt.C5, LightningBolt.C2])
			match age:
				0:   # the hero drawing: the body goes white
					StormPx.layered(self, path, [5 - thin, 3 - (thin >> 1), 1], [LightningBolt.C4, LightningBolt.WHITE, LightningBolt.WHITE])
				1:
					StormPx.layered(self, path, [5 - thin, 3 - (thin >> 1), 1], [LightningBolt.C5, LightningBolt.C2, LightningBolt.WHITE])
				2, 3:
					StormPx.layered(self, path, [3, 1], [LightningBolt.C5, LightningBolt.C2 if age == 2 else LightningBolt.C3])
				4:
					StormPx.broken(self, path, LightningBolt.C4)
			if age < 5:
				if fizzle and i == art.size() - 1:   # where a miss dies: a little pop
					StormPx.blob(self, art[i], maxf(0.0, 3.0 - age), maxf(0.0, 3.0 - age), LightningBolt.C2)
				StormPx.burst(self, art[i], age / 5.0, _seed + i, 8, 9.0)

## The jump's hit knot, `delay` seconds from now (when its link lands in the Arc).
static func knot_later(caster: Node2D, delay: float, victim: Node2D) -> void:
	caster.get_tree().create_timer(delay).timeout.connect(func() -> void:
		if is_instance_valid(victim):
			LightningBolt.victim_impact(victim, true))

func _init() -> void:
	LightningPx.warm()   # the kit's sheets (the hit knot), loaded before the first cast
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
