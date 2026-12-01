class_name DraftRounds extends Node
## Draft Rounds on top of the PvP match. Camps and personal bosses run in private yards.
## Between encounters, surviving players shop. Boss clearers first pick a relic.
## The host owns combat settlement and the shared draft inventory.

enum Phase { WAIT, CREEPS, FIGHT, SHOP, DONE }
const END_DELAY := 1.5     ## after the last side (or creep) falls: lets a trade land and the last blow be seen
const RELIC_TIME := 8.0
const SHOP_MIN := 2.0      ## shortest shop, so the last round's blasts burn out
const CREEP_SYNC := 0.05   ## seconds between creep position / health updates
const SYNC_BATCH := 40     ## creeps per update packet, to stay under one network packet
const YARD_START := Vector2(-380.0, 0.0)   ## where a player starts in their creep yard, from its centre
const YARD_CAMP := Vector2(200.0, 0.0)     ## the middle of the yard's creeps, from its centre
const CAMP_SPREAD := Vector2(30.0, 110.0)   ## min / max px from the camp centre to each creep
const CREEP_WAKE := 1.0    ## seconds at the start of a round before creeps come for you
const CAM_CUT := 2000.0    ## a camera this far from whom it follows (another space) cuts there instead of panning

var arena: Node                  ## the match
var shop := Draft.Shop.new()     ## the local player's
var shop_ui := DraftShop.new()
var phase := Phase.WAIT
var round_no := 0
var health := {}                 ## peer -> match HP, the same on every peer
var creeps := {}                 ## id -> Enemy; the host simulates them, other peers hold puppets
var pens := {}                   ## peer -> CreepPen, their creep yard; the same on every peer
var _pool := preload("res://scripts/draft_pool.gd").new()
var pool_counts := {}
var _shop_epoch := 0
var _relic_window := false
var _shop_heading := ""
var _shop_income := {}
var _camp_clears := {}
var _round_start_health := {}
var draft_metrics := {"rounds": {}, "purchases": [], "rerolls": 0, "pool_blocked": 0, "equip_blocked": 0}
var _boss_clear_times := {}
var _boss_clears := {}           ## host: whose personal boss died this round
var _arena_bag: Array[int] = []
var _upcoming_arena := -1
var _active_arena := 0
var _persistent_nodes := {}
var _ready_peers := {}           ## host: peers done shopping
var _out: Array[int] = []        ## host: sides knocked out this fight, first one first
var _clock := 0.0                ## host: seconds left in a round, seconds spent in a shop
var _shop_time := 0.0            ## host: this shop's length
var _over_in := INF
var _next_creep := 1
var _sync_in := 0.0

func _ready() -> void:
	shop_ui.rounds = self
	for id: int in arena._players:
		health[id] = Draft.MATCH_HP
		arena._score[id] = Draft.MATCH_HP
	var ids: Array = arena._players.keys()
	ids.sort()   # every peer seats the yards alike
	for i in ids.size():
		var pen := CreepPen.new()
		pen.name = "Yard%d" % ids[i]
		arena._map.add_child(pen)
		pen.build_yard(i)
		pens[ids[i]] = pen

func label() -> String:
	if round_no == 0:
		return "Opening draft"
	var title := "BOSS" if Draft.is_boss(round_no) else ("FIGHT" if Draft.is_fight(round_no) else "CAMP")
	return "Round %d  %s" % [round_no, title]

## Still in the match: present, with match HP left.
func alive(id: int) -> bool:
	return arena._players.has(id) and health.get(id, 0) > 0

## Who fights together: the team in a team match, else the player alone.
func side(id: int) -> int:
	return arena._teams[id] if arena._tdm else id

func alive_sides() -> Array:
	var out := {}
	for id: int in arena._players:
		if alive(id):
			out[side(id)] = true
	return out.keys()

## Where each player starts a fight (round `number`); the spots rotate.
func start_spots(number: int) -> Dictionary:
	var ids: Array = arena._players.keys()
	ids.sort_custom(func(a: int, b: int) -> bool: return arena._players[a].player_index < arena._players[b].player_index)
	var seats := [0, 0]
	var out := {}
	for i in ids.size():
		var p: Player = arena._players[ids[i]]
		var points: Array[Vector2] = arena.team_points(arena._map.spawn_points, p.team)
		var seat := i
		if p.team >= 0:
			seat = seats[p.team]
			seats[p.team] += 1
		out[ids[i]] = points[(seat + number - 1) % points.size()]
	return out

