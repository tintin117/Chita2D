extends SceneTree
## Godot --headless --script res://tests/_friendslop_smoke.gd

func _initialize() -> void:
	run.call_deferred()

func clear_camp(s, site: int, p) -> void:
	var keys = s.members(site)
	assert(keys.size() == 3)
	for key in keys:
		s.creeps[key].take_damage(999, p.position, false, p)
	assert(s.members(site).is_empty())
	# A clear drops one orb held for the top damage dealer, who walks over to collect it.
	var id = s.orbs.keys().back()
	assert(s.orbs[id][2] == p.peer_id)
	s.collect(id, p.peer_id)
	assert(not s.orbs.has(id))

func run() -> void:
	create_timer(320 if "--bots" in OS.get_cmdline_user_args() else 60).timeout.connect(func(): quit(1))
	var net := root.get_node("Net")
	if net.dev_enet:
		await network(net)
		return
	net.mode = "friendslop"
	net.start_solo(7 if "--eight" in OS.get_cmdline_user_args() else 3, 0.6)
	await scene_changed
	while not current_scene or not current_scene.get("_running"):
		await process_frame
	await process_frame
	var a := current_scene
	var s = a.survival
	var p = a._players[1]
	if "--evolve" in OS.get_cmdline_user_args():
		await evolution_checks(a, s, p, "--capture" in OS.get_cmdline_user_args())
		return
	if "--bots" in OS.get_cmdline_user_args():
		p.ai = load("res://scripts/bot_brain.gd").new()
		p.ai.setup(p, a, 0.6)
		Engine.time_scale = 5
		var report := 5
		while not a._over:
			await process_frame
			if s.elapsed >= report:
				print("AT ", report, " camps ", s.creeps.keys(), " kills ", a._kills.values(),
					" levels ", a._players.values().map(func(b): return b.camp_levels), " kit ", a._players.values().map(func(b): return b.camp_kit))
				report += 20
		print("BOT FINISH ", s.elapsed, " winner ", a._winner)
		quit()
		return
	assert(s.creeps.size() == 12 and not s.tray.visible)
	print("SPAWNS ", a._players.values().map(func(other): return other.position))
	if "--capture" in OS.get_cmdline_user_args():
		for other in a._players.values():
			if other.ai:
				other.set_physics_process(false)
		await create_timer(0.75).timeout
		await capture("opening")
	clear_camp(s, 2, p)
	await process_frame
	assert(s.tray.visible)
	if "--capture" in OS.get_cmdline_user_args():
		await create_timer(1.0).timeout
		await capture("choice")
	assert(s.tray.position.x > 0)
	print("CAMPS ", s.points, " TRAY ", s.tray.get_rect())
	var key := InputEventKey.new()
	key.keycode = KEY_1
	key.pressed = true
	Input.parse_input_event(key)
	await process_frame
	key.pressed = false
	Input.parse_input_event(key)
	assert(p.weapon_active(0) and not s.tray.visible)
	if "--catalog" in OS.get_cmdline_user_args():
		await catalog(a, s, p)
		return
	var original = p.weapons[0]
	clear_camp(s, 0, p)
	assert(s.tray.visible and not s.creeps.has(0))
	assert(s.offers[1].size() == 1)
	if "--capture" in OS.get_cmdline_user_args():
		await capture("passive")
		await process_frame
	s.choose(0)
	assert(p.hero.passive_name != "")
	a._time_left = 134
	await process_frame
	assert(s.creeps.has(2) and s.creeps.has(4))
	s.creeps[4].take_damage(999, p.position, false, p)
	assert(s.hammer_pos.is_finite() and s.tray.visible)
	s.choose(0)
	assert(p.ult_ready())
	# The boss crowns its top damage dealer instead of paying a second card.
	assert(s.crown == 1 and not s.tray.visible)
	s.offer(1, s.ULTS)
	assert(s.tray.visible and s.offers[1][0][1][0].begins_with("+"))
	if "--capture" in OS.get_cmdline_user_args():
		await capture("upgrade")
		await process_frame
	s.choose(0)
	assert(p.camp_power() == 5 and not s.tray.visible)
	assert(s.reward_pool(1, 0) == s.MOVES and s.reward_pool(1, 2) == s.PASSIVES and s.reward_pool(1, 3) == s.ULTS)
	p.position = s.hammer_pos
	s.grace = 0
	await process_frame
	assert(p.weapons[0].uses == 3 and p.saved_weapon == original)
	var bot = a._players.values()[1]
	a._stats[bot.peer_id].streak = 3
	bot._net_died(1, "hit")
	# Ending a streak pays score, never a card.
	assert(s.bonus.get(1, 0) == s.BOUNTY_SCORE and not s.tray.visible)
	p._net_died(bot.peer_id, "hit")
	assert(p.weapons[0] == original and s.hammer_pos.is_finite() and s.crown == bot.peer_id)
	assert(p.ult_ready())
	a._time_left = 70
	await process_frame
	assert(s.closing() and not s.final and s.creeps.is_empty())
	s.offer(1, s.MOVES)
	a._time_left = 44
	await process_frame
	assert(s.final and not p.down and p.no_respawn and s.creeps.is_empty())
	assert(p.shield_hp >= s.KO_SHIELD and p.buffed("shield") and s.orbs.is_empty())
	assert(not s.tray.visible and s.offers.is_empty())
	assert(p.position.distance_to(s.center) < s.radius and p.position.distance_to(bot.position) > 250)
	p._iframes = 0
	p.position = s.center + Vector2.RIGHT * 300
	var hp_before: int = p.hp
	s._burn(200)
	assert(p.hp < hp_before)
	s._grab(1)
	for i in 3:
		p._net_cast(p.WEAPON_CAST, Vector2.RIGHT, p.position + Vector2.RIGHT * 80, i)
	assert(p.weapons[0] == original and p.saved_weapon == null)
	for other in a._players.values():
		if other != p:
			other._net_died(1, "hit")
	await process_frame
	assert(a._over and a._winner == 1)
	print("FRIENDSLOP SMOKE PASSED")
	quit()

