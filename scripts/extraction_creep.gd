class_name ExtractionCreep extends Dummy
## A networked creep for the Extraction mode: camp creeps, and the Demon and its horde chasers (ExtractionHorde). It extends Dummy because that is the contract every spell and
## projectile already hits (group "dummies", `down`, `knock`, stuns, burn), and borrows Enemy's sprite sheets.
## The host moves it and owns its HP (Extraction sends positions, HP and deaths); an attack is announced once and every
## peer plays it out, so damage lands on each victim's own peer. Creeps do not respawn; camp creeps stay near home.
## ponytail: enemy.gd is not reused (it is being made network-safe elsewhere); merge the two once that lands.

const STATS := {   ## first guesses
	"grunt": {"hp": 80, "speed": 140.0, "range": 70.0, "reach": 95.0, "damage": 13, "windup": 0.45, "cooldown": 1.4,
		"unit": "E1Footsoldier", "attack": "Attack1.png"},
	"archer": {"hp": 55, "speed": 105.0, "range": 400.0, "reach": 0.0, "damage": 10, "windup": 0.55, "cooldown": 1.9,
		"unit": "E2Shooter", "attack": "Attack1.png"},
	# slam: hits all round it, ignores shoves; hold: share of a stun / freeze that sticks
	# hunts: finds its way across the whole map
	"demon": {"hp": 900, "speed": 165.0, "range": 170.0, "reach": 210.0, "damage": 30, "windup": 1.0, "cooldown": 2.6,
		"unit": "E5Bruiser", "attack": "Attack2.png", "slam": true, "hold": 0.3, "scale": 2.6, "radius": 40.0,
		"hunts": true, "aggro": INF, "leash": INF},
	"chaser": {"hp": 55, "speed": 220.0, "range": 60.0, "reach": 85.0, "damage": 10, "windup": 0.35, "cooldown": 1.1,
		"unit": "E4Assassin", "attack": "Attack1.png", "tint": Color(1.25, 0.7, 1.0), "hunts": true, "aggro": INF, "leash": INF},
}
const AGGRO := 420.0      ## px: a player this close wakes it
const LEASH := 640.0      ## px from its camp spot: it gives up past this
const BACK_OFF := 220.0   ## archers walk away from anyone closer
const ARROW_SPEED := 380.0
const CHASE_REPATH := 0.4   ## seconds a chaser keeps a heading before asking the grid again
const CHASE_APART := 40.0   ## chasers push each other this far apart, so a pack surrounds instead of stacking

var raid: Extraction
var id := 0
var camp := 0
var kind := "grunt"
var hp := 1
var max_hp := 1
var net_pos := Vector2.ZERO
var sent_pos := Vector2.ZERO   ## host: the last position sent
var _stats: Dictionary
var _damage := 0              ## its hit, grown with the days
var _angry: Player             ## host: whoever hit it last
var _wind := 0.0
var _cd := 1.0
var _swing_dir := Vector2.DOWN
var _sprite: AnimatedSprite2D
var _dirs: Array[SpriteFrames] = []
var _heading := Vector2.ZERO
var _heading_in := 0.0

func _ready() -> void:
	super()
	_label.visible = false
	_stats = STATS[kind]
	var nights: int = raid.camp.get("day", 1) - 1
	max_hp = roundi(_stats.hp * (1.0 + Extraction.HP_PER_DAY * nights))
	_damage = roundi(_stats.damage * (1.0 + Extraction.DAMAGE_PER_DAY * nights))
	hp = max_hp
	home = position
	net_pos = position
	sent_pos = position
	var unit: String = _stats.unit
	_dirs = SheetFrames.build_dirs({"idle": [Enemy.UNITS % [unit, "Idle.png"], 15, 12.0],
		"run": [Enemy.UNITS % [unit, "Run.png"], 15, 20.0], "attack": [Enemy.UNITS % [unit, _stats.attack], 15, 30.0, false]})
	_sprite = AnimatedSprite2D.new()
	_sprite.sprite_frames = _dirs[1]
	var frame := float(_dirs[1].get_frame_texture("idle", 0).get_width()) / 128.0   # the Demon (Bruiser) draws on 192 px frames
	_sprite.offset = Vector2(0, -16) * frame
	var size: float = _stats.get("scale", 1.0)
	_sprite.scale = Vector2.ONE * Player.SPRITE_SCALE * size / frame
	_sprite.self_modulate = _stats.get("tint", Color.WHITE)
	add_child(_sprite)
	_sprite.play("idle")
	var bar := OverheadHpBar.new()
	bar.scale = Vector2.ONE * size
	add_child(bar)
	if _stats.has("radius"):
		for shape: CollisionShape2D in find_children("*", "CollisionShape2D", false, false):
			shape.shape.radius = _stats.radius
	if kind == "chaser":
		collision_layer = 2   # shots still hit it, but a pack cannot wall a player in

func _process(_delta: float) -> void:
	pass   # no DPS readout