## Host only.
func begin() -> void:
	_pool.setup(arena._players.keys())
	_net_opening_shop.rpc(_roll_arena())
	var income := {}
	for peer: int in _pool.shops:
		income[peer] = Draft.START_GOLD
	_open_intermission("Choose your starting build", income, [])

@rpc("authority", "call_local", "reliable")
func _net_opening_shop(next_arena: int) -> void:
	_upcoming_arena = next_arena
	for node: Node in arena.get_children() + arena._map.get_children():
		if node not in arena._map._owned:
			_persistent_nodes[node.get_instance_id()] = true

func _roll_arena() -> int:
	if _arena_bag.is_empty():
		for i in Arenas.DRAFT.size():
			_arena_bag.append(i)
		_arena_bag.shuffle()
		if _arena_bag.back() == _upcoming_arena:
			_arena_bag.reverse()
	return _arena_bag.pop_back()

func next_round_notice() -> String:
	var next := round_no + 1
	var encounter := "Personal boss" if Draft.is_boss(next) else ("Camp" if Draft.is_camp(next) else Arenas.draft_name(_upcoming_arena))
	var text := "Next · Round %d · %s" % [next, encounter]
	if next < Draft.BOSS_EVERY:
		text += "   |   First boss in %d rounds" % (Draft.BOSS_EVERY - next)
	return text

func start_next() -> void:
	var number := round_no + 1
	_boss_clears.clear()
	_boss_clear_times.clear()
	_camp_clears.clear()
	_round_start_health.clear()
	var builds := {}
	for id: int in _pool.shops:
		if alive(id):
			builds[id] = _pool.shops[id].build
			_round_start_health[id] = health[id]
	_net_round.rpc(number, builds, [] if Draft.is_fight(number) else _roll_creeps(number), _upcoming_arena)

## Host only: each player still in gets the round's wave in their own yard. Entries are [id, kind, position, owner].
func _roll_creeps(number: int) -> Array:
	var out := []
	for peer: int in pens:
		if not alive(peer):
			continue
		for kind: String in Draft.creep_wave(number):
			var off := Vector2.ZERO if kind == "boss" else Vector2.from_angle(randf() * TAU) * randf_range(CAMP_SPREAD.x, CAMP_SPREAD.y)
			out.append([_next_creep, kind, pens[peer].spawn_point + YARD_CAMP + off, peer])
			_next_creep += 1
	return out

@rpc("authority", "call_local", "reliable")
func _net_round(number: int, builds: Dictionary, wave: Array, layout: int) -> void:
	var creep_round := not Draft.is_fight(number)
	phase = Phase.CREEPS if creep_round else Phase.FIGHT
	round_no = number
	arena._pickup_timer = arena._cfg.first_pickup
	shop_ui.close()
	_out.clear()
	_over_in = INF
	_clock = arena._cfg.boss_time if Draft.is_boss(number) else (arena._cfg.creep_time if creep_round else arena._cfg.round_time)
	_clear_creeps()
	if not creep_round and layout != _active_arena:
		arena._map.generate_draft_arena(Arenas.DRAFT[layout])
		_active_arena = layout
	var spots := start_spots(number)
	for id: int in spots:
		var p: Player = arena._players[id]
		if not alive(id):
			_bench(p)
			continue
		p.no_respawn = true
		p.pvp_off = creep_round
		var level := Draft.level_for_round(number)
		p.apply_build(Draft.sanitize(builds.get(id, {}), false), level)
		var space: WorldMap = pens[id] if creep_round else arena._map
		p.water_check = space.is_water
		p.ground_check = space.off_ground
		if p.ai:
			p.ai.enter(space)
		p._net_respawn(pens[id].spawn_point + YARD_START if creep_round else spots[id])   # every peer runs this
		p.begin_draft_combat()
		p.set_physics_process(true)
	for c: Array in wave:
		_spawn_creep(c[0], c[1], c[2], c[3], number)
	_follow(arena._players.get(Net.local_id()))
	arena._time_left = _clock
	if creep_round:
		arena._say("BOSS!  Clear your yard for a relic" if Draft.is_boss(number) else "ROUND %d  CAMP" % number, 1.6)
	else:
		arena._say("FIGHT!  ·  %s" % Arenas.draft_name(layout), 1.6)
	Sfx.play("fight")

