class_name FsWeapon extends Spell
## Friendslop pickup weapons. Every weapon goes in the LMB slot (0) and replaces the Bonk while it lasts: until `uses`
## run out or `time` seconds pass. RMB is always the Hook. (`slot` stays in DEFS as the seam if that ever changes.) Built by make(); the Player casts it through the same _net_cast
## path as any spell, so every peer spawns identical projectiles / blasts (anything random comes from the caster's seeded rng).

## Per weapon: name, slot, uses, time (s), cd (s), dmg; the rest feeds the bots (reach band, needs a clear line, projectile speed to lead).
const DEFS := {
	"slingshot": {"name": "Slingshot", "slot": 0, "uses": 14, "time": 15.0, "cd": 0.32, "dmg": 7, "min": 0.0, "max": 400.0, "los": true, "speed": 720.0, "sfx": "bow"},
	"firecracker": {"name": "Firecracker", "slot": 0, "uses": 4, "time": 15.0, "cd": 1.6, "dmg": 16, "min": 60.0, "max": 320.0, "los": false, "speed": 0.0, "sfx": "fire"},
	"hammer": {"name": "War Hammer", "slot": 0, "uses": 8, "time": 14.0, "cd": 0.8, "dmg": 30, "min": 0.0, "max": 135.0, "los": false, "speed": 0.0, "sfx": "swing"},
	"frost_gun": {"name": "Frost Gun", "slot": 0, "uses": 30, "time": 12.0, "cd": 0.16, "dmg": 5, "min": 0.0, "max": 380.0, "los": true, "speed": 760.0, "sfx": "ice"},
	"boomerang": {"name": "Boomerang", "slot": 0, "uses": 5, "time": 14.0, "cd": 1.3, "dmg": 15, "min": 60.0, "max": 380.0, "los": false, "speed": 0.0, "sfx": "swing"},
	"bomb_launcher": {"name": "Bomb Launcher", "slot": 0, "uses": 5, "time": 14.0, "cd": 1.2, "dmg": 26, "min": 120.0, "max": 480.0, "los": false, "speed": 0.0, "sfx": "swing"},
	"rocket": {"name": "Rocket Launcher", "slot": 0, "uses": 4, "time": 12.0, "cd": 1.0, "dmg": 38, "min": 140.0, "max": 800.0, "los": true, "speed": 900.0, "sfx": "fire"},
	"meteor": {"name": "Meteor Storm", "slot": 0, "uses": 2, "time": 12.0, "cd": 3.0, "dmg": 28, "min": 100.0, "max": 450.0, "los": false, "speed": 0.0, "sfx": "fire"},
	"gatling": {"name": "Gatling Gun", "slot": 0, "uses": 60, "time": 12.0, "cd": 0.07, "dmg": 5, "min": 0.0, "max": 440.0, "los": true, "speed": 800.0, "sfx": "shoot"},
}

var id := ""
var evolved_shots := 0
var slot := 0
var uses := 1
var time := 12.0
var until := 0.0           ## seconds (Time.get_ticks_msec / 1000) when it runs out; set by the Player when it is picked up
var min_range := 0.0
var max_range := 400.0
var needs_los := false
var lead_speed := 0.0
var _melee: HeroBasic      ## the hammer is a slow, heavy HeroBasic arc

static func ids() -> Array:
	return DEFS.keys()

static func make(weapon_id: String) -> FsWeapon:
	var d: Dictionary = DEFS[weapon_id]
	var w := FsWeapon.new()
	w.id = weapon_id
	w.display_name = d.name
	w.slot = d.slot
	w.uses = d.uses
	w.time = d.time
	w.cooldown = d.cd
	w.damage = d.dmg
	w.sfx = d.sfx
	w.min_range = d.min
	w.max_range = d.max
	w.needs_los = d.los
	w.lead_speed = d.speed
	if weapon_id == "hammer":
		var h := HeroBasic.new()
		h.mode = "arc"
		h.radius = 135.0
		h.arc_angle = 2.3
		h.windup = 0.18
		h.active = 0.14
		h.damage = w.damage
		h.cooldown = w.cooldown
		h.finisher_mult = 1.0
		h.finisher_cd_mult = 1.0
		w._melee = h
	return w

## Draft Rounds: a bought weapon, kept for the match, with its own damage and cooldown.
static func make_permanent(weapon_id: String, hit: int, cd: float) -> FsWeapon:
	var w := make(weapon_id)
	w.uses = 1 << 30
	w.time = INF
	w.until = INF
	w.damage = hit
	w.cooldown = cd
	if w._melee:
		w._melee.damage = hit
		w._melee.cooldown = cd
	return w

func permanent() -> bool:
	return is_inf(until)

func seconds_left() -> float:
	return maxf(until - Time.get_ticks_msec() / 1000.0, 0.0)

func aim(caster: Node2D, dir: Vector2) -> Vector2:
	if _melee:
		return _melee.aim(caster, dir)
	return Spell.assist_dir(caster, dir, 0.25, 420.0) if id == "slingshot" else dir

