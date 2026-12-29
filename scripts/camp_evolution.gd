extends RefCounted
## Friendslop only. Keys are the exact hand IDs, including the ult_ namespace.
const TEXT := {
	"bonk": "Third swing sends a wave",
	"slingshot": "Every 3rd shot splits in 3",
	"firecracker": "Two flanking pops",
	"boomerang": "Second returning blade",
	"hammer": "Every 2nd swing quakes",
	"frost_gun": "Every 4th bolt freezes",
	"bomb_launcher": "Pull before detonation",
	"rocket": "Impact leaves a second blast",
	"gatling": "Every 5th round pierces",
	"meteor": "Pull foes into the shower",
	"pas_vampire": "Full HP hits build a shield",
	"pas_bulwark": "Front blocks repel melee",
	"pas_static": "Third attack arcs to two",
	"pas_kindling": "4 burn stacks detonate",
	"pas_glass": "Low HP grants haste",
	"pas_trampler": "Every 3rd stomp launches",
	"pas_hellwalker": "Dash leaves a fire mine",
	"pas_tide": "Wave also strikes behind",
	"pas_devils_eye": "Kills restore a dash",
	"pas_stalk": "Ambush fires a shadow dart",
	"hook": "Twin hooks catch two foes",
	"power_shot": "Full draw fires a wide fork",
	"purification": "Clear slows + gain shield",
	"mirror_torment": "Pull foes into the mirror",
	"strike_bolt": "Aftershock pins the center",
	"storm_bolt": "Lightning forks sideways",
	"cinder_burst": "Delayed outer fire ring",
	"wildfire": "Fire spreads downrange",
	"rebound_shield": "Catch disc to gain shield",
	"ember_field": "Eruption draws foes in",
	"fan_of_knives": "Backwards fan of knives",
	"lightning_bolt": "Strike twice in one spot",
	"keel_slam": "Slam knocks foes away",
	"wild_orb": "Leave a decoy blast behind",
	"shadow_rush": "Hit restores a dash",
	"arrow_rain": "Opening volley roots foes",
	"rift_bolt": "Bolt pierces an extra foe",
	"six_seven": "Delayed second shout",
	"cluckcurse": "Hex spreads to a neighbor",
	"crosscut": "Returning blades slow",
	"scrap_ring": "Sweep pulls enemies in",
	"echo_step": "Echo at both ends",
	"stone_ridge": "Wall ends in a shockwave",
	"hush_wave": "Silence also weakens",
	"caustic_cloud": "Poison pulses heal you",
	"ult_meteor": "Crater erupts three times",
	"ult_blade_ring": "Finishes with 12 blades",
	"ult_thunderstorm": "Strikes chain to a neighbor",
	"ult_guardian_angel": "Shield after immunity",
	"ult_judgement": "Landing splits into 6 rays",
	"ult_smoke_screen": "Smoke pulses slow enemies",
	"ult_ebb_and_flow": "Crush foes pulled close",
	"ult_fault_line": "Split in both directions",
	"ult_stillwake": "Time rift implodes at end",
	"ult_starving_dark": "Black hole pulls twice",
	"ult_connection_lost": "Reset both dashes",
	"ult_assassinate": "Shot splashes nearby foes",
	"ult_focus_fire": "Extra darts track target",
	"ult_fiendform": "Pulse fire while transformed",
	"ult_whiteout": "Last pulse freezes",
	"ult_cinderheart": "Broken shell still explodes",
	"ult_power_leech": "Siphon health each pulse",
	"ult_meteor_storm": "Third meteor seals triangle",
}

const FIRE := Color("ff8849")
const ICE := Color("77e8ff")
const VOID_TINT := Color("d69cff")
const GOLD := Color("ffda6b")

static func guard(p: Player, amount: int, seconds: float) -> void:
	if not p.owns() or p.down:
		return
	p.shield_hp = maxi(p.shield_hp if p.buffed("shield") else 0, amount)
	p.buffs["shield"] = maxf(p.buffs.get("shield", 0.0), Time.get_ticks_msec() / 1000.0 + seconds)
	ImpactFx.ring(p.get_parent(), p.global_position, ICE, 46)

