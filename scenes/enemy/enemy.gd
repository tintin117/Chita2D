class_name Enemy extends CharacterBody2D
## One script, four behaviours (grunt / archer / lancer / boss). Every attack is telegraphed (windup state).
## Network: the creep's authority (the host; offline, this peer) moves it, picks its attacks and is the only one that
## changes its health or knocks it back. Other peers show a puppet that eases to net_pos and replays the windups, so each
## player is hit on their own peer (Player.take_damage), like any other hit. The match carries the events between peers
## (DraftRounds). Casts run on every peer, so every peer calls take_damage / stun / apply_slow on its own copy.

signal died(enemy: Enemy)                                  ## authority only
signal winding(enemy: Enemy, dir: Vector2, move: String)   ## authority only: an attack was started

const UNITS := "res://assets/isometric_character/%s/%s"
const ARROW := "res://assets/isometric_projecttile/Arrows/Arrow/"
const WINDUP := {"grunt": 0.35, "archer": 0.5, "lancer": 0.7, "boss": 0.7, "charge": 0.9}   ## "charge" = the boss's
const KNOCK := 260.0        ## flinch speed from a hit
const CROWD := 80.0          ## boids: creeps closer than this push apart (separation)
const PACK := 220.0          ## boids: creeps this close steer together (alignment and cohesion)
const SEPARATION := 1.6      ## boids weights, against 1.0 for where the creep itself wants to go
const ALIGNMENT := 0.25
const COHESION := 0.15
const FLANK := 0.8           ## radians a melee creep swings wide while far off, so a pack closes from both sides
const CUT_OFF := [0.0, 0.45, 0.9]   ## seconds ahead of its prey a melee creep heads for: some tail it, some cut it off
const LUNGE := 0.7           ## share of its speed a grunt keeps while winding up, stepping into the swing
const KEEP := Vector2(260.0, 390.0)   ## an archer backs off inside the first distance, closes in beyond the second
const PRESSED := 170.0       ## closer than this an archer runs instead of shooting, unless it is cornered ...
const PATIENCE := 1.2        ## ... or has held its arrow this many seconds past its cooldown

@export_enum("grunt", "archer", "lancer", "boss") var kind := "grunt"
var hp_mult := 1.0       ## set by the spawner (scales with player count / round)
var damage_mult := 1.0   ## set by the spawner
var aggro_range := INF   ## it stands guard until a living player is this close, or somebody hits it
var wake_delay := 0.0    ## seconds after spawning before it may notice anyone
var pen_of := 0          ## the peer whose creep yard this is: it fights only them and only they hurt it; 0 = anyone

var max_hp := 40
var hp := 40
var speed := 120.0
var _base_speed := 120.0   ## before slot-machine rules
var _base_max_hp := 40
var down := false          ## dead (Spell.foes and Projectile read this off every target)
var knock := Vector2.ZERO
var aim_dir := Vector2.RIGHT   ## facing: hits from the other side are backstabs
var net_pos := Vector2.ZERO    ## puppets ease toward it
var burn := 0              ## Kindling stacks, ticked like a player's (authority)
var _burn_by: Node = null
var _burn_tick := 0.0
var _burn_decay := 0.0
var _burning := false
var _draft_rune_status := Draft.RuneStatus.new()
var _draft_tether := Draft.TetherPower.new()
var _stun_left := 0.0
var _chrono_left := 0.0
var _root_left := 0.0
var _slow := Vector2(1.0, 0.0)   ## (speed multiplier, seconds left)
var _awake := false
var bar_y := -54.0
var _state := "chase"
var _t := 0.0            ## state timer
var _cd := 1.0           ## attack cooldown
var _dir := Vector2.RIGHT ## locked attack direction
var _strafe := 1.0       ## the side it circles and flanks on
var _cut := 0.0          ## its CUT_OFF
var _hit_player := false
var _move := ""          ## boss: which attack is being wound up
var _pattern := 0
var _hit_r := 46.0
var _charge_speed := 720.0
var _sprite: AnimatedSprite2D
var _dirs: Array[SpriteFrames] = []   ## one per facing, see SheetFrames.face