## Compute each shot from the base damage, never from the previous shot.
func cast_camp(caster: Player, dir: Vector2, pos: Vector2) -> float:
	var base := damage
	var mult := caster.damage_mult
	if caster.ambushing() and caster.hero.stalk:
		mult *= 1.3
	if caster.fiended() and not _melee: # HeroBasic already handles Demon Form.
		mult *= Fiendform.DAMAGE
	damage = maxi(1, roundi(base * mult))
	if _melee:
		_melee.damage = damage
	if display_name != "Golden Bonk" and caster.evolved(id):
		evolved_shots += 1
		_evolve(caster, dir, pos)
	var cd := cast(caster, dir, pos)
	damage = base
	if _melee:
		_melee.damage = base
	return cd

func _evolve(p: Player, dir: Vector2, pos: Vector2) -> void:
	var at := p.global_position
	var scene := p.get_tree().current_scene
	match id:
		"slingshot":
			if evolved_shots % 3 == 0:
				for angle in [-0.21, 0.21]:
					Player.EVO.dart(p, at, dir.rotated(angle), 4, 390, Player.EVO.GOLD)
		"firecracker":
			for side in [-1, 1]:
				var point: Vector2 = _lob_target(p, pos, 320) + dir.orthogonal() * 93 * side
				scene.add_child(Explosion.new().setup(point, 76, 6, 0.73, p))
		"boomerang":
			var out := dir.rotated(0.32)
			var blade := Boomerang.new()
			blade.setup(at + out * 24, out * 680, 4, true, p)
			blade.home = p
			blade.pierce = 99
			blade.radius = 16
			scene.add_child(blade)
		"hammer":
			if evolved_shots % 2 == 0:
				Player.EVO.pulse(p, at, 155, 0.25, 6, Player.EVO.GOLD, "launch")
		"bomb_launcher":
			Player.EVO.pulse(p, _lob_target(p, pos, 480), 160, 0.51, 0, Player.EVO.VOID_TINT, "pull")
		"meteor":
			Player.EVO.pulse(p, _lob_target(p, pos, 450), 192, 0.54, 0, Player.EVO.FIRE, "pull")

func cast(caster: Node2D, aim_dir: Vector2, aim_pos: Vector2) -> float:
	var scene := caster.get_tree().current_scene
	var from := caster.global_position + Vector2(0, 8)
	match id:
		"slingshot":
			_bolt(scene, caster, aim_dir, 720.0, 0.55, 9.0, Color(0.85, 0.7, 0.4))
		"frost_gun":
			var p := IceBolt.new()
			p.setup(from + aim_dir * 28.0, aim_dir * 760.0, damage, true, caster)
			p.radius = 10.0
			p.life = 0.5
			p.color = Color(0.55, 0.88, 1.0)
			if evolved_shots > 0 and evolved_shots % 4 == 0:
				p.freeze_hit = true
				p.radius = 15
				p.color = Color.WHITE
			scene.add_child(p)
		"gatling":
			var rng: RandomNumberGenerator = caster.get("rng")
			var dir := aim_dir.rotated(rng.randf_range(-0.09, 0.09))
			if evolved_shots > 0 and evolved_shots % 5 == 0:
				Player.EVO.dart(caster, from, aim_dir, damage + 3, 550, Player.EVO.ICE, 3)
			else:
				_bolt(scene, caster, dir, 800.0, 0.55, 8.0, Color(1.0, 0.9, 0.35))
		"hammer":
			return _melee.cast(caster, aim_dir, aim_pos)
		"firecracker":
			var t := _lob_target(caster, aim_pos, 320.0)
			_lob(scene, from, t, 0.5, Color(1.0, 0.55, 0.3))
			scene.add_child(Explosion.new().setup(t, 85.0, damage, 0.5, caster))
		"bomb_launcher":
			var t := _lob_target(caster, aim_pos, 480.0)
			_lob(scene, from, t, 0.75, Color(0.2, 0.2, 0.25))
			scene.add_child(Explosion.new().setup(t, 120.0, damage, 0.75, caster))
		"boomerang":
			var b := Boomerang.new().setup(from + aim_dir * 24.0, aim_dir * 760.0, damage, true, caster)
			b.home = caster
			b.pierce = 99
			b.radius = 16.0
			scene.add_child(b)
		"rocket":
			var r := Rocket.new()
			r.setup(from + aim_dir * 30.0, aim_dir * 900.0, damage, true, caster)
			r.radius = 12.0
			r.life = 1.0
			r.silent = true
			r.afterblast = evolved_shots > 0
			scene.add_child(r)
		"meteor":
			var rng: RandomNumberGenerator = caster.get("rng")
			var centre := _lob_target(caster, aim_pos, 450.0)
			for i in 8:
				var spot := centre if i == 0 else centre + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(40.0, 280.0)
				var wait := 0.6 + i * 0.17
				scene.add_child(Explosion.new().setup(spot, 85.0, damage, wait, caster))
	return cooldown