func capture(label: String) -> void:
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	frame.resize(1280, 720)
	frame.save_png(OS.get_environment("TEMP") + "/chita-" + label + ".png")

func evolution_checks(a, s, p, render: bool) -> void:
	var other = a._players.values()[1]
	for actor in a._players.values():
		actor.set_physics_process(false)
	for site in 4:
		s._remove(site, INF)
	await create_timer(0.6).timeout
	other.position = p.position + Vector2.RIGHT * 205
	other._iframes = 0
	s._equip(1, "slingshot", -1)
	s._equip(1, "pas_vampire", -1)
	s._equip(1, "ult_blade_ring", -1)
	for slot in 4:
		s.upgrade_slot(p, slot)
	assert(not p.evolved("slingshot"))
	s._offer(1, ["+0", "+1", "+3"], s.next_id(), s.MOVES[0])
	assert(s.buttons[0].evolution and s.buttons[0].hint == p.EVO.TEXT.slingshot)
	if render:
		await create_timer(1.35).timeout
		await capture("evolve")
	var event := InputEventKey.new()
	event.keycode = KEY_1
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	event.pressed = false
	Input.parse_input_event(event)
	await process_frame
	assert(p.evolved("slingshot") and not s.tray.visible)
	var projectile = load("res://scripts/projectile.gd")
	for n in [1, 2, 3]:
		p._net_cast(p.WEAPON_CAST, Vector2.RIGHT, other.position, n)
	var shots = a.get_children().filter(func(node): return is_instance_of(node, projectile) and node.source == p)
	assert(shots.size() == 5)
	if render:
		await create_timer(0.13).timeout
		await capture("fork")
	await create_timer(0.8).timeout
	s.upgrade_slot(p, 1)
	p._net_cast(1, Vector2.RIGHT, other.position, 45)
	var chain = load("res://spells/hook.gd").Chain
	assert(a.get_children().filter(func(node): return is_instance_of(node, chain)).size() == 2)
	await create_timer(0.7).timeout
	s.upgrade_slot(p, 2)
	p.hp = p.max_hp
	p.on_hit_landed(100)
	assert(p.shield_hp == 8)
	s._equip(1, "pas_devils_eye", -1)
	p.dash_charges = 0
	p.grant_toll()
	assert(p.dash_charges == 1)
	s._equip(1, "pas_kindling", -1)
	other.hp = 110
	other._iframes = 0 # This stationary target does not tick away projectile hit protection.
	other.burn = 0
	for i in 4:
		other.take_damage(2, p.position, true, p)
	assert(other.burn == 0 and other.hp == 93, str([other.burn, other.hp]))
	s._equip(1, "pas_vampire", -1)
	var center = other.position
	var before = other.hp
	p.EVO.pulse(p, center, 100, 0.25, 5, Color.GOLD, "", false, 0, Vector2(1, 0.5))
	other.position = center + Vector2.DOWN * 51
	await create_timer(0.32).timeout
	assert(other.hp == before)
	p.EVO.pulse(p, center, 100, 0.25, 5, Color.GOLD, "", false, 0, Vector2(1, 0.5))
	other.position = center + Vector2.RIGHT * 99
	await create_timer(0.32).timeout
	assert(other.hp == before - 5)
	s.upgrade_slot(p, 3)
	p._net_cast(p.ULT_SLOT, Vector2.RIGHT, center, 220)
	await create_timer(3.6).timeout
	assert(a.get_children().any(func(node): return is_instance_of(node, projectile) and node.source == p))
	if render:
		await capture("blades")
	await create_timer(0.7).timeout
	assert(not a._map.get_children().any(func(node): return is_instance_of(node, p.EVO.Pulse)))
	print("EVOLUTIONS PASSED")
	quit()