## Out of the match: lies unseen where it is while the others play on.
func _bench(p: Player) -> void:
	p.down = true
	p.visible = false
	p.set_physics_process(false)

# --- creeps

func _spawn_creep(id: int, kind: String, pos: Vector2, peer: int, number: int) -> void:
	var e := Enemy.new()
	e.name = "creep%d" % id
	e.kind = kind
	e.position = pos
	e.pen_of = peer
	e.hp_mult = Draft.creep_hp_mult(number)
	e.damage_mult = Draft.creep_damage_mult(number)
	e.wake_delay = CREEP_WAKE
	e.died.connect(func(_e: Enemy) -> void: _net_creep_died.rpc(id))
	e.winding.connect(func(_e: Enemy, dir: Vector2, move: String) -> void: _net_creep_windup.rpc(id, dir, move))
	arena._map.add_child(e)
	creeps[id] = e

func _clear_creeps() -> void:
	for e: Enemy in creeps.values():
		e.remove_from_group("enemies")
		e.down = true
		e.queue_free()
	creeps.clear()

@rpc("authority", "call_local", "reliable")
func _net_creep_died(id: int) -> void:
	var e: Enemy = creeps.get(id)
	if e == null:
		return
	creeps.erase(id)
	var peer := e.pen_of
	if multiplayer.is_server():
		if e.kind == "boss":
			_boss_clears[peer] = true
			_boss_clear_times[peer] = float(arena._cfg.boss_time) - maxf(_clock, 0.0)
		elif not creeps.values().any(func(other: Enemy) -> bool: return other.pen_of == peer):
			_camp_clears[peer] = true
	e.die()
	var p: Player = arena._players.get(peer)
	if p != null and peer == Net.local_id() and e.kind == "boss":
		p.float_text("RELIC EARNED", Draft.color("r:second_wind"), 24)

@rpc("authority", "call_remote", "reliable")
func _net_creep_windup(id: int, dir: Vector2, move: String) -> void:
	var e: Enemy = creeps.get(id)
	if e:
		e.windup(dir, move)

@rpc("authority", "call_remote", "unreliable_ordered")
func _net_creeps(ids: PackedInt32Array, positions: PackedVector2Array, hps: PackedInt32Array) -> void:
	for i in ids.size():
		var e: Enemy = creeps.get(ids[i])
		if e:
			e.sync_state(positions[i], hps[i])

func _sync_creeps(delta: float) -> void:
	_sync_in -= delta
	if _sync_in > 0.0 or creeps.is_empty():
		return
	_sync_in = CREEP_SYNC
	var all := creeps.keys()
	for first in range(0, all.size(), SYNC_BATCH):
		var ids := PackedInt32Array()
		var positions := PackedVector2Array()
		var hps := PackedInt32Array()
		for id: int in all.slice(first, first + SYNC_BATCH):
			ids.append(id)
			positions.append(creeps[id].position)
			hps.append(creeps[id].hp)
		_net_creeps.rpc(ids, positions, hps)

# --- the loop

func _process(delta: float) -> void:
	if arena._over:
		shop_ui.close()
		return
	var me: Player = arena._players.get(Net.local_id())
	_follow(me)
	if not multiplayer.is_server():
		return
	if _pool.remove_departed(arena._players.keys().filter(alive)) and phase == Phase.SHOP:
		_publish_pool()
	if alive_sides().size() <= 1:   # the last round (or a player leaving) left one side with match HP
		_end_match()
		return
	if phase == Phase.CREEPS or phase == Phase.FIGHT:
		var standing := {}   # side -> somebody of it still up
		for id: int in arena._players:
			if alive(id):
				standing[side(id)] = standing.get(side(id), false) or not arena._players[id].down
		for s: int in standing:
			if not standing[s] and s not in _out:
				_out.append(s)
		var up := standing.values().count(true)
		var over: bool = up <= 1 if phase == Phase.FIGHT else _camps_done()
		if phase == Phase.CREEPS:
			_sync_creeps(delta)
		_clock -= delta
		if _over_in == INF and over:
			_over_in = END_DELAY
		_over_in -= delta
		if _over_in <= 0.0 or _clock <= 0.0:
			_finish_round(standing)
	elif phase == Phase.SHOP:
		_clock += delta
		var everyone: bool = _pool.shops.keys().all(func(id: int) -> bool: return _ready_peers.has(id))
		if (_clock >= SHOP_MIN and everyone) or _clock >= _shop_time:
			if _relic_window:
				for state: Draft.Shop in _pool.shops.values():
					state.rewards.clear()
				_open_intermission(_shop_heading, _shop_income, [])
			else:
				for id: int in _pool.shops:
					if not _ready_peers.has(id):
						_pool.close_shop(id)
				phase = Phase.WAIT
				start_next()