func _bolt(scene: Node, caster: Node2D, dir: Vector2, speed: float, life: float, radius: float, color: Color) -> void:
	var p := Projectile.new().setup(caster.global_position + dir * 28.0 + Vector2(0, 8), dir * speed, damage, true, caster)
	p.radius = radius
	p.life = life
	p.color = color
	scene.add_child(p)

## Where a lobbed shot lands: the aim point, no farther than `reach` from the caster.
static func _lob_target(caster: Node2D, aim_pos: Vector2, reach: float) -> Vector2:
	var off := aim_pos - caster.global_position
	return caster.global_position + off.limit_length(reach)

static func _lob(scene: Node, from: Vector2, to: Vector2, secs: float, color: Color) -> void:
	var l := Lob.new()
	l.from = from
	l.to = to
	l.secs = secs
	l.color = color
	scene.add_child(l)

## The ball in the air between a lobbed shot's thrower and its blast.
class Lob extends Node2D:
	var from := Vector2.ZERO
	var to := Vector2.ZERO
	var secs := 0.5
	var color := Color.WHITE
	var _age := 0.0

	func _ready() -> void:
		z_index = 20

	func _process(delta: float) -> void:
		_age += delta
		if _age >= secs:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		var k := clampf(_age / secs, 0.0, 1.0)
		var p := from.lerp(to, k) - global_position + Vector2(0, -sin(k * PI) * 90.0)
		draw_circle(from.lerp(to, k) - global_position, 7.0 * (1.0 - 0.3 * sin(k * PI)), Color(0, 0, 0, 0.25))
		draw_circle(p, 9.0, Color.BLACK)
		draw_circle(p, 7.0, color)

## Frost Gun bolt: a hit also slows the victim (applied on the victim's own peer, which is the one that simulates its movement).
class IceBolt extends Projectile:
	var freeze_hit := false

	func _damage_body(body: Node, amount: int, from: Vector2) -> bool:
		var landed := super._damage_body(body, amount, from)
		if landed and freeze_hit:
			Spell.freeze(body, 0.32)
		return landed

	func _on_body_entered(body: Node) -> void:
		var live: bool = not passes(body)
		super(body)
		if live and body.has_method("apply_slow") and body.has_method("owns") and body.owns():
			if source is Player and source.camp_match:
				body.apply_slow(0.75, 0.65)
			else:
				body.apply_slow(0.45, 1.6)

## Flies out, then curves back to its thrower, hitting everything on both legs. Passes through rocks.
class Boomerang extends Projectile:
	const OUT_TIME := 0.5
	var home: Node2D
	var _age := 0.0
	var _turned := false

	func _physics_process(delta: float) -> void:
		_age += delta
		if _age >= OUT_TIME:
			if not _turned:
				_turned = true
				_hit.clear()   # it can hit everyone again on the way back
			if not is_instance_valid(home) or _age > 3.0:
				queue_free()
				return
			var to := home.global_position - global_position
			if to.length() < 34.0:
				queue_free()
				return
			velocity = to.normalized() * 840.0
		position += velocity * delta
		rotation += delta * 18.0
		queue_redraw()

	func _on_body_entered(body: Node) -> void:
		if body.has_method("take_damage"):
			super(body)

	func _draw() -> void:
		var pts := PackedVector2Array([Vector2(-16, -12), Vector2(14, 0), Vector2(-16, 12), Vector2(-6, 0)])
		draw_colored_polygon(pts, Color(0.45, 0.9, 0.5))
		draw_polyline(pts + PackedVector2Array([pts[0]]), Color.BLACK, 2.5)

## Rocket: explodes on the first body or when its fuel runs out. The blast, not the missile, does the damage.
class Rocket extends Projectile:
	var afterblast := false
	var _done := false

	func _physics_process(delta: float) -> void:
		position += velocity * delta
		life -= delta
		queue_redraw()
		if life <= 0.0:
			_explode()

	func _on_body_entered(body: Node) -> void:
		if passes(body):
			return
		_explode()

	func _explode() -> void:
		if _done:
			return
		_done = true
		var boom := Explosion.new().setup(global_position, 150.0, damage, 0.03, source)
		get_parent().add_child.call_deferred(boom)
		if afterblast:
			var echo := Explosion.new().setup(global_position, 107, 8, 0.48, source)
			get_parent().add_child.call_deferred(echo)
		queue_free()

	func _draw() -> void:
		var a := velocity.angle()
		var f := Vector2.from_angle(a)
		draw_circle(-f * 18.0, 9.0, Color(1.0, 0.6, 0.15, 0.7))
		draw_circle(-f * 10.0, 6.0, Color(1.0, 0.9, 0.4))
		draw_line(-f * 14.0, f * 14.0, Color.BLACK, 11.0)
		draw_line(-f * 12.0, f * 12.0, Color(0.9, 0.25, 0.2), 7.0)
		draw_circle(f * 14.0, 5.0, Color(0.95, 0.95, 0.95))