func catalog(a, s, p) -> void:
	var bot = a._players.values()[1]
	# KOs pay score and a heal. Cards come only from creeps.
	s.on_death(bot, 1, 0)
	assert(s.offers.get(1, []).is_empty())
	s.offer(1, s.PASSIVES)
	assert(s.offers[1].size() == 1 and s.offers[1][0][1][0] in s.PASSIVES)
	s.creeps[1].take_damage(5, p.position, false, p)
	clear_camp(s, 1, bot)
	# Chip damage no longer earns a share: the bot did the most, so only the bot was rewarded.
	assert(bot.weapon_active(0) and s.backlog.get(1, []).is_empty())
	s.choose(3)
	s.choose(3)
	# Two players see the same option before either has committed.
	s.offer(1, s.PASSIVES)
	var contested = s.offers[1][0][1][0]
	s._equip(bot.peer_id, contested, -1)
	s.choose(0)
	assert(s.tray.visible and contested not in s.offers[1][0][1] and p.hero.passive_name == "")
	s.choose(3)
	s._equip(bot.peer_id, s.free_pool(s.PASSIVES)[0], -1)
	# A swapped-away item is discarded: the shared deck never gets it back.
	assert(not s.available(contested))
	var count := 0
	for item in s.WEAPONS + s.PASSIVES + s.MOVES + s.ULTS:
		var index = s.slot_of(item)
		p.camp_levels[index] = 1
		s._equip(1, item, -1)
		assert(p.camp_kit[index] == item and p.EVO.TEXT.has(item))
		for step in [2, 3, 3]:
			s.upgrade_slot(p, index)
			assert(p.camp_levels[index] == step)
			if index == 2:
				assert(s.PASSIVE_GAIN.has(item))
			assert(p.evolved(item) == (step == 3))
		if item in s.MOVES:
			assert(p.hero.rmb_skill == item and p.spells[1].cooldown >= 5.0)
		elif item in s.ULTS:
			assert(p.hero.ult_skill == item.substr(4))
		elif item in s.PASSIVES:
			assert(p.hero.passive_name != "")
			continue
		else:
			assert(p.weapons[0].id == item)
		var slot = p.WEAPON_CAST if item in s.WEAPONS else (1 if item in s.MOVES else p.ULT_SLOT)
		p._net_cast(slot, Vector2.RIGHT, p.position + Vector2.RIGHT * 120, 15, bot.get_path())
		count += 1
		await physics_frame
	assert(p.camp_power() == 12)
	assert(not s.hand(p, s.MOVES)[0].begins_with("+"))
	s._equip(1, "ult_meteor", -1)
	p.ult_charge = p.hero.ult_cost * 0.5
	s._equip(1, "ult_guardian_angel", -1)
	assert(is_equal_approx(p.ult_fraction(), 0.5))
	s._equip(1, "six_seven", -1)
	assert(p.camp_levels[1] == 3)
	p.camp_levels[1] = 2
	s.offer(1, s.MOVES)
	assert(s.offers[1].back()[1][0] == "+1")
	s.choose(3)
	print("COVERAGE ", count, " casts + ", s.PASSIVES.size(), " passives")
	await create_timer(1.5).timeout
	print("FRIENDSLOP CATALOG PASSED")
	quit()