## True once every player still in has cleared their yard or is down.
func _camps_done() -> bool:
	var busy := creeps.values().map(func(e: Enemy) -> int: return e.pen_of)
	return arena._players.keys().all(
		func(id: int) -> bool: return not alive(id) or arena._players[id].down or id not in busy)

## True while the players are in their creep yards (and in the shop after): the arena radar has nothing to show then.
func in_yards() -> bool:
	return round_no > 0 and not Draft.is_fight(round_no)

## The camera stays on the local player. Out of the match, or down in a fight, it follows somebody still playing.
func _follow(me: Player) -> void:
	var cam := get_tree().get_first_node_in_group("camera") as GameCamera
	if cam == null or me == null:
		return
	var who := me
	if not alive(me.peer_id) or (phase == Phase.FIGHT and me.down):
		who = cam.target as Player
		if who == null or who == me or not alive(who.peer_id) or who.down:
			var up: Array = arena._players.values().filter(
				func(p: Player) -> bool: return alive(p.peer_id) and not p.down)
			if up.is_empty():
				return
			who = up[0]
	var cut := cam.global_position.distance_to(who.global_position) > CAM_CUT
	cam.target = who
	if cut:
		cam.global_position = who.global_position
		cam.reset_physics_interpolation()

## Host only: the match HP the round cost, the gold it paid, and on to the shop.
func _finish_round(standing: Dictionary) -> void:
	var fight := phase == Phase.FIGHT
	phase = Phase.WAIT
	var before := {}
	for id: int in arena._players:
		if alive(id):
			before[id] = health[id]
	var losses := {}
	var won := {}
	var headline: String
	if fight:
		var order := _fight_order(standing)
		for id: int in before:
			var place := order.size() - order.find(side(id))   # 1 = winner
			var loss := Draft.fight_loss(place, order.size(), Draft.cycle_of(round_no))
			losses[id] = roundi(12.0 * (place - 1) / maxi(order.size() - 1, 1)) if round_no < Draft.BOSS_EVERY else loss
			if place == 1:
				won[id] = true
		headline = "%s wins the fight" % _side_name(won.keys()[0]) if not won.is_empty() else "The fight is over"
	else:
		for id: int in before:
			if arena._players[id].down and not Draft.is_boss(round_no):
				losses[id] = Draft.CREEP_DEATH_LOSS
		headline = "Boss round complete" if Draft.is_boss(round_no) else ("Creeps cleared" if creeps.is_empty() else "Creep round over")
	var after := Draft.settle(before, losses)
	var places := Draft.placings(before, after)
	var starting: Array = _round_start_health.values()
	starting.sort()
	var median := 0.0
	if not starting.is_empty():
		@warning_ignore("integer_division")
		var middle := starting.size() / 2
		median = (starting[middle] + starting[middle - (1 if starting.size() % 2 == 0 else 0)]) / 2.0
	var income := {}
	for id: int in after:
		if after[id] > 0:
			income[id] = Draft.BASE_INCOME + (Draft.CAMP_CLEAR_GOLD if _camp_clears.has(id) else 0)
			if fight and _round_start_health.get(id, 0) < median:
				income[id] += Draft.TRAILING_GOLD
	var recap := {"before": before, "after": after, "boss_clears": _boss_clear_times.duplicate(), "builds": {}, "ult_casts": {}, "first_ult_seconds": {}}
	for id: int in _pool.shops:
		recap.builds[id] = _pool.shops[id].build.duplicate()
		if arena._players.has(id):
			recap.ult_casts[id] = arena._players[id].draft_ult_casts
			recap.first_ult_seconds[id] = arena._players[id].draft_first_ult_seconds
	draft_metrics.rounds[round_no] = recap
	var next_arena := _roll_arena() if fight else _upcoming_arena
	_net_round_end.rpc(after, places, next_arena)
	_pool.remove_departed(income.keys())
	if alive_sides().size() <= 1:
		return
	for id: int in income:
		_pool.shops[id].gold += income[id]
	_open_intermission(headline, income, _boss_clears.keys().filter(alive))

