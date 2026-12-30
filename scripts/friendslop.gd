class_name Friendslop extends Node2D
## One shared arena. Host owns camps, offers, boss loot and the survival clock.
const BOSS := 4
const OFFSETS := [Vector2.UP * 390, Vector2.DOWN * 390, Vector2.LEFT * 630, Vector2.RIGHT * 630, Vector2.ZERO]
# Four Quarters has a wide, short playfield. Leave a clear run into each camp.
const QUARTER_CAMPS := [Vector2(0,-304), Vector2(0,304), Vector2(-720,0), Vector2(720,0), Vector2.ZERO]
const QUARTER_STARTS := [Vector2(-1040,0), Vector2(1040,0), Vector2(-256,-496), Vector2(256,496),
	Vector2(-400,0), Vector2(400,0), Vector2(256,-496), Vector2(-256,496)]
const CLOSE := 150.0
const FINAL := 165.0
# Final life starts everyone at half health or better. A death while the ring closes returns at half.
const FINAL_HP := 0.5
# A KO before final life refunds part of the duel. Below the ~70% a winner loses, so streaks still wear down.
const KO_HEAL := 0.35
# A final-life KO pays a smaller heal, so the ring is not the only way to win.
const FINAL_KO_HEAL := 0.15
# A camp reward needs this share of the group's HP in damage. One hit still counts on early camps.
const CREDIT_SHARE := 0.15
# Final life: every KO before the ring becomes this much shield, up to the cap. Fighting early pays off late.
const KO_SHIELD := 4
const KO_SHIELD_MAX := 40
# A cleared camp drops one reward orb. Whoever dealt the most damage has it alone this long, then anyone can grab it.
const ORB_PRIORITY := 1.5
const ORB_REACH := 55.0
const BOSS_TIME := 75.0
# Boss Bonker's crown: the top damage dealer wears it, a KO steals it. In final life it adds a shield and ring immunity.
const CROWN_SHIELD := 40
const CROWN_SAFE := 10.0
# Two ways to play: creeps build your kit, players build your score. The highest score wins.
const KO_SCORE := 3
const BOUNTY_SCORE := 2
const CROWN_SCORE := 3
const SURVIVE_SCORE := 5
const GOLD := Color("ffcd52")
const BLUE := Color("75e5ff")
const DANGER := Color("ff604f")
const WEAPONS := ["slingshot", "firecracker", "boomerang", "hammer", "frost_gun", "bomb_launcher", "rocket", "gatling", "meteor"]
# Permanent weapons have a separate damage / interval budget from Draft purchases.
const WEAPON_STATS := {
	"hammer": [19, 0.8], "meteor": [14, 2.7], "gatling": [5, 0.28],
	"rocket": [23, 1.75], "frost_gun": [6, 0.4], "slingshot": [8, 0.4],
	"boomerang": [12, 1.1], "firecracker": [18, 1.15], "bomb_launcher": [24, 1.6],
}
const PASSIVES := ["pas_vampire", "pas_bulwark", "pas_static", "pas_kindling", "pas_glass",
	"pas_trampler", "pas_hellwalker", "pas_tide", "pas_devils_eye", "pas_stalk"]
const ULTS := ["ult_meteor", "ult_blade_ring", "ult_thunderstorm", "ult_guardian_angel",
	"ult_judgement", "ult_smoke_screen", "ult_ebb_and_flow", "ult_fault_line", "ult_stillwake",
	"ult_starving_dark", "ult_connection_lost", "ult_assassinate", "ult_focus_fire", "ult_fiendform",
	"ult_whiteout", "ult_cinderheart", "ult_power_leech", "ult_meteor_storm"]
const MOVES := ["power_shot", "purification", "mirror_torment", "strike_bolt", "storm_bolt", "cinder_burst", "wildfire"] + Draft.SKILLS + ["six_seven", "cluckcurse", "crosscut", "scrap_ring", "echo_step",
	"stone_ridge", "hush_wave", "caustic_cloud"]
const SKILL_ROLES := {
	"hook": "Pull", "rebound_shield": "Ricochet", "ember_field": "Zone", "fan_of_knives": "Spread",
	"lightning_bolt": "Strike", "keel_slam": "Weaken", "wild_orb": "Blink", "shadow_rush": "Dash",
	"arrow_rain": "Zone", "rift_bolt": "Stun", "strike_bolt": "Burst", "storm_bolt": "Wide strike",
	"cinder_burst": "Burst", "wildfire": "Wide zone", "power_shot": "Charged shot", "purification": "Sustain",
	"mirror_torment": "Curse",
}
const HINT := {
	"slingshot": "Quick shots", "firecracker": "Lob a blast", "hammer": "Heavy swing",
	"frost_gun": "Slow foes", "boomerang": "Hits twice", "bomb_launcher": "Area damage",
	"pas_vampire": "Heal on hit", "pas_bulwark": "Front armor", "pas_static": "Bonus hit",
	"pas_kindling": "Burn on hit", "meteor": "Bombard area", "rocket": "Splash hit", "gatling": "Rapid fire",
	"pas_glass": "Risk for power", "pas_trampler": "Stomp", "pas_hellwalker": "Fire trail",
	"pas_tide": "Bonus wave", "pas_devils_eye": "Kill shield", "pas_stalk": "Fade away",
	"ult_meteor": "Sky strike", "ult_blade_ring": "Orbit blades", "ult_thunderstorm": "Lightning",
	"ult_guardian_angel": "Protection", "ult_judgement": "Leap slam", "ult_smoke_screen": "Hide in fog",
	"ult_ebb_and_flow": "Pull nearby", "ult_fault_line": "Ground slam", "ult_stillwake": "Stop time",
	"ult_starving_dark": "Dark zone", "ult_connection_lost": "Freeze foes", "ult_assassinate": "Execute",
	"ult_focus_fire": "Auto fire", "ult_fiendform": "Power up", "ult_whiteout": "Ice pulses",
	"ult_cinderheart": "Shield burst", "ult_power_leech": "Steal power", "ult_meteor_storm": "Twin impact",
	"six_seven": "Blink stun", "cluckcurse": "Hex", "crosscut": "Twin blades",
	"scrap_ring": "Sweep", "echo_step": "Decoy", "stone_ridge": "Wall", "hush_wave": "Silence",
	"caustic_cloud": "Toxic aura"
}
# Only the host queues future rewards. Roll them when the previous decision is settled.
var backlog := {}
var starter_earned := {}
var last_options := {}
var arena: Node2D
var camera: GameCamera
var center: Vector2
var points: Array[Vector2] = []
var creeps := {}
var contributors := {}
var dealt := {}
# Reward orbs on the ground: id -> [position, camp, priority peer, open to all at (elapsed)].
var orbs := {}
# Who wears the boss crown (0 = nobody). Synced by _crown.
var crown := 0
# Bounty points on top of KOs, synced by _bonus.
var bonus := {}
# Host, at the end: peer -> final score, for the match log.
var final_scores := {}
# One deck for the lobby. An item someone equips never comes back, and each slot has a few level cards to share.
var spent := {}
var level_cards := [0, 0, 0, 0]
# Meteor Shower: the arena's event clock wraps when a strike is due.
var last_clock := INF
var need := {}
var due := [0.0, 0.0, 0.0, 0.0, BOSS_TIME]
var serial := 0
var sync_in := 0.0
var damage_in := 0.0
var final := false
var elapsed := 0.0
var radius := ring_size(0)
var hammer_pos := Vector2.INF
var hammer_uses := 0
var grace := 0.0
var offers := {}
var tray := HBoxContainer.new()
var buttons: Array[Choice] = []
var pad := false
var skip_emote_until := 0