func _draw() -> void:
	if _wind > 0.0 and _stats.has("slam"):
		var ripe: float = 1.0 - _wind / _stats.windup
		draw_circle(Vector2(0, 14), _stats.reach, Color(1.0, 0.2, 0.15, 0.1 + 0.2 * ripe))
		draw_arc(Vector2(0, 14), _stats.reach, 0.0, TAU, 48, Color(1.0, 0.25, 0.2, 0.9), 4.0)
	elif _wind > 0.0:
		draw_arc(Vector2(0, 14), 26.0, 0.0, TAU, 24, Color(1.0, 0.25, 0.2, 0.8), 3.0)
		draw_line(Vector2(0, 14), Vector2(0, 14) + _swing_dir * (_stats.reach if _stats.reach > 0.0 else 120.0), Color(1.0, 0.25, 0.2, 0.45), 6.0)
	if _status_left > 0.0:
		draw_arc(Vector2(0, 14), 30.0, 0.0, TAU, 24, Color(1.0, 0.95, 0.4), 3.0)

func _physics_process(delta: float) -> void:
	if down:
		return
	_status_left = maxf(_status_left - delta, 0.0)
	_chrono_left = maxf(_chrono_left - delta, 0.0)
	var held := _status_left > 0.0 or time_stopped()
	var before := position
	var host := multiplayer.is_server()
	if host:
		_burn_down(delta)
		if down:
			return
		if _stats.has("slam"):
			knock = Vector2.ZERO
		if knock.length() > 1.0 and not time_stopped():
			_walk(knock * delta)
			knock = knock.move_toward(Vector2.ZERO, Player.KNOCK_DECEL * delta)
		elif not held and _wind <= 0.0 and raid.running():
			_think(delta)
	else:
		knock = Vector2.ZERO
		position = position.lerp(net_pos, 1.0 - exp(-15.0 * delta))
	if held:
		_wind = 0.0   # a stun breaks the swing
	elif _wind > 0.0:
		_wind -= delta
		if _wind <= 0.0:
			_strike()
	var moved := position - before
	if _wind <= 0.0 and not (_sprite.animation == "attack" and _sprite.is_playing()):
		if moved.length() > 0.3:
			SheetFrames.face(_sprite, _dirs, moved)
			aim_dir = moved.normalized()
		var anim := "run" if moved.length() > 0.3 else "idle"
		if _sprite.animation != anim or not _sprite.is_playing():
			_sprite.play(anim)
	queue_redraw()

func stun(secs: float) -> void:
	super(secs * _stats.get("hold", 1.0))

func freeze(secs: float) -> void:
	super(secs * _stats.get("hold", 1.0))

func chrono_hold(secs: float, label := "TIME STOP") -> void:
	super(secs * _stats.get("hold", 1.0), label)

## Winding up an attack that hits all round it (bots step out of it).
func slamming() -> float:
	return _stats.reach if _wind > 0.0 and _stats.has("slam") else 0.0

## Host: chase and attack the nearest player, else walk home.
func _think(delta: float) -> void:
	_cd -= delta
	if kind == "chaser":
		_spread(delta)
	var foe := _pick()
	if foe == null:
		if position.distance_to(home) > 8.0:
			_walk(position.direction_to(home) * _stats.speed * delta)
		return
	var to := foe.global_position - global_position
	var dir := to.normalized()
	if to.length() <= _stats.range and _cd <= 0.0:
		_cd = _stats.cooldown
		raid._net_creep_attack.rpc(id, dir)
	elif kind == "archer" and to.length() < BACK_OFF:
		_walk(-dir * _stats.speed * delta)
	elif to.length() > _stats.range * 0.85:
		_walk(_toward(foe.global_position, delta) * _stats.speed * delta)
	else:
		SheetFrames.face(_sprite, _dirs, dir)
		aim_dir = dir

## Camp creeps walk straight; a hunter follows the map's walking grid.
func _toward(at: Vector2, delta: float) -> Vector2:
	if not _stats.get("hunts", false):
		return position.direction_to(at)
	_heading_in -= delta
	if _heading_in <= 0.0:
		_heading_in = CHASE_REPATH * randf_range(0.75, 1.25)   # staggered, so a wave does not path all in one frame
		_heading = raid.map.nav_step(position, at)
	return _heading

## ponytail: every chaser against every creep each frame; fine for ExtractionHorde.MAX_ALIVE, a grid if that grows a lot.
func _spread(delta: float) -> void:
	var push := Vector2.ZERO
	for c: ExtractionCreep in raid.creeps.values():
		if c != self and not c.down and c.kind == "chaser" and position.distance_squared_to(c.position) < CHASE_APART * CHASE_APART:
			push += c.position.direction_to(position)
	if push != Vector2.ZERO:
		_walk(push.limit_length(1.0) * 90.0 * delta)

