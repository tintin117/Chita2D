class_name Friendslop extends Node2D
## One shared arena. Host owns camps, offers, boss loot and the survival clock.
const BOSS := 4
const OFFSETS := [Vector2.UP * 390, Vector2.DOWN * 390, Vector2.LEFT * 630, Vector2.RIGHT * 630, Vector2.ZERO]
const GOLD := Color("ffcd52")
const BLUE := Color("75e5ff")
const DANGER := Color("ff604f")
const LABELS := ["WEAPON / RMB", "WEAPON / RMB", "PASSIVE / ULT", "PASSIVE / ULT", "BOSS BONKER"]
const WEAPONS := ["slingshot", "firecracker", "boomerang", "hammer", "frost_gun", "bomb_launcher", "rocket", "gatling", "meteor"]
const SPECIAL_WEAPONS := {"hammer": [18, 0.8], "meteor": [15, 3.2], "gatling": [5, 0.26],
	"rocket": [26, 1.7], "frost_gun": [6, 0.4]}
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
var last_options := {}
var arena: Node2D
var camera: GameCamera
var center: Vector2
var points: Array[Vector2] = []
var creeps := {}
var contributors := {}
var due := [0.0, 0.0, 0.0, 0.0, 90.0]
var serial := 0
var sync_in := 0.0
var damage_in := 0.0
var final := false
var elapsed := 0.0
var radius := 1450.0
var hammer_pos := Vector2.INF
var hammer_uses := 0
var grace := 0.0
var offers := {}
var tray := HBoxContainer.new()
var buttons: Array[Button] = []
var waiting := false
var announced := false

func setup(ui: CanvasLayer, cam: GameCamera) -> void:
	camera = cam
	center = open_near(arena._map, arena._map.spawn_point)
	for offset: Vector2 in OFFSETS:
		points.append(open_near(arena._map, center + offset))
	z_index = 15
	ui.add_child(tray)
	tray.theme = ArenaUi.THEME
	tray.set_anchors_preset(Control.PRESET_CENTER_TOP)
	tray.grow_horizontal = Control.GROW_DIRECTION_BOTH
	tray.offset_top = 110
	tray.visible = false
	tray.add_theme_constant_override("separation", 6)
	for i in 4:
		var b := ArenaUi.button("", choose.bind(i))
		b.custom_minimum_size = Vector2(160 if i < 3 else 82, 64)
		b.add_theme_font_size_override("font_size", 15)
		b.focus_mode = Control.FOCUS_NONE
		tray.add_child(b)
		buttons.append(b)

static func open_near(map: WorldMap, desired: Vector2) -> Vector2:
	for ring in 14:
		for i in maxi(1, ring * 8):
			var point := desired + Vector2.RIGHT.rotated(TAU * i / maxi(1, ring * 8)) * ring * 32
			if map.is_reachable(point) and not map.off_ground(point) and (map.nav == null or map.nav_open(map.nav_cell(point))):
				return point
	return map.spawn_point

func start() -> void:
	arena._say("Clear camps • Last alive wins", 1.5)
	if multiplayer.is_server():
		for id: int in arena._players:
			offer(id, WEAPONS)
		for i in BOSS:
			_spawn.rpc(i, next_id())

func next_id() -> int:
	serial += 1
	return serial

func status() -> String:
	if final:
		return "Final life"
	if closing():
		return "Ring closing"
	return "Boss live" if creeps.has(BOSS) else "Survival"

func closing() -> bool:
	return elapsed >= 150.0

static func ring_size(seconds: float) -> float:
	return lerpf(1450.0, 0.0, clampf((seconds - 150.0) / 90.0, 0.0, 1.0))

func safe_spawn(id: int) -> Vector2:
	return open_near(arena._map, center + (arena._players[id].position - center).normalized() * radius * 0.55)

func retreat(p: Player) -> bool:
	return closing() and p.position.distance_to(center) > maxf(radius - 110, 10)

func hunt(p: Player) -> bool:
	if closing() or creeps.is_empty() or p.hp < 35:
		return false
	for e: Enemy in creeps.values():
		if p.position.distance_to(e.position) < (380 if e.kind == "boss" else 280):
			return true
	return false