static func mend(p: Player, amount: int) -> void:
	if p.owns() and not p.down and p.hp < p.max_hp:
		p.heal(amount)
		if p.online:
			p._net_hp.rpc(p.hp)

static func dash(p: Player, count: int) -> void:
	if p.owns() and not p.down:
		p.dash_charges = mini(p.MAX_DASH, p.dash_charges + count)
		if p.dash_charges == p.MAX_DASH:
			p.dash_recharge = 0.0
		ImpactFx.ring(p.get_parent(), p.global_position, GOLD, 54)

static func dart(p: Player, at: Vector2, direction: Vector2, damage: int, reach: float, tint: Color, pierce := 0) -> void:
	var shot := Projectile.new().setup(at + direction * 20, direction * 840, damage, true, p)
	shot.life = reach / 840.0
	shot.radius = 9
	shot.pierce = pierce
	shot.color = tint
	shot.trail = 55
	p.get_tree().current_scene.add_child(shot)

static func fan(p: Player, at: Vector2, count: int, damage: int, reach: float, tint: Color) -> void:
	for i in count:
		dart(p, at, Vector2.RIGHT.rotated(TAU * i / count), damage, reach, tint)

# Ground cue and hit share the same radius. The optional inner hole is safe.
class Pulse extends Node2D:
	var actor: Player
	var delay: float
	var radius: float
	var hole: float
	var power: int
	var tint: Color
	var action: String
	var follows: bool
	var projection := Vector2.ONE
	var age := 0.0

	func _physics_process(delta: float) -> void:
		if not is_instance_valid(actor) or actor.down or actor.peaceful:
			queue_free()
			return
		if follows:
			global_position = actor.global_position
		age += delta
		queue_redraw()
		if age < delay:
			return
		if action == "blades":
			actor.EVO.fan(actor, global_position, 12, 6, 245, VOID_TINT)
		elif action == "shield":
			actor.EVO.guard(actor, 14, 3.0)
		else:
			for foe in Spell.foes(actor):
				var off := foe.global_position - global_position
				var dist := (off / projection).length()
				if dist > radius or dist < hole:
					continue
				if foe is Player and (foe.dodging() or foe._iframes > 0 or foe.hit_blocked(null, true) == "immune"):
					continue
				if power > 0 and not foe.take_damage(power, global_position, true, actor):
					continue
				match action:
					"pull": Spell.shove(foe, -off.normalized() * minf(460, off.length() * 5))
					"launch": Spell.shove(foe, off.normalized() * 430)
					"slow": foe.apply_slow(0.55, 0.85)
					"root":
						if foe is Player:
							foe.root(0.48)
						else:
							Spell.stun(foe, 0.48)
		if projection == Vector2.ONE:
			ImpactFx.ring(get_parent(), global_position, tint, radius)
		queue_free()

	func _draw() -> void:
		draw_set_transform(Vector2.ZERO, 0, projection)
		var k := clampf(age / delay, 0, 1)
		draw_arc(Vector2.ZERO, radius, 0, TAU, 48, Color(tint, 0.46), 2)
		if hole > 0:
			draw_arc(Vector2.ZERO, hole, 0, TAU, 48, Color(tint, 0.6), 2)
		var r := lerpf(radius, hole + 5, k) if action == "pull" else lerpf(hole + 5, radius, k)
		for i in 8:
			var a := TAU * i / 8.0 + k * 0.5
			draw_arc(Vector2.ZERO, r, a, a + 0.42, 8, Color(tint, 0.45 + k * 0.5), 3)

static func pulse(p: Player, at: Vector2, radius: float, delay: float, damage: int, color: Color, action := "", follows := false, hole := 0.0, projection := Vector2.ONE) -> void:
	var node := Pulse.new()
	node.actor = p
	node.projection = projection
	node.radius = radius
	node.hole = hole
	node.delay = delay
	node.power = damage
	node.tint = color
	node.action = action
	node.follows = follows
	p.get_parent().add_child(node)
	node.global_position = at

