extends SceneTree
## Godot --headless --script res://tests/_friendslop_smoke.gd

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	create_timer(60).timeout.connect(func(): quit(1))
	var net := root.get_node("Net")
	if net.dev_enet:
		await network(net)
		return
	net.mode = "friendslop"
	net.start_solo(3, 0.6)
	await scene_changed
	while not current_scene or not current_scene.get("_running"):
		await process_frame
	await process_frame
	var a := current_scene
	var s = a.survival
	var p = a._players[1]
	assert(s.creeps.size() == 4 and s.tray.visible)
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
	s.creeps[2].take_damage(999, p.position, false, p)
	assert(s.tray.visible and not s.creeps.has(2))
	s.choose(0)
	assert(p.hero.passive_name != "")
	a._time_left = 149
	await process_frame
	assert(s.creeps.has(2) and s.creeps.has(4))
	s.creeps[4].take_damage(999, p.position, false, p)
	assert(s.hammer_pos.is_finite() and s.tray.visible)
	s.choose(0)
	assert(p.ult_ready())
	p.position = s.hammer_pos
	s.grace = 0
	await process_frame
	assert(p.weapons[0].uses == 3 and p.saved_weapon == original)
	var bot = a._players.values()[1]
	a._stats[bot.peer_id].streak = 3
	bot._net_died(1, "hit")
	assert(s.tray.visible)
	p._net_died(bot.peer_id, "hit")
	assert(p.weapons[0] == original and s.hammer_pos.is_finite())
	assert(p.ult_ready() and s.tray.visible)
	s.choose(3)
	a._time_left = 85
	await process_frame
	assert(s.closing() and not s.final)
	a._time_left = 59
	await process_frame
	assert(s.final and not p.down and p.no_respawn and s.creeps.is_empty())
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

func catalog(a, s, p) -> void:
	var bot = a._players.values()[1]
	s.on_death(bot, 1, 0)
	assert(s.offers[1].size() == 1 and s.offers[1][0][1][0] in s.PASSIVES)
	a._kills[1] = 1
	s.on_death(bot, 1, 0)
	assert(s.offers[1].size() == 1)
	s.creeps[2].take_damage(3, p.position, false, p)
	s.creeps[2].take_damage(999, bot.position, false, bot)
	assert(bot.hero.passive_name != "" and s.offers[1][1][1][0] in s.ULTS)
	s.choose(3)
	s.choose(3)
	var count := 0
	for item in s.WEAPONS + s.PASSIVES + s.MOVES + s.ULTS:
		s._equip(1, item, -1)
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
	s._equip(1, "ult_meteor", -1)
	p.ult_charge = p.hero.ult_cost * 0.5
	s._equip(1, "ult_guardian_angel", -1)
	assert(is_equal_approx(p.ult_fraction(), 0.5))
	s._equip(1, "six_seven", -1)
	s.offer(1, s.MOVES)
	assert("hook" in s.offers[1].back()[1])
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
	while not s.tray.visible:
		await process_frame
	s.choose(0)
	# Both replies can arrive in the same frame as the next offer.
	while not a._players.values().all(func(p): return p.weapon_active(0)):
		await process_frame
	print("NETWORK EQUIPPED ", net.local_id())
	if net.local_id() == 1:
		for id in a._players:
			s.offer(id, s.MOVES)
	while not s.tray.visible:
		await process_frame
	s.choose(1)
	while not a._players.values().all(func(p): return p.hero.rmb_skill != "hook"):
		await process_frame
	print("NETWORK SKILLS ", a._players.values().map(func(p): return p.hero.rmb_skill))
	if net.local_id() == 1:
		a._time_left = 149
	while not s.creeps.has(4):
		await process_frame
	assert(s.creeps.size() == 5)
	await create_timer(0.5).timeout
	if net.local_id() == 1:
		a._time_left = 59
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