## Sides of this fight, worst first: knocked out in order, then the survivors by health.
func _fight_order(standing: Dictionary) -> Array:
	var left := {}
	for id: int in arena._players:
		var p: Player = arena._players[id]
		if alive(id) and not p.down:
			left[side(id)] = left.get(side(id), 0.0) + float(p.hp) / maxf(p.max_hp, 1.0)
	var survivors: Array = left.keys()
	survivors.sort_custom(func(a: int, b: int) -> bool: return left[a] < left[b])
	var order: Array = _out.filter(func(s: int) -> bool: return standing.has(s) and s not in survivors)
	order.append_array(survivors)
	return order

func _side_name(id: int) -> String:
	if arena._tdm:
		return "%s team" % Net.TEAM_NAMES[arena._teams.get(id, 0)]
	return arena._name_of(id)

@rpc("authority", "call_local", "reliable")
func _net_round_end(after: Dictionary, places: Dictionary, next_arena: int) -> void:
	_upcoming_arena = next_arena
	for id: int in after:
		health[id] = maxi(after[id], 0)
		arena._score[id] = health[id]
	for id: int in places:
		arena._score[id] = -places[id]   # out: ranked behind everyone with HP, by finishing place (the HUD reads "OUT")
	_clear_creeps()
	for id: int in arena._pickups.keys():
		arena._net_despawn_pickup(id)
	_clear_round_effects()
	arena._set_players_active(false)
	for id: int in places:
		if arena._players.has(id):
			_bench(arena._players[id])
			arena._feed.add("%s is out" % arena._name_of(id), arena._color_of(id))
	shop_ui.close()
	if alive_sides().size() <= 1:
		phase = Phase.DONE
		return
	phase = Phase.WAIT
	if places.has(Net.local_id()):
		arena._say("You are out. Watching the rest.", 2.5)

## Spells are siblings of fighters or direct children of the match scene.
func _clear_round_effects() -> void:
	for node: Node in arena.get_children() + arena._map.get_children():
		if not _persistent_nodes.has(node.get_instance_id()) and node not in arena._map._owned:
			node.queue_free()

## Host only: the last side with match HP wins.
func _end_match() -> void:
	var left := alive_sides()
	if "--draft-metrics" in OS.get_cmdline_user_args():
		print("DRAFT_METRICS ", JSON.stringify(draft_metrics))
	var winner := 0
	for id: int in arena._players:
		if left.has(side(id)) and alive(id) and (winner == 0 or health[id] > health[winner]):
			winner = id
	arena._end.rpc(winner, arena._teams.get(winner, -1))


# --- host-owned intermissions

func _open_intermission(headline: String, income: Dictionary, clearers: Array) -> void:
	_shop_heading = headline
	_shop_income = income
	_ready_peers.clear()
	_clock = 0.0
	_shop_epoch += 1
	_relic_window = not clearers.is_empty()
	_shop_time = RELIC_TIME if _relic_window else float(arena._cfg.shop_time)
	if _relic_window:
		_pool.deal_relics(clearers)
	else:
		_pool.deal_shop(_pool.shops.keys(), round_no == 0)
		for state: Draft.Shop in _pool.shops.values():
			_record_shelf(state)
	_net_intermission.rpc(_shop_epoch, _relic_window, _shop_time)
	for peer: int in _pool.shops:
		var state: Draft.Shop = _pool.shops[peer]
		if arena._players[peer].ai != null:
			if _relic_window:
				for index in state.rewards.size():
					if _pool.claim(peer, index):
						_record_purchase(peer, Draft.owned_of_kind(state.build, "r"))
						break
				state.rewards.clear()
			else:
				_bot_shop(peer, state)
				_pool.close_shop(peer)
			_ready_peers[peer] = true
		elif _relic_window and state.rewards.is_empty():
			_ready_peers[peer] = true
		else:
			_send_shop(peer, headline, income.get(peer, 0))
	_publish_pool()

@rpc("authority", "call_local", "reliable")
func _net_intermission(epoch: int, relic_window: bool, seconds: float) -> void:
	_shop_epoch = epoch
	_relic_window = relic_window
	phase = Phase.SHOP
	arena._time_left = seconds
	shop_ui.close()