static func arc(p: Player, from: Vector2, avoid: Node, reach: float, damage: int) -> Node2D:
	var target: Node2D
	for foe in Spell.foes(p):
		var d := from.distance_to(foe.global_position)
		if foe != avoid and d <= reach and not Spell.solid_ahead(p, from, foe.global_position - from, d):
			target = foe
			reach = d
	if target:
		var line := Line2D.new()
		line.points = PackedVector2Array([from, from.lerp(target.global_position, 0.5) + Vector2(0,-12), target.global_position])
		line.width = 4
		line.default_color = ICE
		line.z_index = 5
		p.get_parent().add_child(line)
		var tween := line.create_tween()
		tween.tween_property(line, "modulate:a", 0.0, 0.19)
		tween.tween_callback(line.queue_free)
		target.take_damage(damage, from, true, p)
	return target

# Called from the replicated cast. No second cost, cooldown or random roll.
static func release(p: Player, id: String, dir: Vector2, pos: Vector2, power: float, lock: Node2D) -> void:
	var at := p.global_position
	var side := dir.orthogonal()
	match id:
		"power_shot":
			if power >= 0.99:
				for signum in [-1, 1]:
					dart(p, at, dir.rotated(signum * 0.19), 9, 560, GOLD, 2)
		"purification":
			p.clear_slows()
			guard(p, 10, 2.5)
		"mirror_torment":
			pulse(p, MirrorTorment.spot(at, pos), 205, 0.48, 0, VOID_TINT, "pull")
		"strike_bolt":
			pulse(p, CampBolt.spot(at, pos), 70, 0.52, 4, ICE, "root")
		"storm_bolt":
			for signum in [-1, 1]:
				pulse(p, CampBolt.spot(at, pos) + side * signum * 114, 80, 0.58, 8, ICE, "slow")
		"cinder_burst":
			pulse(p, at + (pos - at).limit_length(420), 165, 0.82, 12, FIRE, "", false, 85)
		"wildfire":
			var start := at + (pos - at).limit_length(460)
			for i in [1, 2, 3]:
				pulse(p, start + dir * 85 * i, 76, 0.6 + 0.25 * i, 6, FIRE, "slow")
		"ember_field":
			pulse(p, at + (pos - at).limit_length(460), 155, 0.48, 0, FIRE, "pull")
		"fan_of_knives":
			for direction in FanOfKnives.directions(-dir):
				dart(p, at, direction, 4, 285, Color.LIGHT_GREEN)
		"lightning_bolt":
			pulse(p, LightningBolt.spot(at, pos), 92, 0.88, 11, ICE)
		"wild_orb":
			pulse(p, at, 125, 0.64, 12, VOID_TINT, "launch")
		"arrow_rain":
			pulse(p, ArrowRain.spot(at, pos), 155, 0.41, 0, GOLD, "root")
		"ult_meteor":
			for i in 3:
				pulse(p, Meteor.spot(at, pos), 155, 1.34 + i * 0.48, 5, FIRE)
		"ult_blade_ring":
			pulse(p, at, 115, 3.45, 0, VOID_TINT, "blades", true)
		"ult_guardian_angel":
			pulse(p, at, 46, 3.02, 0, GOLD, "shield", true)
		"ult_smoke_screen":
			for i in 3:
				pulse(p, SmokeScreen.spot(at, pos), 195, 0.4 + i * 1.4, 0, VOID_TINT, "slow")
		"ult_ebb_and_flow":
			pulse(p, at, 125, 1.13, 13, ICE, "launch", true)
		"ult_starving_dark":
			for t in [0.55, 2.25]:
				pulse(p, StarvingDark.spot(at, pos), 214, t, 0, VOID_TINT, "pull")
		"ult_connection_lost":
			dash(p, 2)
		"ult_focus_fire":
			if is_instance_valid(lock):
				for angle in [-0.52, 0.52]:
					var shot := Projectile.new().setup(at, dir.rotated(angle) * 620, 6, true, p)
					shot.target = lock
					shot.life = 1.25
					shot.color = GOLD
					p.get_tree().current_scene.add_child(shot)
		"ult_fiendform":
			for i in 4:
				pulse(p, at, 118, 0.45 + i * 1.45, 5, FIRE, "", true)