func _ready() -> void:
	add_to_group("enemies")
	collision_layer = 4
	collision_mask = 1 | 4 | Player.LOW_MASK
	var unit := "7DeathKnight"
	var scale_f := 1.0
	var anims := {}
	match kind:
		"grunt":
			max_hp = 40; speed = 185.0
			anims = {"attack": [UNITS % [unit, "Melee.png"], 15, 30.0, false]}
		"archer":
			max_hp = 25; speed = 135.0
			unit = "5CamoArcher"
			anims = {"attack": [UNITS % [unit, "Attack1.png"], 15, 30.0, false]}
		"lancer", "boss":
			if kind == "boss":
				scale_f = 2.0
				max_hp = 700; speed = 95.0; bar_y = -150.0; _hit_r = 95.0; _charge_speed = 820.0
				add_to_group("boss")
			else:
				max_hp = 60; speed = 165.0; bar_y = -70.0
			unit = "8DarkLord"
			anims = {"attack": [UNITS % [unit, "Attack1.png"], 15, 20.0]}
	_base_speed = speed
	_base_max_hp = int(max_hp * hp_mult)
	max_hp = int(_base_max_hp * RuleSet.current.hp)
	hp = max_hp
	speed = _base_speed * RuleSet.current.speed
	net_pos = position
	RuleSet.current.changed.connect(_apply_rules)
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 16.0 * scale_f
	shape.shape = circle
	shape.position = Vector2(0, 14) * scale_f
	add_child(shape)
	_sprite = AnimatedSprite2D.new()
	anims["idle"] = [UNITS % [unit, "Idle.png"], 15, 12.0]
	anims["run"] = [UNITS % [unit, "Run.png"], 15, 20.0]
	_dirs = SheetFrames.build_dirs(anims)
	_sprite.sprite_frames = _dirs[1]
	_sprite.offset = Vector2(0, -16)   # feet on the collider, same as Player
	_sprite.scale = Vector2.ONE * scale_f * Player.SPRITE_SCALE
	add_child(_sprite)
	_sprite.play("idle")
	var bar := OverheadHpBar.new()
	bar.scale = Vector2.ONE * scale_f
	add_child(bar)
	_strafe = 1.0 if randf() < 0.5 else -1.0
	_cut = CUT_OFF.pick_random()
	_cd = randf_range(0.8, 1.6)

## Slot-machine rules changed: rescale speed and max HP (keeping the HP ratio).
func _apply_rules() -> void:
	if hp <= 0:
		return
	var ratio := float(hp) / max_hp
	max_hp = maxi(int(_base_max_hp * RuleSet.current.hp), 1)
	hp = maxi(ceili(max_hp * ratio), 1)
	speed = _base_speed * RuleSet.current.speed

## True on the peer that simulates this creep.
func owns() -> bool:
	return is_multiplayer_authority()

## Winding up or charging: about to hurt whoever stands along `_dir` (bots step aside).
func threatening() -> bool:
	return _state == "windup" or _state == "charge"

func _physics_process(delta: float) -> void:
	_draft_tether.tick(delta)
	if down:
		return
	_stun_left = maxf(_stun_left - delta, 0.0)
	_chrono_left = maxf(_chrono_left - delta, 0.0)
	_root_left = maxf(_root_left - delta, 0.0)
	_slow.y = maxf(_slow.y - delta, 0.0)
	if _stun_left <= 0.0:
		_t -= delta
	if owns():
		_drive(delta)
	else:
		_follow_host(delta)
	if not down:
		_animate()