func _pick() -> Player:
	if is_instance_valid(_angry) and _wanted(_angry, _stats.get("leash", LEASH)):
		return _angry
	var best: Player = null
	for p: Player in raid.arena._players.values():
		if _wanted(p, _stats.get("aggro", AGGRO)) and (best == null or position.distance_squared_to(p.global_position) < position.distance_squared_to(best.global_position)):
			best = p
	return best

func _wanted(p: Player, reach: float) -> bool:
	return not p.down and not p.hidden_from(self) and position.distance_to(p.global_position) <= reach \
		and home.distance_to(p.global_position) <= _stats.get("leash", LEASH)

## Moves on walkable ground only, sliding along an edge.
func _walk(step: Vector2) -> void:
	for s: Vector2 in [step, Vector2(step.x, 0), Vector2(0, step.y)]:
		if raid.map.is_reachable(position + s):
			position += s
			return

## Every peer: the telegraph; the hit follows when it runs out.
func windup(dir: Vector2) -> void:
	if down:
		return
	_wind = _stats.windup
	_swing_dir = dir
	aim_dir = dir
	SheetFrames.face(_sprite, _dirs, dir)

func _strike() -> void:
	_sprite.play("attack")
	if kind == "archer":
		var arrow := CreepArrow.new()
		arrow.setup(global_position + _swing_dir * 24.0 + Vector2(0, 8), _swing_dir * ARROW_SPEED, _damage, false, self)
		arrow.arrow_tex = Enemy.ARROW
		arrow.radius = 7.0
		arrow.life = 1.6
		get_parent().add_child(arrow)
		return
	for p: Player in get_tree().get_nodes_in_group("players"):
		var off := p.global_position - global_position
		if not p.down and off.length() <= _stats.reach and (_stats.has("slam") or off.normalized().dot(_swing_dir) > 0.2):
			p.take_damage(_damage, global_position, false, null, "creep")

func take_damage(amount: int, from_pos: Vector2, silent := false, attacker: Node = null, cause := "", impact_power := 0.0) -> bool:
	if down or not attacker is Player:
		return false
	if attacker.owns():
		attacker.on_hit_landed(amount)
	if not silent:
		var custom := Player.has_custom_impact(cause)
		if custom:
			Player.play_custom_impact(self, cause, (global_position - from_pos).normalized(), impact_power)
		Player.hit_fx(self, amount, Player.is_local(attacker), false, false, null, cause != Player.PURIFY_IMPACT and not custom, Vector2.ZERO, not Player.is_hunfx_impact(cause))
	_number(amount)
	_sprite.modulate = Color(2.2, 1.2, 1.2)
	create_tween().tween_property(_sprite, "modulate", Color.WHITE, 0.15)
	if not multiplayer.is_server():
		return true
	_angry = attacker
	if attacker.hero and attacker.hero.kindling and not _burning:
		if burn == 0:
			_burn_tick = Player.BURN_TICK
			_burn_decay = Player.BURN_DECAY
		burn = mini(burn + 1, Player.BURN_MAX)
		_burn_by = attacker
	hp = maxi(hp - amount, 0)
	if hp == 0:
		down = true
		raid.creep_killed(self, attacker)
	else:
		raid._net_creep_hp.rpc(id, hp)
	return true

func _burn_down(delta: float) -> void:
	if burn <= 0:
		return
	_burn_tick -= delta
	if _burn_tick <= 0.0:
		_burn_tick += Player.BURN_TICK
		_burning = true
		take_damage(burn, global_position, true, _burn_by if is_instance_valid(_burn_by) else null)
		_burning = false
	_burn_decay -= delta
	if _burn_decay <= 0.0:
		_burn_decay += Player.BURN_DECAY
		burn -= 1

func _number(amount: int) -> void:
	var l := Player.world_text(str(amount), 18, 5)
	l.modulate = Color(1, 0.85, 0.3)
	l.z_index = 100
	l.position = position + Vector2(-8, -64)
	get_parent().add_child(l)
	var t := l.create_tween().set_parallel()
	t.tween_property(l, "position:y", l.position.y - 40.0, 0.5)
	t.tween_property(l, "modulate:a", 0.0, 0.3).set_delay(0.25)
	t.chain().tween_callback(l.queue_free)

## Every peer. Hidden, not freed: a spell in flight may still point at it.
func die() -> void:
	down = true
	hp = 0
	burn = 0
	_wind = 0.0
	visible = false
	collision_layer = 0
	remove_from_group("dummies")
	set_physics_process(false)
	SheetFrames.play_once(get_parent(), global_position, SheetFrames.FX + "AoE/DeathAoE/", 0, 30.0, 0.25)

## A creep's arrow flies through other creeps and names its kill.
class CreepArrow extends Projectile:
	func _on_body_entered(body: Node) -> void:
		if not body is ExtractionCreep:
			super(body)

	func _damage_body(body: Node, amount: int, from: Vector2) -> bool:
		return body is Player and body.take_damage(amount, from, false, null, "creep")