func tick(delta: float) -> void:
	elapsed = arena._cfg.time_limit - arena._time_left
	radius = ring_size(elapsed)
	queue_redraw()
	var me: Player = arena._players.get(Net.local_id())
	if me:
		me.pointer_on_ui = tray.visible and tray.get_global_rect().has_point(tray.get_global_mouse_position())
	if final and me and me.down:
		for p: Player in arena._players.values():
			if not p.down:
				camera.target = p
				break
	if not multiplayer.is_server():
		return
	if closing() and not announced:
		announced = true
		_notice.rpc("Ring closing • Final life in 30s")
	if elapsed >= 180 and not final:
		_final.rpc()
	if closing():
		damage_in -= delta
		if damage_in <= 0:
			damage_in = 1.0
			_burn.rpc(radius)
	if final:
		var living: Array[Player] = []
		for p: Player in arena._players.values():
			if not p.down:
				living.append(p)
		if living.size() <= 1 or arena._time_left <= 0:
			living.sort_custom(func(a: Player, b: Player) -> bool:
				if a.hp != b.hp:
					return a.hp > b.hp
				return arena._kills[a.peer_id] > arena._kills[b.peer_id])
			var winner := living[0].peer_id if living.size() else 0
			if living.size() > 1 and living[0].hp == living[1].hp and arena._kills[winner] == arena._kills[living[1].peer_id]:
				winner = 0
			arena._end.rpc(winner, -1)
			return
	elif not closing():
		for i in due.size():
			if not creeps.has(i) and elapsed >= due[i]:
				_spawn.rpc(i, next_id())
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
func _final() -> void:
	final = true
	arena._say("FINAL LIFE • No respawns", 2.0)
	for p: Player in arena._players.values():
		p.no_respawn = true
		# A death just before the cutoff must still get its last respawn.
		if p.down:
			p._net_respawn(safe_spawn(p.peer_id))
	for e: Enemy in creeps.values():
		e.die()
	creeps.clear()

@rpc("authority", "call_local", "reliable")
func _burn(r: float) -> void:
	for p: Player in arena._players.values():
		if p.owns() and not p.down and p.position.distance_to(center) > r:
			p.take_damage(18 if final else 10, p.position, true, null, "zone")

@rpc("authority", "call_local", "reliable")
func _spawn(i: int, id: int) -> void:
	var e := Enemy.new()
	e.name = "Camp%d" % id
	e.position = points[i]
	e.camp_home = e.position
	e.kind = "boss" if i == BOSS else "grunt"
	e.leash = 360 if i == BOSS else 140
	e.hp_mult = (300.0 + 100 * arena._players.size()) / 700.0 if i == BOSS else 0.65
	e.aggro_range = e.leash + 70
	if i == BOSS:
		arena._say("BOSS BONKER • Take the Golden Bonk!", 2)
	creeps[i] = e
	contributors[i] = []
	due[i] = INF
	e.hurt_by.connect(func(peer: int) -> void:
		contributors[i].erase(peer)
		contributors[i].append(peer))
	e.died.connect(func(_enemy: Enemy) -> void: cleared(i))
	e.winding.connect(func(_enemy: Enemy, dir: Vector2, action: String) -> void: _wind.rpc(i, dir, action))
	arena._map.add_child(e)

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
	else:
		for peer: int in hit:
			if i < 2:
				offer(peer, MOVES)
			else:
				skill(peer)
	_remove.rpc(i, elapsed + (20 if i < 2 else 30))

@rpc("authority", "call_local", "reliable")
func _remove(i: int, respawn_at: float) -> void:
	if creeps.has(i):
		creeps[i].die()
		creeps.erase(i)
	due[i] = INF if i == BOSS else respawn_at

func on_death(p: Player, killer: int, streak: int) -> void:
	if not multiplayer.is_server() or arena._over:
		return
	if p.weapons[0] and p.weapons[0].display_name == "Golden Bonk":
		_drop.rpc(open_near(arena._map, p.position), p.weapons[0].uses, p.peer_id)
	if killer == p.peer_id or not arena._players.has(killer):
		return
	if streak >= 3:
		_notice.rpc("Bounty claimed by %s!" % arena._name_of(killer))
		skill(killer)
	elif arena._kills[killer] == 0: # on_death runs before the kill is recorded
		skill(killer, true)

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

func skill(peer: int, missing_only := false) -> void:
	var p: Player = arena._players.get(peer)
	if not p:
		return
	var passive := p.hero.passive_name != ""
	var ult := p.hero.ult_skill != ""
	for pending: Array in offers.get(peer, []):
		passive = passive or pending[1][0] in PASSIVES
		ult = ult or pending[1][0] in ULTS
	if missing_only and passive and ult:
		return
	offer(peer, PASSIVES if not passive or (ult and randf() < 0.5) else ULTS)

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

func offer(peer: int, pool: Array) -> void:
	var p: Player = arena._players.get(peer)
	if not p:
		return
	var weapon: FsWeapon = p.saved_weapon if p.saved_weapon else p.weapons[0]
	var current := weapon.id if weapon else ""
	var equipped := current
	if pool == MOVES:
		equipped = p.hero.rmb_skill
	elif pool == ULTS:
		equipped = "ult_" + p.hero.ult_skill
	elif pool == PASSIVES:
		for pid: String in FsLoot.PASSIVES:
			if FsLoot.PASSIVES[pid].name == p.hero.passive_name:
				equipped = "pas_" + pid
	var key := "%d/%s" % [peer, pool[0]]
	var options := draw(pool, equipped, last_options.get(key, []))
	if pool == MOVES:
		# One weapon and two RMB choices. Hook can always be recovered.
		options[0] = draw(WEAPONS, current, last_options.get(key, []))[0]
		if equipped != "hook" and "hook" not in options:
			options[2] = "hook"
	last_options[key] = options
	var ticket := next_id()
	if p.ai:
		_equip.rpc(peer, options.pick_random(), ticket)
		return
	_offer.rpc(peer, options.slice(0, 3), ticket)