## The authority's tick: think, walk, get knocked about, burn.
func _drive(delta: float) -> void:
	_tick_burn(delta)
	if pen_of != 0 and not down:
		_draft_rune_status.tick(self, delta)
	if down:
		return
	wake_delay -= delta
	knock = knock.move_toward(Vector2.ZERO, 1400.0 * delta)
	velocity = Vector2.ZERO
	if _stun_left <= 0.0:
		_cd -= delta * RuleSet.current.attack_rate * (1.0 - _draft_rune_status.siphoned_rate())
		match _state:
			"chase":
				_hunt()
			"windup":
				if kind == "grunt":
					velocity = _dir * speed * LUNGE
				if _t <= 0.0:
					_strike()
			"charge":
				velocity = _dir * _charge_speed
				if not _hit_player:
					_charge_hit()
				if _t <= 0.0 or get_slide_collision_count() > 0:
					_enter("recover", _charge_recovery())
			"recover":
				if _t <= 0.0:
					_state = "chase"
	velocity *= _slow.x if _slow.y > 0.0 else 1.0
	if _root_left > 0.0:
		velocity = Vector2.ZERO
	velocity += knock
	move_and_slide()
	net_pos = position

## A puppet: ease to where the host has it and run the attack the host announced.
func _follow_host(delta: float) -> void:
	var before := position
	if position.distance_to(net_pos) > 300.0:
		position = net_pos
		reset_physics_interpolation()
	else:
		position = position.lerp(net_pos, 1.0 - exp(-20.0 * delta))
	velocity = (position - before) / delta
	if _stun_left > 0.0:
		return
	match _state:
		"chase":
			if velocity.length() > 20.0:
				_face(velocity)
		"windup":
			if _t <= 0.0:
				_strike()
		"charge":
			if not _hit_player:
				_charge_hit()
			if _t <= 0.0:
				_enter("recover", _charge_recovery())
		"recover":
			if _t <= 0.0:
				_state = "chase"

## True for the player of another yard: there is no fight between them and this creep.
func shut_out(who: Node) -> bool:
	return pen_of != 0 and who is Player and who.peer_id != pen_of

## The living players this creep fights.
func _prey() -> Array:
	return get_tree().get_nodes_in_group("players").filter(func(p: Player) -> bool: return not p.down and not shut_out(p))

func _hunt() -> void:
	var target: Player = null
	for p: Player in _prey():
		if target == null or global_position.distance_squared_to(p.global_position) < global_position.distance_squared_to(target.global_position):
			target = p
	if target == null:
		return
	var to := target.global_position - global_position
	if not _awake:
		if wake_delay > 0.0 or to.length() > aggro_range:
			return
		_awake = true
	var dir := to.normalized()
	_face(dir)
	_chase(dir, to.length(), target.velocity)

func _chase(dir: Vector2, dist: float, prey_velocity := Vector2.ZERO) -> void:
	# a melee creep heads where its prey is going (see CUT_OFF), swings to its own side while far off and comes
	# straight in when close
	var close_in := clampf((dist - 100.0) / 250.0, 0.0, 1.0)
	var wide := (dir * dist + prey_velocity * _cut * close_in).normalized().rotated(_strafe * FLANK * close_in)
	match kind:
		"grunt":
			velocity = _flock(wide) * speed
			if dist < 85.0 and _cd <= 0.0:
				_attack(dir)
		"archer":
			var want := dir
			var cornered := false
			if dist < KEEP.x:
				want = _way_out(-dir)
				cornered = want == Vector2.ZERO
			elif dist < KEEP.y:
				if test_move(global_transform, dir.orthogonal() * _strafe * 40.0):
					_strafe = -_strafe
				want = dir.orthogonal() * _strafe * 0.5
			velocity = _flock(want) * speed
			if dist < 520.0 and _cd <= 0.0 and (dist > PRESSED or cornered or _cd < -PATIENCE):
				_attack(dir)
		"lancer":
			velocity = _flock(wide) * speed
			if dist < 340.0 and _cd <= 0.0:
				_attack(dir)
		"boss":
			velocity = dir * speed
			if _cd <= 0.0:
				_pattern += 1
				var moves := ["charge", "ring"] if pen_of != 0 else ["charge", "ring", "summon"]
				_attack(dir, moves[(_pattern - 1) % moves.size()])