func _send_shop(peer: int, headline := "", income := 0) -> void:
	var state: Draft.Shop = _pool.shops[peer]
	_net_shop_state.rpc_id(peer, _shop_epoch, state.gold, state.build, state.offers, state.locked, state.rewards,
		_ready_peers.has(peer), headline, income)

@rpc("authority", "call_local", "reliable")
func _net_shop_state(epoch: int, gold: int, build: Dictionary, offers: Array, locked: Array,
		rewards: Array, ready: bool, headline: String, income: int) -> void:
	if epoch != _shop_epoch:
		return
	shop.gold = gold
	shop.build = build.duplicate()
	shop.offers.assign(offers)
	shop.locked.assign(locked)
	shop.rewards.assign(rewards)
	if headline != "":
		shop_ui.open(headline, income)
	else:
		shop_ui.refresh(ready)

func _publish_pool() -> void:
	_net_pool.rpc(_pool.counts())

@rpc("authority", "call_local", "reliable")
func _net_pool(counts: Dictionary) -> void:
	pool_counts = counts
	shop_ui.refresh_pool()

func request_shop(action: String, index := -1, id := "", swap := "") -> void:
	_shop_action.rpc_id(1, _shop_epoch, action, index, id, swap)

@rpc("any_peer", "call_local", "reliable")
func _shop_action(epoch: int, action: String, index: int, id: String, swap: String) -> void:
	if not multiplayer.is_server() or phase != Phase.SHOP or epoch != _shop_epoch or _clock >= _shop_time:
		return
	var peer := multiplayer.get_remote_sender_id()
	if peer == 0:
		peer = Net.local_id()
	if not alive(peer) or not _pool.shops.has(peer) or _ready_peers.has(peer) or arena._players[peer].ai != null:
		return
	var state: Draft.Shop = _pool.shops[peer]
	if _relic_window:
		if action == "claim" and index >= 0 and index < state.rewards.size() and state.rewards[index].id == id:
			if not _pool.claim(peer, index):
				return
			_record_purchase(peer, id)
		elif action != "ready":
			return
		state.rewards.clear()
		_ready_peers[peer] = true
	elif action == "ready":
		_pool.close_shop(peer)
		_ready_peers[peer] = true
	elif action == "reroll":
		if not _pool.reroll(peer, round_no == 0):
			return
		draft_metrics.rerolls += 1
		_record_shelf(state)
	elif action == "restore" and id in [Draft.BONK, Draft.HOOK]:
		state.build.erase(Draft.owned_of_kind(state.build, Draft.kind(id)))
	elif index >= 0 and index < state.offers.size() and id != "" and state.offers[index] == id:
		if action == "buy":
			if Draft.kind(id) == "n" and Draft.runes(state.build).size() >= Draft.MAX_RUNES and swap == "":
				return
			if not state.buy(index, swap):
				return
			_record_purchase(peer, id)
		elif action == "lock":
			_pool.lock_offer(peer, index)
		else:
			return
	else:
		return
	_send_shop(peer)
	_publish_pool()

func _record_purchase(peer: int, id: String) -> void:
	draft_metrics.purchases.append({"round": round_no, "peer": peer, "item": id})

func _record_shelf(state: Draft.Shop) -> void:
	for id: String in state.offers:
		if id.is_empty():
			draft_metrics.pool_blocked += 1
		elif not Draft.can_take(state.build, id):
			draft_metrics.equip_blocked += 1

func _bot_shop(peer: int, state: Draft.Shop) -> void:
	for attempt in 2:
		while true:
			var best := -1
			var value := 0.0
			for i in state.offers.size():
				if not state.can_buy(i):
					continue
				var id := state.offers[i]
				var score := state._bot_score(id)
				if Draft.kind(id) in ["w", "s", "u"] and Draft.replaces(state.build, id) not in ["", Draft.HOOK, Draft.BONK]:
					score = 0.75 if state.gold >= 24 else 0.0
				if score > value:
					best = i
					value = score
			if best < 0:
				break
			var item := state.offers[best]
			if not state.buy(best, Draft.replaces(state.build, item) if Draft.kind(item) == "n" else ""):
				break
			_record_purchase(peer, item)
		if attempt == 0 and state.gold >= 14 and _pool.reroll(peer, round_no == 0):
			draft_metrics.rerolls += 1
			_record_shelf(state)
		else:
			break