@rpc("authority", "call_local", "reliable")
func _offer(peer: int, options: Array, ticket: int) -> void:
	if not offers.has(peer):
		offers[peer] = []
	offers[peer].append([ticket, options])
	if peer == Net.local_id():
		refresh()

func refresh() -> void:
	var id := Net.local_id()
	var me: Player = arena._players.get(id)
	if not me:
		return
	waiting = false
	me.choosing_loot = not offers[id].is_empty() and not arena._over
	tray.visible = me.choosing_loot
	if not tray.visible:
		return
	for i in 3:
		var item: String = offers[id][0][1][i]
		var kind := "Passive" if item in PASSIVES else ("F" if item in ULTS else ("RMB" if item in MOVES else "LMB"))
		var title := str(PvpPickup.LABELS.get(item, ""))
		if item in ULTS or item in MOVES:
			title = make_spell(item.trim_prefix("ult_")).display_name
		var hint: String = HINT.get(item, SKILL_ROLES.get(item, "Skill"))
		buttons[i].text = "%d  %s\n%s • %s" % [i + 1, title, kind, hint]
		buttons[i].add_theme_color_override("font_color", BLUE if item in WEAPONS else Color.PLUM)
	buttons[3].text = "4  Skip"

func _input(event: InputEvent) -> void:
	if not tray.visible or ChatBox.typing or arena._match_menu.visible:
		return
	for i in 4:
		if event.is_action_pressed("emote_%d" % (i + 1)) or (event is InputEventJoypadButton and event.pressed and event.button_index == [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_DOWN][i]):
			get_viewport().set_input_as_handled()
			choose(i)
			return

func choose(i: int) -> void:
	if waiting or not tray.visible:
		return
	waiting = true
	_request.rpc_id(1, offers[Net.local_id()][0][0], i)

@rpc("any_peer", "call_local", "reliable")
func _request(ticket: int, i: int) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if not multiplayer.is_server() or arena._over or i < 0 or i > 3 or not offers.has(peer) or offers[peer].is_empty():
		return
	var first: Array = offers[peer][0]
	if first[0] == ticket:
		_equip.rpc(peer, first[1][i] if i < 3 else "", ticket)

@rpc("authority", "call_local", "reliable")
func _equip(peer: int, item: String, ticket: int) -> void:
	var p: Player = arena._players.get(peer)
	if not p:
		return
	if offers.has(peer) and not offers[peer].is_empty() and offers[peer][0][0] == ticket:
		offers[peer].pop_front()
		if peer == Net.local_id():
			refresh()
	if item in PASSIVES:
		p.equip_passive(item.substr(4))
	elif item in ULTS or item in MOVES:
		equip_spell(p, item)
	elif item in WEAPONS:
		var stats: Array = SPECIAL_WEAPONS.get(item, Draft.WEAPONS.get(item))
		var w := FsWeapon.make_permanent(item, stats[0], stats[1])
		if p.weapons[0] and p.weapons[0].display_name == "Golden Bonk":
			p.saved_weapon = w
		else:
			p.weapons[0] = w
		p.float_text(w.display_name, GOLD)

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
		p.hero.ult_cost = clampf(source.ult_cost if source else 160.0, 150.0, 200.0)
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
	for i: int in creeps:
		view.draw_circle(view._to_radar(creeps[i].position), 5 if i == BOSS else 3, GOLD if i == BOSS else (BLUE if i < 2 else Color.PLUM))
	if hammer_pos.is_finite():
		view.draw_circle(view._to_radar(hammer_pos), 5, GOLD)
	if closing():
		view.draw_arc(view._to_radar(center), radius * factor, 0, TAU, 80, DANGER, 2)

func caption(at: Vector2, message: String, tint: Color) -> void:
	var pos := at - Vector2(140, 0)
	draw_string_outline(ArenaUi.BODY, pos, message, HORIZONTAL_ALIGNMENT_CENTER, 280, 19, 5, Color.BLACK)
	draw_string(ArenaUi.BODY, pos, message, HORIZONTAL_ALIGNMENT_CENTER, 280, 19, tint)

func _draw() -> void:
	if not arena._running or arena._over:
		return
	for i in points.size():
		var col := GOLD if i == BOSS else (BLUE if i < 2 else Color.PLUM)
		if creeps.has(i):
			var e: Enemy = creeps[i]
			draw_arc(points[i], 70, 0, TAU, 48, Color(col, 0.65), 3)
			caption(e.position + Vector2.UP * (195 if i == BOSS else 83), LABELS[i], col)
		elif not closing() and is_finite(due[i]) and due[i] < 150:
			caption(points[i], "%s  %ds" % [LABELS[i], maxi(0, ceili(due[i] - elapsed))], col)
	for p: Player in arena._players.values():
		if p.down:
			continue
		var golden: bool = p.weapons[0] and p.weapons[0].display_name == "Golden Bonk"
		var label := "GOLDEN BONK ×%d" % p.weapons[0].uses if golden else ""
		if arena._stats[p.peer_id].streak >= 3:
			label += "  WANTED"
		if label != "":
			caption(p.position + Vector2.UP * 105, label, GOLD)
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