## Boids: `want` (where this creep itself is going), pushed off creeps it crowds and pulled along with its pack.
# ponytail: every creep looks at every creep (dozens at most); a spatial grid if waves reach hundreds.
func _flock(want: Vector2) -> Vector2:
	var apart := Vector2.ZERO
	var heading := Vector2.ZERO
	var middle := Vector2.ZERO
	var near := 0
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		var off := global_position - e.global_position
		var d := off.length()
		if e == self or d > PACK:
			continue
		near += 1
		heading += e.velocity.normalized()
		middle -= off
		if d < CROWD:
			apart += (off / d if d > 0.01 else Vector2.RIGHT * _strafe) * (1.0 - d / CROWD)
	var steer := want + apart * SEPARATION
	if near > 0:
		steer += heading / near * ALIGNMENT + (middle / near).limit_length(PACK) / PACK * COHESION
	return steer.limit_length(1.0)

## The open way nearest to `away`: straight back, else along or round whatever is behind. ZERO when cornered.
func _way_out(away: Vector2) -> Vector2:
	for turn: float in [0.0, 0.8, -0.8, 1.6, -1.6, 2.3, -2.3]:
		var d := away.rotated(turn * _strafe)
		if not test_move(global_transform, d * 80.0):
			if turn < 0.0:
				_strafe = -_strafe   # keep to the side that worked, or it dithers in a corner
			return d
	return Vector2.ZERO

func _attack(dir: Vector2, move := "") -> void:
	windup(dir, move)
	winding.emit(self, dir, move)

## Starts the telegraph: from _chase on the authority, from the host's message on every other peer.
func windup(dir: Vector2, move := "") -> void:
	_dir = dir
	_move = move
	_face(dir)
	_enter("windup", WINDUP["charge" if move == "charge" else kind])
	_sprite.modulate = Color(1.6, 0.8, 0.8)
	queue_redraw()

func _face(dir: Vector2) -> void:
	aim_dir = dir.normalized()
	SheetFrames.face(_sprite, _dirs, dir)

func _enter(state: String, time: float) -> void:
	_state = state
	_t = time
	queue_redraw()

func _enraged() -> bool:
	return kind == "boss" and hp * 2 < max_hp

func _hurt(p: Player, amount: int) -> void:
	p.take_damage(maxi(roundi(amount * damage_mult * _draft_tether.multiplier()), 1), global_position, false, self)

func draft_tether_power(power: float, seconds: float, source: Node) -> void:
	_draft_tether.set_power(power, seconds, source)

func _strike() -> void:
	_sprite.modulate = Color.WHITE
	_sprite.play("attack")
	SheetFrames.face(_sprite, _dirs, _dir)
	match kind:
		"grunt":
			for p: Player in _prey():
				var off := p.global_position - global_position
				if not p.phased() and off.length() < 95.0 and off.normalized().dot(_dir) > 0.2:
					_hurt(p, 12)
			_cd = 1.2
			_enter("recover", 0.6)
		"archer":
			_fire_arrow(_dir, 380.0, 8)
			_cd = 1.7
			_enter("recover", 0.7)
		"lancer":
			_start_charge(2.2)
		"boss":
			var rage := _enraged()
			_cd = 0.9 if rage else 1.5
			match _move:
				"charge":
					_start_charge(_cd)
				"ring":
					var n := 24 if rage else 14
					for i in n:   # the offset comes from the windup's direction, so every peer fires the same ring
						_fire_arrow(_dir.rotated(TAU * i / n), 300.0, 10)
					_enter("recover", 1.25 if pen_of != 0 else 0.8)
				"summon":
					# The local PvE boss summons. Personal Draft bosses alternate charge and ring.
					for i in 2:
						var g := Enemy.new()
						g.kind = "grunt"
						g.hp_mult = hp_mult
						g.position = global_position + Vector2.from_angle(randf() * TAU) * 150.0
						get_parent().add_child(g)
						SheetFrames.play_once(get_parent(), g.position, SheetFrames.FX + "AoE/DeathAoE/", 0, 30.0, 0.25)
					_enter("recover", 1.1)