## Run two instances with -- --mode=friendslop --enet-host --autostart=2
## and -- --enet-join=127.0.0.1 respectively.
func network(net: Node) -> void:
	await scene_changed
	while not current_scene or not current_scene.get("_running"):
		await process_frame
	var a := current_scene
	var s = a.survival
	if net.local_id() == 1:
		for other in a._players.values():
			var camp = 2 if other.peer_id == 1 else 3
			clear_camp(s, camp, other)
	while not s.tray.visible:
		await process_frame
	s.choose(0)
	# Both replies can arrive in the same frame as the next offer.
	while not a._players.values().all(func(p): return p.weapon_active(0)):
		if s.tray.visible and not s.waiting and not a._players[net.local_id()].weapon_active(0):
			s.choose(0)
		await process_frame
	print("NETWORK EQUIPPED ", net.local_id())
	if net.local_id() == 1:
		for id in a._players:
			s._offer.rpc(id, ["scrap_ring", "stone_ridge", "crosscut"], s.next_id(), s.MOVES[0])
	while not s.tray.visible:
		await process_frame
	s.choose(1)
	while not a._players.values().all(func(p): return p.hero.rmb_skill != "hook"):
		if s.tray.visible and not s.waiting and a._players[net.local_id()].hero.rmb_skill == "hook":
			s.choose(1)
		await process_frame
	var pair = a._players.values()
	assert(pair[0].camp_kit[1] != pair[1].camp_kit[1] and pair[0].camp_kit[0] != pair[1].camp_kit[0])
	print("NETWORK SKILLS ", a._players.values().map(func(p): return p.hero.rmb_skill))
	if net.local_id() == 1:
		for id in a._players:
			s.offer(id, s.PASSIVES)
			s.offer(id, s.ULTS)
			s.offer(id, s.MOVES)
	while not pair.all(func(p): return p.camp_power() >= 5):
		if s.tray.visible and not s.waiting:
			s.choose(0)
		await process_frame
	print("NETWORK LEVELS ", pair.map(func(p): return p.camp_levels))
	if net.local_id() == 1:
		for actor in pair:
			var slot = actor.camp_levels.find(2)
			s._offer.rpc(actor.peer_id, ["+%d" % slot], s.next_id(), s.MOVES[0])
	while not pair.all(func(p): return 3 in p.camp_levels):
		if s.tray.visible and not s.waiting:
			s.choose(0)
		await process_frame
	print("NETWORK EVOLVED ", pair.map(func(p): return p.camp_kit[p.camp_levels.find(3)]))
	var host = a._players[1]
	var chain = load("res://spells/hook.gd").Chain
	if net.local_id() == 1:
		await create_timer(0.2).timeout
		s._equip.rpc(1, "hook", -1)
		while host.camp_levels[1] < 3:
			s._equip.rpc(1, "+1", -1)
		host._net_cast.rpc(1, Vector2.UP, host.position + Vector2.UP * 200, 17)
	while not host.evolved("hook"):
		await process_frame
	assert(a.get_children().filter(func(n): return is_instance_of(n, chain)).size() == 2)
	print("NETWORK TWIN HOOK PASSED")
	if net.local_id() == 1:
		a._time_left = 134
	while not s.creeps.has(4):
		await process_frame
	assert(s.creeps.size() == 13)
	await create_timer(0.5).timeout
	if net.local_id() == 1:
		a._time_left = 44
	while not s.final:
		await process_frame
	assert(s.creeps.is_empty())
	if net.local_id() != 1:
		a._players[net.local_id()]._net_died.rpc(1, "hit")
	while not a._over:
		await process_frame
	assert(a._winner == 1)
	print("FRIENDSLOP NETWORK PASSED")
	await create_timer(0.3).timeout
	quit()