class Choice extends Button:
	const T := preload("res://scripts/ui/chita_theme.gd")
	var title := ""
	var hint := ""
	var hotkey := ""
	var slot := ""
	var accent := Color.WHITE
	var evolution := false

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		flat = true
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func _draw() -> void:
		var hover := is_hovered()
		var bg := T.SEA if hover else T.DEEP
		draw_rect(Rect2(Vector2.ZERO, size), bg)
		draw_rect(Rect2(Vector2.ZERO, size), T.GOLD_HI if hover else T.INK, false, 2)
		draw_rect(Rect2(2, 2, 4, size.y - 4), accent)
		if evolution:
			draw_rect(Rect2(Vector2.ZERO, size), T.GOLD_HI, false, 2)
			draw_string(T.TEXT_700, Vector2(size.x - 42, 26), "LV 3", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, T.GOLD_HI)
		draw_rect(Rect2(13, 10, 23, 22), accent)
		draw_string(T.TEXT_700, Vector2(13,27), hotkey, HORIZONTAL_ALIGNMENT_CENTER, 23, 17, T.INK)
		var title_width := size.x - (89 if evolution else 49)
		var font_size := 18
		while font_size > 13 and T.TEXT_700.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > title_width:
			font_size -= 1
		draw_string(T.TEXT_700, Vector2(43,27), title, HORIZONTAL_ALIGNMENT_LEFT, title_width, font_size, T.CREAM)
		draw_string(T.TEXT_600, Vector2(13,51), slot, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, accent)
		var left := 13 + T.TEXT_600.get_string_size(slot, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var hint_size := 15
		while hint_size > 12 and T.TEXT_500.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, hint_size).x > size.x-left-6:
			hint_size -= 1
		draw_string(T.TEXT_500, Vector2(left,51), hint, HORIZONTAL_ALIGNMENT_LEFT, size.x-left-6, hint_size, T.CREAM)

var waiting := false
var announced := false
# The lobby's item set for this session. Empty means every item.
var session := {}
# Host only. Picks and KOs for the match log, and the final-life knockout order.
const LOG := "user://friendslop_matches.jsonl"
var record := []
var fallen: Array[int] = []