## A missed yard boss charge leaves time to close distance and punish in melee.
func _charge_recovery() -> float:
	return 1.45 if kind == "boss" and pen_of != 0 else 0.9

func _start_charge(next_cd: float) -> void:
	_hit_player = false
	_cd = next_cd
	_enter("charge", 0.55 if kind == "boss" else 0.45)

func _fire_arrow(dir: Vector2, spd: float, dmg: int) -> void:
	var arrow := Projectile.new().setup(global_position + dir * 24.0 + Vector2(0, 8), dir * spd,
		maxi(roundi(dmg * damage_mult * _draft_tether.multiplier()), 1), false, self)
	arrow.arrow_tex = ARROW
	arrow.radius = 7.0
	arrow.life = 2.5
	get_parent().add_child(arrow)

func _charge_hit() -> void:
	for p: Player in _prey():
		if not p.phased() and p.global_position.distance_to(global_position) < _hit_r:
			_hurt(p, 22 if kind == "boss" else 16)
			_hit_player = true

func _animate() -> void:
	if _sprite.animation == "attack" and _sprite.is_playing() and _state != "chase":
		return
	var anim := "run" if velocity.length() > 20.0 else "idle"
	if _sprite.animation != anim:
		_sprite.play(anim)

func _draw() -> void:
	if _state == "windup" and (kind == "lancer" or (kind == "boss" and _move == "charge")):
		var w := 16.0 if kind == "boss" else 8.0
		draw_line(Vector2(0, 14), Vector2(0, 14) + _dir * 520.0, Color(1, 0.2, 0.2, 0.45), w)

## silent = rapid multi-hit sources (Blade Storm, Arrow Barrage): no flinch knockback or impact effects.
## Returns true when the hit landed (on a puppet: when it looks like it did), as Player.take_damage does.
func take_damage(amount: int, from_pos: Vector2, silent := false, attacker: Node = null, cause := "", impact_power := 0.0, cast_hit := {}) -> bool:
	if down or hp <= 0 or shut_out(attacker):
		return false
	var by := attacker as Player
	var poison_tick := Draft.is_status_damage(cause)
	var critical := false
	var authoritative := owns()
	var draft := by != null and by.draft_active
	var confirm_draft_hit: bool = draft and not silent and amount > 0 and cast_hit.get("slot", 2) < 2
	if authoritative:
		amount += Spell.draft_bonus(cast_hit, self)
		if confirm_draft_hit:
			amount = maxi(roundi(amount * by.draft_outgoing_multiplier()), 1)
	if by != null and not draft and by.owns() and not poison_tick:
		by.on_hit_landed(amount)
	if not silent:
		var custom := Player.has_custom_impact(cause)
		if custom:
			Player.play_custom_impact(self, cause, (global_position - from_pos).normalized(), impact_power)
		Player.hit_fx(self, amount, Player.is_local(attacker), false, false, attacker, not custom and cause != Player.PURIFY_IMPACT)
	if _state != "windup":
		_sprite.modulate = Color(2, 2, 2)
		create_tween().tween_property(_sprite, "modulate", Color.WHITE, 0.12)
	if not authoritative:
		return true   # the host's copy of the same hit is the one that counts; its health comes back with sync_state
	amount = roundi(amount * RuleSet.current.damage)
	if confirm_draft_hit:
		var dealt := mini(hp, amount)
		if by.owns():
			by.on_hit_landed(dealt)
		else:
			_net_draft_hit_credit.rpc_id(by.peer_id, by.peer_id, dealt, false)
	_awake = true
	hp = maxi(hp - amount, 0)
	var statuses := 0
	if confirm_draft_hit and amount > 0 and hp > 0:
		statuses = by.apply_rune_hit(self, _draft_rune_status)
		if statuses != 0:
			if multiplayer.has_multiplayer_peer():
				_net_rune_status_hit.rpc(statuses)
			else:
				_net_rune_status_hit(statuses)
	if hp > 0 and by and by.hero and by.hero.kindling and not _burning and not poison_tick:
		if not (statuses & Draft.RuneEffect.BURN):
			add_burn(1, by)
	if not silent and _state != "charge" and kind != "boss":
		knock = (global_position - from_pos).normalized() * KNOCK
	_spawn_number(amount, critical)
	if hp <= 0:
		died.emit(self)
		die()
	return true

