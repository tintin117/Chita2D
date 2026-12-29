extends SceneTree
## godot --headless --script res://tests/_crown_smoke.gd -- --bots

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	create_timer(260).timeout.connect(func(): quit(1))
	var net := root.get_node("Net")
	if net.dev_enet:
		await network(net)
		return
	net.mode = "crown"
	net.solo_auto = true
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--pick="):
			net.my_hero = arg.get_slice("=", 1)
	net.start_solo(3, 0.65)
	await scene_changed
	while not current_scene or not current_scene.get("_running"):
		await process_frame
	var a := current_scene
	var p = a._players[1]
	assert(net.arena == 1 and a._cm and not a._tdm and a._time_left <= 180.0)
	print("KITS ", a._players.values().map(func(b): return b.hero.id))
	print("START ", a._players.values().map(func(b): return b.position))
	var start_dist: float = p.position.distance_to(a._map.spawn_point)
	for b in a._players.values():
		assert(absf(b.position.distance_to(a._map.spawn_point) - start_dist) < 60.0)
		assert(not a._map.is_water(b.position))
	if "--bots" in OS.get_cmdline_user_args():
		p.ai = load("res://scripts/bot_brain.gd").new()
		p.ai.setup(p, a, 0.65)
		Engine.time_scale = 4
		var holder := 0
		var claims := 0
		var roars := 0
		var cds := {}
		while not a._over:
			await process_frame
			if a._crown != holder:
				holder = a._crown
				if holder:
					claims += 1
			for b in a._players.values():
				if b.roar_cd > cds.get(b.peer_id, 0.0):
					roars += 1
				cds[b.peer_id] = b.roar_cd
		assert(a._pickups.is_empty() and not a._drops_open)
		print("FINISH ", 180 - a._time_left, " winner ", a._players[a._winner].hero.id,
			" scores ", a._score.values(), " claims ", claims, " roars ", roars,
			" held ", a._stats.values().map(func(s): return s.crown))
		quit()
		return
	a.set_process(false)
	a._set_players_active(false)
	var ids = a._players.keys()
	var q = a._players[ids[1]]
	var far = a._players[ids[2]]
	a._tick_crown(6.0)
	await process_frame
	a._crown_claim(1)
	assert(p.burdened() and not p.can_start_dash())
	p.position = a._map.spawn_point
	q.position = p.position + Vector2(120, 0)
	far.position = p.position + Vector2(280, 0)
	var hp = q.hp
	p._net_roar.rpc(p.global_position)
	p._tick_roar(0.15)
	assert(q.knock.is_zero_approx())
	p._tick_roar(0.15)
	assert(q.knock.x > 0 and q.hp == hp and far.knock.is_zero_approx())
	a._drop_crown(Vector2.ZERO, true)
	assert(a._crown_obj.position == a._map.spawn_point)
	await process_frame
	a._crown_obj.grace = 0
	a._crown_claim(1)
	assert(p.roar_cd > 0)
	a._add_crown_score(1, 44.1)
	assert(a.final_hunt and not a._over)
	if "--bounty" in OS.get_cmdline_user_args():
		a._score[q.peer_id] = a._cfg.score_limit - a._cfg.crown_bounty
		a._on_fragged(p, q.peer_id, "hit")
		assert(a._over and a._winner == q.peer_id)
		print("PASS bounty")
		quit()
		return
	a._score[q.peer_id] = 44.8
	a._finish_regulation()
	await process_frame
	assert(a.finalists.size() == 2 and a._crown == 0)
	a._crown_obj.grace = 0
	a._crown_claim(far.peer_id)
	assert(a._crown == 0)
	a._crown_claim(1)
	a._tick_crown(2.9)
	assert(not a._over)
	a._drop_crown(p.position)
	await process_frame
	a._crown_obj.grace = 0
	a._crown_claim(q.peer_id)
	assert(a.overtime_hold == 0)
	a._tick_crown(3.01)
	assert(a._over and a._winner == q.peer_id)
	print("PASS roar, recovery, hunt and overtime")
	quit()

func network(net: Node) -> void:
	await scene_changed
	while not current_scene or not current_scene.get("_running"):
		await process_frame
	var a := current_scene
	assert(a._cm and net.arena == 1)
	if net.local_id() == 1:
		a._crown_spawn_in = INF
		a._net_crown.rpc(1, Vector2.INF, 0.0)
		a._add_crown_score(1, 44.0)
		a._players[1]._net_roar.rpc(a._players[1].global_position)
	while not a.final_hunt or a._players[1].roar_cd <= 0:
		await process_frame
	if net.local_id() == 1:
		await create_timer(1.0).timeout
		for id in a._players:
			a._score[id] = 46.0
			a._crown_points.rpc(id, 46)
		a._finish_regulation()
		await create_timer(1.2).timeout
		a._crown_claim(1)
	while not a._over:
		await process_frame
	assert(a._winner == 1 and a.finalists.size() == 2 and int(a._score[1]) == 46)
	print("PASS Crown network ", net.local_id())
	await create_timer(0.6 if net.local_id() == 1 else 0.2).timeout
	quit()