# One seeded set per lobby session, so friends can learn it and counter each other on a rematch.
# Each slot keeps a three-card hand after every rival has equipped. A larger lobby extends the same set.
static func session_pool(session_seed: int, players: int) -> Dictionary:
	var allowed := {}
	if session_seed == 0:
		return allowed
	var rng := RandomNumberGenerator.new()
	rng.seed = session_seed
	var pools := [WEAPONS, PASSIVES, ULTS, MOVES]
	for index in pools.size():
		var order: Array = pools[index].duplicate()
		order.erase("hook")
		for i in range(order.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var held: String = order[i]
			order[i] = order[j]
			order[j] = held
		for item: String in order.slice(0, players + (2 if index < 2 else 3)):
			allowed[item] = true
	allowed["hook"] = true
	return allowed

static func level_cards_for(players: int) -> int:
	return players + 1

static func item_name(item: String) -> String:
	if item == "bonk":
		return "Bonk"
	if FsWeapon.DEFS.has(item):
		return FsWeapon.DEFS[item].name
	if item in ULTS or item in MOVES:
		return make_spell(item.trim_prefix("ult_")).display_name
	return str(PvpPickup.LABELS.get(item, item)).capitalize()

static func names(items: Array) -> String:
	var out := PackedStringArray()
	for item: String in items:
		if item != "":
			out.append(item_name(item))
	return ", ".join(out)

static func kit_text(p: Player) -> String:
	return names(p.camp_kit)

static func pool_text(session_seed: int, players: int) -> String:
	var allowed := session_pool(session_seed, players)
	if allowed.is_empty():
		return ""
	var lines := PackedStringArray(["This session's items"])
	for row: Array in [["Weapons", WEAPONS], ["RMB", MOVES], ["Passives", PASSIVES], ["Ultimates", ULTS]]:
		lines.append("%s: %s" % [row[0], names(row[1].filter(func(item: String) -> bool: return allowed.has(item) and item != "hook"))])
	lines.append("Level cards: %d per slot, shared by everyone. A taken item never comes back" % level_cards_for(players))
	return "\n".join(lines)

func note(kind: String, a: int, b: Variant, options: Array = []) -> void:
	record.append([kind, snappedf(elapsed, 0.1), a, b, options])

# Whoever fell first in final life opens the next match with a weapon choice.
func last_place() -> int:
	return fallen[0] if not fallen.is_empty() else 0

func log_match(winner: int) -> void:
	var players := []
	for p: Player in arena._players.values():
		players.append({"id": p.peer_id, "name": p.display_name, "bot": p.ai != null, "kit": p.camp_kit.duplicate(),
			"levels": p.camp_levels.duplicate(), "kills": int(arena._kills.get(p.peer_id, 0)),
			"deaths": int(arena._deaths.get(p.peer_id, 0)), "score": int(final_scores.get(p.peer_id, 0)), "won": p.peer_id == winner})
	var line := JSON.stringify({"at": Time.get_datetime_string_from_system(), "seed": int(Net.settings.get("pool_seed", 0)),
		"arena": Net.arena, "event": MatchEvent.current, "crown": crown, "speed": Engine.time_scale, "length": snappedf(elapsed, 0.1), "winner": winner,
		"first_pick": int(Net.settings.get("fs_first_pick", 0)), "first_out": last_place(), "players": players, "events": record})
	var file := FileAccess.open(LOG, FileAccess.READ_WRITE) if FileAccess.file_exists(LOG) else FileAccess.open(LOG, FileAccess.WRITE)
	if file:
		file.seek_end()
		file.store_line(line)

func setup(ui: CanvasLayer, cam: GameCamera) -> void:
	camera = cam
	session = session_pool(int(Net.settings.get("pool_seed", 0)), Net.roster.size())
	for slot in 4:
		level_cards[slot] = level_cards_for(Net.roster.size())
	center = open_near(arena._map, arena._map.spawn_point)
	for offset: Vector2 in (QUARTER_CAMPS if Net.arena == 0 else OFFSETS):
		points.append(open_near(arena._map, center + offset))
	z_index = 15
	ui.add_child(tray)
	tray.theme = ArenaUi.THEME
	tray.set_anchors_preset(Control.PRESET_CENTER_TOP)
	tray.grow_horizontal = Control.GROW_DIRECTION_BOTH
	tray.offset_top = 144
	tray.visible = false
	tray.add_theme_constant_override("separation", 5)
	for i in 4:
		var b := Choice.new()
		b.pressed.connect(choose.bind(i))
		b.custom_minimum_size = Vector2(218 if i < 3 else 107, 62)
		tray.add_child(b)
		buttons.append(b)

static func open_near(map: WorldMap, desired: Vector2) -> Vector2:
	for ring in 14:
		for i in maxi(1, ring * 8):
			var point := desired + Vector2.RIGHT.rotated(TAU * i / maxi(1, ring * 8)) * ring * 32
			if map.is_reachable(point) and not map.off_ground(point) and (map.nav == null or map.nav_open(map.nav_cell(point))):
				return point
	return map.spawn_point

static func opening(map: WorldMap, seat: int) -> Vector2:
	return open_near(map, map.spawn_point + QUARTER_STARTS[seat % QUARTER_STARTS.size()])

func start() -> void:
	if multiplayer.is_server():
		# Every Friendslop match rolls a real event, shown on the FIGHT card. The rules live in MatchEvent.
		arena._net_event.rpc(MatchEvent.ORDER.slice(1).pick_random())
		for i in BOSS:
			_spawn.rpc(i, next_id(), wave(elapsed))
		var first := int(Net.settings.get("fs_first_pick", 0))
		if arena._players.has(first):
			starter_earned[first] = true
			offer(first, WEAPONS)
			_notice.rpc("%s drafts first" % arena._name_of(first))

func next_id() -> int:
	serial += 1
	return serial

func status() -> String:
	var me := Net.local_id()
	if arena._players.has(me):
		return "%s  •  Score %d" % [phase_text(), score(me, final and not arena._players[me].down)]
	return phase_text()

func score(peer: int, alive := false) -> int:
	return KO_SCORE * int(arena._kills.get(peer, 0)) + int(bonus.get(peer, 0)) + (CROWN_SCORE if peer == crown else 0) + (SURVIVE_SCORE if alive else 0)

func phase_text() -> String:
	if final:
		return "Final life"
	if closing():
		return "Last life in %ds" % ceili(FINAL - elapsed)
	if elapsed < BOSS_TIME:
		return "Boss in %ds" % ceili(BOSS_TIME - elapsed)
	return "Ring in %ds" % ceili(CLOSE - elapsed)

func closing() -> bool:
	return elapsed >= CLOSE

static func ring_size(seconds: float) -> float:
	if seconds < FINAL:
		return lerpf(1180, 580, clampf((seconds - CLOSE) / (FINAL - CLOSE), 0, 1))
	return lerpf(580, 0, clampf((seconds - FINAL) / 60.0, 0, 1))

func safe_spawn(id: int, reserved: Array = []) -> Vector2:
	var candidates: Array[Vector2] = []
	if closing():
		for i in 16:
			var target := center + Vector2.RIGHT.rotated(TAU * i / 16) * minf(radius - 135, 535)
			var spot := open_near(arena._map, target)
			if spot.distance_to(center) < radius - 80:
				candidates.append(spot)
	elif Net.arena == 0:
		for seat in QUARTER_STARTS.size():
			candidates.append(opening(arena._map, seat))
	else:
		candidates.assign(arena._map.spawn_points)
	var best := center
	var score := -INF
	for pos in candidates:
		var clearance := 2000.0
		for taken: Vector2 in reserved:
			clearance = minf(clearance, pos.distance_to(taken))
		for other: Player in arena._players.values():
			if other.peer_id != id and not other.down:
				clearance = minf(clearance, pos.distance_to(other.position))
		for e: Enemy in creeps.values():
			if pos.distance_to(e.position) < e.aggro_range:
				clearance -= 1200
		if clearance > score:
			score = clearance
			best = pos
	return best

func retreat(p: Player) -> bool:
	return closing() and p.position.distance_to(center) > maxf(radius - 110, 10)

func wants_hammer(p: Player) -> bool:
	return loot_target(p).is_finite()

# The nearest Golden Bonk or reward orb a bot can reach in time. Orbs held for someone else wait until they open.
func loot_target(p: Player) -> Vector2:
	var spots: Array[Vector2] = []
	if hammer_pos.is_finite():
		spots.append(hammer_pos)
	for orb: Array in orbs.values():
		if orb[2] == p.peer_id or elapsed >= orb[3] - 0.5:
			spots.append(orb[0])
	var best := Vector2.INF
	for spot in spots:
		if p.position.distance_to(spot) < minf(420, p.position.distance_to(best)) and (not closing() or center.distance_to(spot) < radius - 80):
			best = spot
	return best

func hunt(p: Player) -> bool:
	if closing() or creeps.is_empty() or p.hp < 35 or wants_hammer(p):
		return false
	var building := p.hero.ult_skill == "" or p.hero.passive_name == ""
	for e: Enemy in creeps.values():
		var reach := 520 if e.kind == "boss" else (640 if building else 245)
		if p.position.distance_to(e.position) < reach:
			return true
	return false

func tick(delta: float) -> void:
	elapsed = arena._cfg.time_limit - arena._time_left
	radius = ring_size(elapsed)
	queue_redraw()
	var me: Player = arena._players.get(Net.local_id())
	if me:
		var pending: bool = not offers.get(me.peer_id, []).is_empty()
		me.choosing_loot = pending or Engine.get_physics_frames() < skip_emote_until
		tray.visible = pending and not arena._match_menu.visible and not Input.is_physical_key_pressed(KEY_TAB)
		me.pointer_on_ui = tray.visible and tray.get_global_rect().has_point(tray.get_global_mouse_position())
	if final and me and me.down:
		for p: Player in arena._players.values():
			if not p.down:
				camera.target = p
				break
	for p: Player in arena._players.values():
		p.respawn_hp = FINAL_HP if closing() else 1.0
	if not multiplayer.is_server():
		return
	if closing() and not announced:
		announced = true
		for i in points.size():
			_remove.rpc(i, INF)
		_notice.rpc("Ring closing • Final life in %ds" % int(FINAL - CLOSE))
	if elapsed >= FINAL and not final:
		# The host resolves simultaneous deaths once, including spacing between revivals.
		var revivals := {}
		var shields := {}
		for p: Player in arena._players.values():
			if p.down:
				revivals[p.peer_id] = safe_spawn(p.peer_id, revivals.values())
			shields[p.peer_id] = mini(KO_SHIELD * int(arena._kills.get(p.peer_id, 0)), KO_SHIELD_MAX) + (CROWN_SHIELD if p.peer_id == crown else 0)
		_final.rpc(revivals, shields)
	if closing():
		damage_in -= delta
		if damage_in <= 0:
			damage_in = 1.0
			_burn.rpc(radius)
	if MatchEvent.is_on(MatchEvent.METEOR):
		# The arena counts down the HUD's meteor clock and wraps it when a strike is due. Strikes stay inside the ring.
		var clock: float = arena._event_clock
		if clock > last_clock:
			var spot := center + Vector2.RIGHT.rotated(randf() * TAU) * randf() * minf(radius, 900.0) * 0.8
			arena._net_meteor.rpc(open_near(arena._map, spot))
		last_clock = clock
	if final:
		var living: Array[Player] = []
		for p: Player in arena._players.values():
			if not p.down:
				living.append(p)
		if living.size() <= 1 or arena._time_left <= 0:
			# Highest score wins: KOs, bounties and the Crown, plus a bonus for still standing. Kills, then HP, break ties.
			var key := func(p: Player) -> Array:
				var alive := p in living
				return [score(p.peer_id, alive), int(arena._kills.get(p.peer_id, 0)), p.hp if alive else 0]
			var order: Array = arena._players.values()
			order.sort_custom(func(a: Player, b: Player) -> bool:
				var ka: Array = key.call(a)
				var kb: Array = key.call(b)
				for n in 3:
					if ka[n] != kb[n]:
						return ka[n] > kb[n]
				return false)
			for p: Player in order:
				final_scores[p.peer_id] = key.call(p)[0]
			var winner: int = order[0].peer_id if order.size() else 0
			if order.size() > 1 and key.call(order[0]) == key.call(order[1]):
				winner = 0
			arena._end.rpc(winner, -1)
			return
	elif not closing():
		for i in due.size():
			if not creeps.has(i) and elapsed >= due[i]:
				_spawn.rpc(i, next_id(), wave(elapsed))
	if not final:
		for id: int in orbs.keys():
			var orb: Array = orbs[id]
			for p: Player in arena._players.values():
				if not p.down and p.position.distance_to(orb[0]) <= ORB_REACH and (p.peer_id == orb[2] or elapsed >= orb[3]):
					collect(id, p.peer_id)
					break
	grace -= delta
	if hammer_pos.is_finite() and grace <= 0:
		for p: Player in arena._players.values():
			if not p.down and p.position.distance_to(hammer_pos) <= 55:
				_grab.rpc(p.peer_id)
				break
	sync_in -= delta
	if sync_in <= 0:
		sync_in = 0.1
		var states := {}
		for i: int in creeps:
			var e: Enemy = creeps[i]
			states[i] = [e.name, e.position, e.hp]
		_sync.rpc(arena._time_left, states)

@rpc("authority", "call_local", "reliable")
func _final(revivals: Dictionary, shields: Dictionary = {}) -> void:
	final = true
	orbs.clear()
	offers.clear()
	backlog.clear()
	tray.hide()
	arena._say("FINAL LIFE • No respawns", 2.0)
	for p: Player in arena._players.values():
		p.no_respawn = true
		p.choosing_loot = false
		p.pointer_on_ui = false
		# A death just before the cutoff must still get its last respawn.
		if revivals.has(p.peer_id):
			p._net_respawn(revivals[p.peer_id], FINAL_HP)
		elif p.owns() and not p.down and p.hp < int(p.max_hp * FINAL_HP):
			p.heal(int(p.max_hp * FINAL_HP) - p.hp)
			p._net_hp.rpc(p.hp)
		var bonus: int = shields.get(p.peer_id, 0)
		if bonus > 0:
			# Lasts the whole final life. It also soaks ring damage, a little extra time for whoever fought.
			p.shield_hp = maxi(p.shield_hp, bonus)
			p.buffs["shield"] = Time.get_ticks_msec() / 1000.0 + 70.0
			p.float_text("+%d KO shield" % bonus, GOLD)
	for e: Enemy in creeps.values():
		e.die()
	creeps.clear()

@rpc("authority", "call_local", "reliable")
func _burn(r: float) -> void:
	for p: Player in arena._players.values():
		if p.peer_id == crown and final and elapsed < FINAL + CROWN_SAFE:
			continue   # the crown's first seconds of final life: the ring cannot touch its wearer
		if p.owns() and not p.down and p.position.distance_to(center) > r:
			p.take_damage(18 if final else 10, p.position, true, null, "zone")

# A camp occupies up to three enemy keys, spaced by the number of sites.
const WAVES := [[9, 9, 9], [22, 9, 9], [18, 18, 18], [45, 10, 10]]
const FORMATION := [Vector2(0, -32), Vector2(-51, 24), Vector2(51, 24)]

static func wave(seconds: float) -> int:
	return clampi(int(seconds / 30.0), 0, WAVES.size() - 1)

func members(site: int) -> Array:
	var live := []
	for n in 3:
		var key := site + n * (BOSS + 1)
		if creeps.has(key):
			live.append(key)
	return live

@rpc("authority", "call_local", "reliable")
func _spawn(i: int, id: int, phase: int) -> void:
	contributors[i] = []
	dealt[i] = {}
	need[i] = CREDIT_SHARE * (180.0 + 65 * arena._players.size() if i == BOSS else WAVES[phase].reduce(func(a: int, b: int) -> int: return a + b, 0))
	due[i] = INF
	var boss := i == BOSS
	if boss:
		arena._say("Boss Bonker   Defeat it for the Golden Bonk", 2)
	for n in (1 if boss else 3):
		var key := i + n * (BOSS + 1)
		var e := Enemy.new()
		e.name = "Camp%d_%d" % [id, n]
		e.position = points[i] if boss else open_near(arena._map, points[i] + FORMATION[n])
		e.camp_home = points[i]
		e.camp_rest = e.position
		e.kind = "boss" if boss else "grunt"
		e.leash = 185 if boss else 115
		e.aggro_range = e.leash + 55
		if boss:
			e.hp_mult = (180.0 + 65 * arena._players.size()) / 700.0
		else:
			var hp: int = WAVES[phase][n]
			e.hp_mult = hp / 40.0
			e.camp_scale = 0.68 if hp <= 10 else (1.14 if hp == 45 else 0.85)
			e.damage_mult = 0.32 if hp <= 10 else (0.85 if hp == 45 else 0.48)
			e.wake_delay = 0.18 * n
		creeps[key] = e
		e.hurt_by.connect(_credit.bind(i))
		e.died.connect(_defeated.bind(i, key))
		e.winding.connect(_telegraph.bind(key))
		arena._map.add_child(e)
		if not boss:
			e._cd = 0.9 + n * 0.33

func _credit(peer: int, amount: int, site: int) -> void:
	dealt[site][peer] = dealt[site].get(peer, 0) + amount
	if dealt[site][peer] >= need[site]:
		contributors[site].erase(peer)
		contributors[site].append(peer)

func _telegraph(_enemy: Enemy, dir: Vector2, action: String, key: int) -> void:
	_wind.rpc(key, dir, action)

func _defeated(_enemy: Enemy, site: int, key: int) -> void:
	if members(site).size() == 1:
		cleared(site)
	else:
		_despawn.rpc(key)

@rpc("authority", "call_local", "reliable")
func _despawn(key: int) -> void:
	if creeps.has(key):
		creeps[key].die()
		creeps.erase(key)

@rpc("authority", "call_remote", "reliable")
func _wind(i: int, dir: Vector2, action: String) -> void:
	if creeps.has(i):
		creeps[i].windup(dir, action)

@rpc("authority", "call_remote", "unreliable_ordered")
func _sync(left: float, states: Dictionary) -> void:
	if arena._over:
		return
	arena._time_left = left
	for i: int in states:
		var e: Enemy = creeps.get(i)
		if e and e.name == states[i][0]:
			e.sync_state(states[i][1], states[i][2])

func cleared(i: int) -> void:
	if arena._over:
		return
	var hit: Array = contributors[i]
	if i == BOSS:
		_drop.rpc(open_near(arena._map, creeps[i].position), 3)
		for peer: int in hit:
			skill(peer)
		var owner := top_damage(i)
		if owner != 0:
			_crown.rpc(owner, "%s wears the Crown! KO them to steal it" % arena._name_of(owner))
	else:
		var owner := top_damage(i)
		if owner != 0:
			_orb.rpc(next_id(), open_near(arena._map, points[i]), i, owner, elapsed + ORB_PRIORITY)
			if MatchEvent.is_on(MatchEvent.DOUBLE):   # Double Drop: a second orb on the far side, open to anyone
				var away := (points[i] - center).normalized() * 110 if points[i] != center else Vector2.DOWN * 110
				_orb.rpc(next_id(), open_near(arena._map, points[i] + away), i, owner, elapsed)
	# Larger parties need more clears per minute, without adding more guards.
	_remove.rpc(i, elapsed + reset_delay(arena._players.size()))

static func reset_delay(players: int) -> float:
	# One orb per clear. A slower reset keeps rewards rare enough to fight over and gives each pick time to matter.
	return clampf(34.0 - players * 1.5, 24.0, 30.0)

# Whoever dealt the most damage to the group. A KO erases the victim's share, so a fight can take the priority away.
func top_damage(site: int) -> int:
	var best := 0
	var most := 0
	for peer: int in dealt.get(site, {}):
		if arena._players.has(peer) and dealt[site][peer] > most:
			most = dealt[site][peer]
			best = peer
	return best

@rpc("authority", "call_local", "reliable")
func _orb(id: int, pos: Vector2, site: int, owner: int, open_at: float) -> void:
	orbs[id] = [pos, site, owner, open_at]

# Host only. The orb's reward follows the grabber's next slot, like a camp clear used to.
func collect(id: int, peer: int) -> void:
	if not orbs.has(id) or not arena._players.has(peer):
		return
	var site: int = orbs[id][1]
	var stolen: bool = peer != orbs[id][2]
	_take_orb.rpc(id, peer, stolen)
	note("orb", peer, site)
	var pool := reward_pool(peer, site)
	if pool == WEAPONS:
		starter_earned[peer] = true
	offer(peer, pool)

@rpc("authority", "call_local", "reliable")
func _crown(peer: int, message: String) -> void:
	crown = peer
	arena._say(message, 1.8)
	var p: Player = arena._players.get(peer)
	if p:
		p.float_text("CROWN", GOLD)

@rpc("authority", "call_local", "reliable")
func _take_orb(id: int, peer: int, stolen: bool) -> void:
	orbs.erase(id)
	var p: Player = arena._players.get(peer)
	if p:
		p.float_text("Stolen reward!" if stolen else "Reward", GOLD)
		if peer == Net.local_id():
			Sfx.play("pickup")

func reward_pool(peer: int, camp: int) -> Array:
	if not starter_earned.has(peer):
		return WEAPONS
	var missing := missing_skill(peer)
	if not missing.is_empty():
		return missing
	if camp < 2:
		return MOVES
	return PASSIVES if camp == 2 else ULTS

@rpc("authority", "call_local", "reliable")
func _remove(i: int, respawn_at: float) -> void:
	for key: int in members(i):
		_despawn(key)
	due[i] = INF if i == BOSS else respawn_at

func on_death(p: Player, killer: int, streak: int) -> void:
	if not multiplayer.is_server() or arena._over:
		return
	note("ko", killer, p.peer_id)
	if final:
		fallen.append(p.peer_id)
	if p.weapons[0] and p.weapons[0].display_name == "Golden Bonk":
		_drop.rpc(open_near(arena._map, p.position), p.weapons[0].uses, p.peer_id)
	if p.peer_id == crown and not final and killer != p.peer_id and arena._players.has(killer):
		_crown.rpc(killer, "%s stole the Crown!" % arena._name_of(killer))
	if killer == p.peer_id or not arena._players.has(killer):
		return
	if not final:
		# Dying costs the victim their progress on any camp they were fighting.
		for site: int in contributors:
			contributors[site].erase(p.peer_id)
			dealt[site].erase(p.peer_id)
	_ko_heal.rpc(killer, FINAL_KO_HEAL if final else KO_HEAL)
	if final:
		return
	# Fights pay score, not cards. Ending a streak pays a bounty on top.
	if streak >= 3:
		_bonus.rpc(killer, BOUNTY_SCORE, "Bounty claimed by %s! +%d" % [arena._name_of(killer), BOUNTY_SCORE])

@rpc("authority", "call_local", "reliable")
func _bonus(peer: int, points: int, message: String) -> void:
	bonus[peer] = int(bonus.get(peer, 0)) + points
	arena._say(message, 1.5)

@rpc("authority", "call_local", "reliable")
func _ko_heal(peer: int, share: float) -> void:
	var p: Player = arena._players.get(peer)
	if p:
		p.float_text("+%d score" % KO_SCORE, GOLD)
	if p and p.owns() and not p.down:
		p.heal(int(p.max_hp * share))
		p._net_hp.rpc(p.hp)

@rpc("authority", "call_local", "reliable")
func _notice(message: String) -> void:
	arena._say(message, 1.5)

@rpc("authority", "call_local", "reliable")
func _drop(pos: Vector2, uses: int, owner := 0) -> void:
	if arena._players.has(owner):
		var p: Player = arena._players[owner]
		p.weapons[0] = p.saved_weapon
		p.saved_weapon = null
	hammer_pos = pos
	hammer_uses = uses
	grace = 0.65

@rpc("authority", "call_local", "reliable")
func _grab(peer: int) -> void:
	var p: Player = arena._players.get(peer)
	if p:
		p.saved_weapon = p.weapons[0]
		var w := FsWeapon.make_permanent("hammer", 48, 0.9)
		w.display_name = "Golden Bonk"
		w.uses = hammer_uses
		w._melee.radius = 195
		p.weapons[0] = w
		arena._say("%s took the Golden Bonk!" % p.display_name, 1.2)
	hammer_pos = Vector2.INF

func missing_skill(peer: int) -> Array:
	var p: Player = arena._players.get(peer)
	if not p:
		return []
	var passive := p.hero.passive_name != ""
	var ult := p.hero.ult_skill != ""
	for pending: Array in offers.get(peer, []):
		passive = passive or pending[1][0] in PASSIVES
		ult = ult or pending[1][0] in ULTS
	if not passive:
		return PASSIVES
	return [] if ult else ULTS

func skill(peer: int, missing_only := false) -> void:
	var pool := missing_skill(peer)
	if not pool.is_empty():
		offer(peer, pool)
	elif not missing_only:
		offer(peer, PASSIVES if randf() < 0.5 else ULTS)

static func draw(pool: Array, equipped: String, last: Array) -> Array:
	var fresh := pool.duplicate()
	fresh.erase(equipped)
	fresh.shuffle()
	var repeated: Array = []
	for id: String in last:
		if id in fresh:
			fresh.erase(id)
			repeated.append(id)
	return (fresh + repeated).slice(0, 3)

static func slot_of(item: String) -> int:
	if item in MOVES:
		return 1
	if item in PASSIVES:
		return 2
	if item in ULTS:
		return 3
	return 0

func available(item: String) -> bool:
	if item == "hook":
		return true
	if spent.has(item):
		return false
	for other: Player in arena._players.values():
		if item in other.camp_kit:
			return false
	return true

func free_pool(pool: Array) -> Array:
	return pool.filter(func(item: String) -> bool: return (session.is_empty() or session.has(item)) and available(item))

func hand(p: Player, pool: Array) -> Array:
	var key := "%d/%s" % [p.peer_id, pool[0]]
	var last: Array = last_options.get(key, [])
	var options := draw(free_pool(pool), p.camp_kit[slot_of(pool[0])], last)
	if pool == MOVES:
		var weapons := draw(free_pool(WEAPONS), p.camp_kit[0], last)
		if not weapons.is_empty():
			if options.is_empty():
				options.append(weapons[0])
			else:
				options[0] = weapons[0]
		if p.camp_kit[1] != "hook" and "hook" not in options:
			if options.size() < 3:
				options.append("hook")
			else:
				options[2] = "hook"
	# Preserve the three unlocks first. A full build gets two upgrades and a swap.
	if pool != WEAPONS and p.camp_levels[2] > 0 and p.camp_levels[3] > 0:
		var upgrades := []
		for slot in 4:
			if p.camp_levels[slot] < 3 and level_cards[slot] > 0:
				upgrades.append("+%d" % slot)
		upgrades.shuffle()
		# Once an evolution is possible, show at least one on the next clear.
		for token: String in upgrades:
			if p.camp_levels[int(token.substr(1))] == 2:
				var index := upgrades.find(token)
				upgrades[index] = upgrades[0]
				upgrades[0] = token
				break
		if pool == MOVES:
			options.shuffle()
		options = (upgrades.slice(0, 2) + options).slice(0, 3)
	last_options[key] = options
	return options

func offer(peer: int, pool: Array) -> void:
	var p: Player = arena._players.get(peer)
	if not p or final:
		return
	if not offers.get(peer, []).is_empty():
		if not backlog.has(peer):
			backlog[peer] = []
		backlog[peer].append(pool)
		return
	var options := hand(p, pool)
	if options.is_empty():
		return
	var ticket := next_id()
	if p.ai:
		var choice: String = options.pick_random()
		if options[0].begins_with("+"):
			choice = options[0]
			if pool == MOVES and options.back() in MOVES and p.camp_kit[1] == "hook":
				choice = options.back()
		note("pick", peer, choice, options)
		_equip.rpc(peer, choice, ticket)
	else:
		_offer.rpc(peer, options, ticket, pool[0])

@rpc("authority", "call_local", "reliable")
func _offer(peer: int, options: Array, ticket: int, source: String) -> void:
	offers[peer] = [[ticket, options, source]]
	if source == WEAPONS[0]:
		starter_earned[peer] = true
	if peer == Net.local_id():
		waiting = false
		refresh()

func next_offer(peer: int) -> void:
	if not backlog.get(peer, []).is_empty():
		var pool: Array = backlog[peer].pop_front()
		var missing := missing_skill(peer)
		offer(peer, missing if not missing.is_empty() and pool != WEAPONS else pool)

func reroll(peer: int, source: String) -> void:
	for pool: Array in [WEAPONS, MOVES, PASSIVES, ULTS]:
		if pool[0] == source:
			var options := hand(arena._players[peer], pool)
			_offer.rpc(peer, options, next_id(), source)
			return

const PASSIVE_GAIN := {
	"pas_vampire": "+5% leech", "pas_glass": "+7% damage", "pas_static": "+0.6% HP hit",
	"pas_bulwark": "+8% block", "pas_stalk": "Fade 0.3s sooner", "pas_tide": "Wave 1.5s sooner",
	"pas_kindling": "14% faster ticks", "pas_devils_eye": "+8 shield", "pas_trampler": "Stomp 16px sooner",
	"pas_hellwalker": "20% tighter trail"
}

static func gain(item: String) -> String:
	if item in PASSIVES:
		return PASSIVE_GAIN[item]
	if item in ULTS:
		return "−15% charge cost"
	if item in MOVES:
		return "−16% cooldown"
	return "−15% attack time"

func refresh() -> void:
	var id := Net.local_id()
	var me: Player = arena._players.get(id)
	if not me:
		return
	tray.visible = not offers[id].is_empty() and not arena._over and not final
	me.choosing_loot = tray.visible or Engine.get_physics_frames() < skip_emote_until
	if not tray.visible:
		me.pointer_on_ui = false
		return
	for i in 4:
		var b := buttons[i]
		b.hotkey = ["←", "↑", "→", "↓"][i] if pad else str(i + 1)
		b.evolution = false
		b.queue_redraw()
		if i == 3:
			b.accent = Choice.T.MUTED
			b.title = "Keep"
			b.slot = ""
			b.hint = "Current kit"
			continue
		b.visible = i < offers[id][0][1].size()
		if not b.visible:
			continue
		var token: String = offers[id][0][1][i]
		var upgrade := token.begins_with("+")
		var slot := int(token.substr(1)) if upgrade else slot_of(token)
		var item: String = me.camp_kit[slot] if upgrade else token
		b.title = str(PvpPickup.LABELS.get(item, "")).capitalize()
		if item in ULTS or item in MOVES:
			b.title = make_spell(item.trim_prefix("ult_")).display_name
		if not upgrade and not available(item):
			b.accent = Choice.T.CORAL
			b.slot = "Taken   "
			b.hint = "Redraw for free"
			continue
		if item == "bonk":
			b.title = "Bonk"
		if (upgrade and me.camp_levels[slot] == 2) or (not upgrade and me.camp_levels[slot] == 3):
			b.evolution = true
			b.accent = GOLD if upgrade else Choice.T.FOAM
			b.slot = "Evolve   " if upgrade else "Swap   "
			b.hint = Player.EVO.TEXT[item]
			continue
		if upgrade:
			b.accent = GOLD
			b.slot = "Lv %d > %d   " % [me.camp_levels[slot], me.camp_levels[slot] + 1]
			b.hint = "%s • %d left" % [gain(item), level_cards[slot]]
			continue
		b.hint = HINT.get(item, SKILL_ROLES.get(item, "Skill"))
		if item in PASSIVES:
			b.accent = Color.PLUM
			b.slot = "Swap passive   " if me.hero.passive_name != "" else "Passive   "
		elif item in ULTS:
			b.accent = Choice.T.FOAM
			b.slot = "Swap F   " if me.hero.ult_skill != "" else "F   "
		elif item in MOVES:
			b.accent = Choice.T.FOAM
			b.slot = "Swap RMB   "
		else:
			b.accent = BLUE
			b.slot = "Swap LMB   "
		if me.camp_levels[slot] > 1:
			b.slot = "%s Lv %d   " % [["LMB", "RMB", "Passive", "F"][slot], me.camp_levels[slot]]

func _input(event: InputEvent) -> void:
	var controller := event is InputEventJoypadButton or event is InputEventJoypadMotion
	if event is InputEventJoypadMotion and absf(event.axis_value) < 0.4:
		return
	if controller != pad and (controller or event is InputEventKey or event is InputEventMouseButton):
		pad = controller
		if tray.visible:
			refresh()
	if not tray.visible or ChatBox.typing or arena._match_menu.visible:
		return
	for i in 4:
		if event.is_action_pressed("emote_%d" % (i + 1)) or (event is InputEventJoypadButton and event.pressed and event.button_index == [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_DOWN][i]):
			get_viewport().set_input_as_handled()
			choose(i)
			return

func choose(i: int) -> void:
	if waiting or not tray.visible or not buttons[i].visible or ChatBox.typing or arena._match_menu.visible:
		return
	waiting = true
	skip_emote_until = Engine.get_physics_frames() + 2
	_request.rpc_id(1, offers[Net.local_id()][0][0], i)

@rpc("any_peer", "call_local", "reliable")
func _request(ticket: int, i: int) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if not multiplayer.is_server() or arena._over or final or i < 0 or i > 3 or not offers.has(peer) or offers[peer].is_empty():
		return
	var first: Array = offers[peer][0]
	if first[0] != ticket or (i != 3 and i >= first[1].size()):
		return
	var item: String = first[1][i] if i < 3 else ""
	# Resolve simultaneous picks on the host. A losing request retains its reward.
	if item != "" and not item.begins_with("+") and not available(item):
		note("pick", peer, "redraw", first[1])
		reroll(peer, first[2])
		return
	note("pick", peer, item if item != "" else "keep", first[1])
	_equip.rpc(peer, item, ticket)
	next_offer(peer)

static func upgrade_slot(p: Player, slot: int) -> void:
	if slot < 0 or slot >= 4 or p.camp_levels[slot] not in [1, 2]:
		return
	p.camp_levels[slot] += 1
	if slot == 2:
		p.scale_passive(p.camp_kit[2].substr(4))
		p.recalc_stats()
	elif slot == 3:
		var fraction := p.ult_fraction()
		p.hero.ult_cost = ult_cost(p, p.hero.ult_skill)
		p.ult_charge = fraction * p.hero.ult_cost
	if p.camp_levels[slot] == 3 and p.is_inside_tree():
		SheetFrames.play_once(p, Vector2(0, -30), SheetFrames.FX + "Effects/LevelUp/", 0, 22.0, 1.3).modulate = GOLD
	p.float_text("%s Lv. %d" % [["Attack", "RMB", "Passive", "Ultimate"][slot], p.camp_levels[slot]], GOLD)
	if p.peer_id == Net.local_id():
		Sfx.play("pickup")

static func ult_cost(p: Player, id: String) -> float:
	var source := Hero.owner_of(id)
	var base := clampf(source.ult_cost if source else 160.0, 150.0, 200.0)
	return base * (1.0 - 0.075 * p.camp_bonus(3))

@rpc("authority", "call_local", "reliable")
func _equip(peer: int, item: String, ticket: int) -> void:
	var p: Player = arena._players.get(peer)
	if not p:
		return
	var answered: bool = offers.has(peer) and not offers[peer].is_empty() and offers[peer][0][0] == ticket
	if answered:
		offers[peer].pop_front()
	if item.begins_with("+"):
		var level_slot := int(item.substr(1))
		if p.camp_levels[level_slot] in [1, 2]:
			level_cards[level_slot] = maxi(0, level_cards[level_slot] - 1)
		upgrade_slot(p, level_slot)
	elif item != "":
		if item not in ["hook", "bonk"]:
			spent[item] = true
		var slot := slot_of(item)
		p.camp_kit[slot] = item
		p.camp_levels[slot] = maxi(1, p.camp_levels[slot])
	if item in PASSIVES:
		p.equip_passive(item.substr(4))
	elif item in ULTS or item in MOVES:
		equip_spell(p, item)
	elif item in WEAPONS:
		var stats: Array = WEAPON_STATS[item]
		var w := FsWeapon.make_permanent(item, stats[0], stats[1])
		if p.weapons[0] and p.weapons[0].display_name == "Golden Bonk":
			p.saved_weapon = w
		else:
			p.weapons[0] = w
		p.float_text(w.display_name, GOLD)
	if answered and peer == Net.local_id():
		waiting = false
		refresh()
	elif tray.visible and peer != Net.local_id() and item != "" and not item.begins_with("+"):
		refresh()

static func make_spell(id: String) -> Spell:
	if DraftMove.DEFS.has(id):
		return DraftMove.new(id)
	if id in ["strike_bolt", "storm_bolt"]:
		return CampBolt.new(id)
	if id in CampEmber.VARIANTS:
		return CampEmber.new(id)
	if id == "meteor_storm":
		return CampMeteor.new(true)
	return Hero.make_skill(id)

static func equip_spell(p: Player, item: String) -> void:
	var ult := item in ULTS
	var slot := Player.ULT_SLOT if ult else 1
	var id := item.trim_prefix("ult_")
	var spell := make_spell(id)
	var source := Hero.owner_of(id)
	var data: Dictionary = DraftMove.DEFS.get(id, {})
	if ult:
		# A switch never grants another full cast.
		var fraction := p.ult_fraction() if p.hero.ult_skill != "" else 1.0
		p.hero.ult_cost = ult_cost(p, id)
		p.hero.ult_skill = id
		p.hero.ult_text = source.ult_text if source else data.get("text", "")
		if id == "meteor_storm":
			p.hero.ult_text = "Drop two staggered meteors across the aimed area."
		if id == "focus_fire":
			p.hero.ult_text = "Auto-fire your weapon at a target in range for 4 s, 65% faster."
		elif id == "connection_lost":
			p.hero.ult_text = "Freeze nearby foes for 1 s. Fire your weapon 50% faster for 4 s."
		elif id == "fiendform":
			p.hero.ult_text = "Your weapon deals 30% more damage for 6 s."
		elif id == "smoke_screen":
			p.hero.ult_text = "Hide in smoke. Foes inside can miss attacks."
		p.ult_charge = fraction * p.hero.ult_cost
		p.ult_from_drop = false
	else:
		p.cancel_charge()
		p.hero.rmb_skill = id
		p.hero.rmb_text = source.rmb_text if source else data.get("text", SKILL_ROLES.get(id, ""))
		if source and source.rmb_skill == id and source.rmb_cd > 0:
			spell.cooldown = source.rmb_cd
		spell.cooldown = maxf(spell.cooldown, 5.0)
	if p.spells.size() == slot:
		p.spells.append(spell)
		p._base_spells.append([])
	p.spells[slot] = spell
	p._base_spells[slot] = [spell.damage, spell.cooldown]
	p.recalc_stats()
	p.float_text(spell.display_name, Color.PLUM)

func radar(view: Control, factor: float) -> void:
	for i in points.size():
		if not members(i).is_empty():
			view.draw_circle(view._to_radar(points[i]), 5 if i == BOSS else 3, camp_color(i))
	if hammer_pos.is_finite():
		view.draw_circle(view._to_radar(hammer_pos), 5, GOLD)
	for orb: Array in orbs.values():
		view.draw_circle(view._to_radar(orb[0]), 4, camp_color(orb[1]))
	if closing():
		view.draw_arc(view._to_radar(center), radius * factor, 0, TAU, 80, DANGER, 2)

func caption(at: Vector2, message: String, tint: Color) -> void:
	var pos := at - Vector2(140, 0)
	draw_string_outline(ArenaUi.BODY, pos, message, HORIZONTAL_ALIGNMENT_CENTER, 280, 19, 5, Color.BLACK)
	draw_string(ArenaUi.BODY, pos, message, HORIZONTAL_ALIGNMENT_CENTER, 280, 19, tint)

func camp_color(i: int) -> Color:
	if i == BOSS:
		return GOLD
	var player: Player = arena._players.get(Net.local_id())
	if player and player.camp_levels[2] and player.camp_levels[3] and player.camp_power() < 12 and starter_earned.has(player.peer_id):
		return GOLD
	var pool := reward_pool(Net.local_id(), i)
	if pool == PASSIVES:
		return Color.PLUM
	return Choice.T.FOAM if pool == ULTS else BLUE

func camp_label(i: int) -> String:
	if i == BOSS:
		return "BOSS BONKER"
	var pool := reward_pool(Net.local_id(), i)
	if pool == WEAPONS:
		return "DEFEAT FOR WEAPON"
	var player: Player = arena._players.get(Net.local_id())
	if player and player.camp_levels[2] and player.camp_levels[3] and player.camp_power() < 12:
		return "UPGRADE"
	if pool == MOVES:
		return "WEAPON / RMB"
	return "PASSIVE" if pool == PASSIVES else "ULTIMATE"

func _draw() -> void:
	if not arena._running or arena._over:
		return
	for i in points.size():
		var col := camp_color(i)
		var live := members(i)
		if not live.is_empty():
			draw_arc(points[i], 83, 0, TAU, 48, Color(col, 0.65), 3)
			if i == BOSS:
				caption(creeps[i].position + Vector2.UP * 195, camp_label(i), col)
			else:
				caption(points[i] + Vector2.UP * 116, "%s  %d/3" % [camp_label(i), live.size()], col)
		elif not closing() and is_finite(due[i]) and due[i] < CLOSE and due[i] - elapsed <= 10:
			caption(points[i] + Vector2.DOWN * 68, "%s  %ds" % [camp_label(i), maxi(0, ceili(due[i] - elapsed))], col)
	for p: Player in arena._players.values():
		if p.down:
			continue
		var golden: bool = p.weapons[0] and p.weapons[0].display_name == "Golden Bonk"
		var label := "GOLDEN BONK ×%d" % p.weapons[0].uses if golden else ""
		if p.peer_id == crown:
			label += "  CROWN"
		if not final and arena._stats[p.peer_id].streak >= 3:
			label += "  WANTED"
		if label != "":
			caption(p.position + Vector2.UP * 105, label, GOLD)
	for orb: Array in orbs.values():
		var tint := camp_color(orb[1])
		draw_circle(orb[0], 20, Color(tint, 0.6))
		draw_arc(orb[0], 28, 0, TAU, 32, tint, 3)
		var wait: float = orb[3] - elapsed
		var label := "REWARD"
		if wait > 0:
			label = "YOURS %.1f" % wait if orb[2] == Net.local_id() else "%s %.1f" % [arena._name_of(orb[2]), wait]
		caption(orb[0] + Vector2.UP * 42, label, tint)
	if hammer_pos.is_finite():
		draw_circle(hammer_pos, 34, Color(GOLD, 0.5))
		caption(hammer_pos, "GOLDEN BONK", GOLD)
	if closing():
		draw_arc(center, radius + 35, 0, TAU, 160, Color(DANGER, 0.14), 70)
		draw_arc(center, radius, 0, TAU, 160, DANGER, 6)
		var me: Player = arena._players.get(Net.local_id())
		if me and not me.down and me.position.distance_to(center) > radius:
			var dir := me.position.direction_to(center)
			var tip := me.position + dir * 115
			draw_line(me.position + dir * 40, tip, DANGER, 8)
			for side in [-1, 1]:
				draw_line(tip, tip - dir.rotated(0.6 * side) * 26, DANGER, 7)
			caption(me.position + Vector2.DOWN * 60, "RETURN TO RING", DANGER)

func finish() -> void:
	tray.hide()
	visible = false
	for e: Enemy in creeps.values():
		e.set_physics_process(false)