@rpc("authority", "call_local", "reliable")
func _net_rune_status_hit(statuses: int) -> void:
	if statuses & Draft.RuneEffect.STUN:
		stun(0.4)
	for flag: int in Draft.RUNE_HIT_LABELS:
		if statuses & flag:
			_spawn_combat_text(Draft.RUNE_HIT_LABELS[flag], Draft.RUNE_HIT_COLORS[flag])

@rpc("authority", "call_remote", "reliable")
func _net_draft_hit_credit(peer: int, amount: int, critical: bool) -> void:
	Player.credit_draft_hit(get_tree(), peer, amount, get_path())
	if critical:
		var cue := Player.world_text("CRIT!", 20, 5)
		cue.modulate = Color("#ffca62")
		cue.position = Vector2(0, bar_y - 22.0)
		cue.z_index = 100
		add_child(cue)
		var fade := cue.create_tween()
		fade.tween_property(cue, "modulate:a", 0.0, 0.6)
		fade.tween_callback(cue.queue_free)

## A puppet's news from the host.
func sync_state(pos: Vector2, value: int) -> void:
	net_pos = pos
	if value < hp:
		_spawn_number(hp - value)
	hp = value

## Gone from the game, with its burst. Safe to call twice.
func die() -> void:
	if down:
		return
	down = true
	hp = 0
	remove_from_group("enemies")
	remove_from_group("boss")
	var big := 2.5 if kind == "boss" else 1.0
	SheetFrames.play_once(get_parent(), global_position, SheetFrames.FX + "AoE/DeathAoE/", 0, 30.0, 0.25 * big)
	queue_free()

func add_burn(stacks: int, source: Node) -> void:
	if down:
		return
	if burn == 0:
		_burn_tick = Player.BURN_TICK
		_burn_decay = Player.BURN_DECAY
	burn = mini(burn + stacks, Player.BURN_MAX)
	_burn_by = source

func _tick_burn(delta: float) -> void:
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

# --- holds and slows (spells call these on every peer, only for a hit that landed)

## Stunned: no moving or attacking, and a windup or charge is broken off.
func stun(secs: float) -> void:
	_stun_left = maxf(_stun_left, secs)
	if threatening():
		_sprite.modulate = Color.WHITE
		_enter("recover", 0.2)

## Frozen: rooted, it can still swing.
func freeze(secs: float) -> void:
	_root_left = maxf(_root_left, secs)

func chrono_hold(secs: float, _label := "TIME STOP") -> void:
	_chrono_left = maxf(_chrono_left, secs)
	stun(secs)

func time_stopped() -> bool:
	return _chrono_left > 0.0

func apply_slow(mult: float, secs: float) -> void:
	if _slow.y <= 0.0 or mult <= _slow.x:
		_slow = Vector2(mult, secs)

func hidden_from(_viewer: Node2D) -> bool:
	return false

func _spawn_number(amount: int, critical := false) -> void:
	_spawn_combat_text("%d CRIT!" % amount if critical else str(amount), Color("#ffca62") if critical else Color.WHITE)

func _spawn_combat_text(message: String, color: Color) -> void:
	var l := Label.new()
	l.text = message
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	l.position = global_position + Vector2(-8, bar_y - 6.0)
	l.z_index = 100
	get_parent().add_child(l)
	var t := l.create_tween().set_parallel(true)
	t.tween_property(l, "position:y", l.position.y - 40.0, 0.5)
	t.tween_property(l, "modulate:a", 0.0, 0.3).set_delay(0.25)
	t.chain().tween_callback(l.queue_free)
