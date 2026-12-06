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
const StormPx := preload("res://spells/storm_px.gd")
const LightningPx := preload("res://spells/lightning_px.gd")
const STEP := 15.0                      ## drawings per second (the kit's pixel timing)
const ORB_Y := -66                      ## the orb's centre, art px above the caster (99 world px: over the raised hand)
const IMPACT := "thunderstorm"          ## take_damage cause: the crackle replaces the shared hit flash

static func in_ring(at: Vector2, foes: Array[Node2D]) -> Array[Node2D]:
	var out: Array[Node2D] = []
	for e in foes:
		if e.global_position.distance_to(at) <= RADIUS + 14.0:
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
	## Looks (visual only; reference: Path of Exile 2's Orb of Storms): a crackling orb of plasma hovers over the
	## Sorcerer (the pixelfx sheet "storm-orb", looping), hot spots rolling round its skin and arcs spat off it. Each
	## strike it flashes and throws a beam, inked like the library's bolts (violet halo, pale body, white core), that re-jags
	## between drawings onto the picked foe, leaving a patch of shocked ground that crackles out. The reach is a faint
	## dithered edge with short arcs flickering at random points along it, not a hard ring. Pixel art on the hero
	## grid, STEP drawings a second; the orb and the edge open over the first drawings and break up over the tail.
	var caster: Node2D
	var dmg := 9
	var _age := 0.0
	var _next := STRIKE_EVERY
	var _bolts: Array[Dictionary] = []   ## {at, age, seed}: visual only
	var _struck := {}                   ## foe -> strikes so far (the shred)
	var _floor: Node2D
	var _sky: Node2D
	var _drawn := -1
	var _seed := 0

	func _ready() -> void:
		z_index = 5
		_seed = randi()
		_floor = Node2D.new()
		_floor.z_as_relative = false
		_floor.z_index = -1
		_floor.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_floor.draw.connect(_draw_floor)
		add_child(_floor)
		_sky = Node2D.new()
		_sky.z_as_relative = false
		_sky.z_index = 9
		_sky.draw.connect(_draw_orb)
		add_child(_sky)
		var swirl := AnimatedSprite2D.new()   # the pack's storm wind turning over the ring
		swirl.sprite_frames = SheetFrames.seq(SheetFrames.FX + "AoE/Storm/", 14.0, true)
		swirl.scale = Vector2(RADIUS * 2.0 / 170.0, RADIUS / 170.0)   # flattened onto the floor
		swirl.position = Vector2(0, 14)
		swirl.modulate = Color(0.75, 0.85, 1.0, 0.35)
		swirl.z_as_relative = false
		swirl.z_index = -1
		add_child(swirl)
		swirl.play("fx")

	func _physics_process(delta: float) -> void:
		_age += delta
		if not is_instance_valid(caster) or caster.down or _age >= DURATION + 0.3:
			queue_free()
			return
		global_position = caster.global_position
		if _age >= _next and _age <= DURATION:
			_next += STRIKE_EVERY
			var e := Thunderstorm.pick(global_position, Spell.foes(caster))
			if e:
				var n: int = _struck.get(e, 0)
				e.take_damage(Thunderstorm.strike_damage(dmg, n), e.global_position, true, caster, IMPACT)
				_struck[e] = n + 1
				_bolts.append({"at": e.global_position, "age": _age, "seed": randi()})
				LightningBolt.victim_impact(e)   # the strike is silent (no stagger), so it has no confirmed-hit art: the knot plays here
				Sfx.play("zap", global_position, -6.0, 1.25)
				_drawn = -1   # a new beam: draw it this frame, not at the next step
		var d := int(_age * STEP)
		if d != _drawn:
			_drawn = d
			queue_redraw()
			_floor.queue_redraw()
			_sky.queue_redraw()

	## 0..1: how open the storm is (opens over 3 drawings, closes over the tail).
	func _open() -> float:
		if _age > DURATION:
			return clampf(1.0 - (_age - DURATION) / 0.3, 0.0, 1.0)
		return minf(1.0, (int(_age * STEP) + 1) / 3.0)

	## Drawings since a beam fired (0 = the brightest).
	func _bolt_step(b: Dictionary) -> int:
		return int((_age - float(b.age)) * STEP)

	## The orb's centre in art px: over the head, bobbing a pixel.
	func _orb() -> Vector2:
		return Vector2(0, ORB_Y + roundf(sin(int(_age * STEP) * 0.7)))

	## The beams, on the actors' layer so they reach down onto the foe.
	func _draw() -> void:
		for b in _bolts:
			var k := _bolt_step(b)
			if k > 3:
				continue
			var at := (to_local(b.at) / StormPx.PX).round() + LightningBolt.BODY   # the body, not the feet
			var rng := RandomNumberGenerator.new()
			rng.seed = int(b.seed) + k   # re-jags every drawing: a beam that flickers, not a frozen line
			var path := StormPx.jag(rng, _orb(), at, 8.0, 4)
			match k:
				0:   # the hero drawing: the body goes white (the zap knot plays on the foe from its confirmed hit)
					for f in StormPx.forks(rng, path, 3):
						StormPx.layered(self, f, [3, 1], [LightningBolt.C5, LightningBolt.C2])
					StormPx.layered(self, path, [5, 3, 1], [LightningBolt.C4, LightningBolt.WHITE, LightningBolt.WHITE])
				1:
					StormPx.layered(self, path, [5, 3, 1], [LightningBolt.C5, LightningBolt.C2, LightningBolt.WHITE])
				2:
					StormPx.layered(self, path, [3, 1], [LightningBolt.C5, LightningBolt.C2])
				3:
					StormPx.broken(self, path, LightningBolt.C4)
			StormPx.burst(self, at, k / 4.0, int(b.seed), 12, 12.0)

	func _draw_floor() -> void:
		var open := _open()
		var d := int(_age * STEP)
		var ground := Vector2(0, 14) / StormPx.PX
		var r := int(Thunderstorm.RADIUS / StormPx.PX)
		if open > 0.0:
			# the reach: a faint dithered edge, denser as it opens, thinning out at the end
			StormPx.band(_floor, ground, r, 12, snappedf(0.3 * open, 0.1), LightningBolt.C4)   # few cached textures
			var rng := RandomNumberGenerator.new()
			rng.seed = _seed + d
			for _i in (5 if _age <= DURATION else 2):   # arcs crackling at random points on the edge
				var a0 := rng.randf() * TAU
				var pts := PackedVector2Array()
				for q in rng.randi_range(5, 9):
					pts.append(ground + Vector2.from_angle(a0 + q * 0.035) * (r - 2 + rng.randi_range(-3, 3)))
				StormPx.poly(_floor, pts, 1, LightningBolt.C1 if rng.randf() < 0.5 else LightningBolt.C2)
		for b in _bolts:   # shocked ground where each beam landed
			var k := _bolt_step(b)
			if k > 9:
				continue
			var at := (to_local(b.at) / StormPx.PX).round() + Vector2(0, 9)
			var rng := RandomNumberGenerator.new()
			rng.seed = int(b.seed) * 7 + k
			var charge := 0.55 * (1.0 - k / 10.0)
			for y in range(-6, 7):   # dithered charge on the floor, thinning as it fades
				for x in range(-14, 15):
					var q := pow(x / 14.0, 2.0) + pow(y / 6.0, 2.0)
					if q <= 1.0 and charge * (1.2 - q) > LightningBolt.bayer(int(at.x) + x, int(at.y) + y):
						StormPx.px(_floor, at + Vector2(x, y), LightningBolt.C3 if q < 0.45 else LightningBolt.C4)
			for _i in (3 if k < 5 else 1):
				var a := rng.randf() * TAU
				var p := at
				for _j in 4:
					var q := p + Vector2(cos(a) * 4.0 + rng.randi_range(-2, 2), sin(a) * 2.0 + rng.randi_range(-1, 1))
					StormPx.thick(_floor, p, q, 1, LightningBolt.C1 if k < 3 else LightningBolt.C2)
					p = q

	func _draw_orb() -> void:
		var open := _open()
		if open <= 0.0:
			return
		var d := int(_age * STEP)
		var fired := 99
		for b in _bolts:
			fired = mini(fired, _bolt_step(b))
		var c := _orb()
		var tint := Color(1, 1, 1, snappedf(open, 0.34))   # fades in and out over its first and last drawings
		LightningPx.frame(_sky, "storm-orb", d % LightningPx.frames("storm-orb"), c, tint)
		if fired < 2:   # it flashes as it throws a beam
			StormPx.blob(_sky, c, 5.0 - fired * 2.0, 5.0 - fired * 2.0, LightningBolt.C1 if fired else LightningBolt.WHITE)
			if fired == 0:
				StormPx.ring(_sky, c, 10.0, LightningBolt.C2, 3, d)

func _init() -> void:
	LightningPx.warm()   # the kit's sheets, loaded before the first cast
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
	s.dmg = damage
	s.global_position = caster.global_position
	caster.get_parent().add_child(s)
	return cooldown
