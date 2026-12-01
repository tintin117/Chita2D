class_name DraftRounds extends Node
## Draft Rounds on top of the PvP match. Camps and personal bosses run in private yards.
## and then one fight (everyone against everyone, on the arena). Every round ends in a shop; after a fight each survivor first picks a big
## reward. Players carry match HP: placing below first in a fight takes it, dying to creeps takes a little, at 0 you are
## out and watch, and the last side with HP wins.
## The host runs phases, match HP and enemies. Players send builds during shops. The host shops for bots.

enum Phase { WAIT, CREEPS, FIGHT, SHOP, DONE }
const END_DELAY := 1.5     ## after the last side (or creep) falls: lets a trade land and the last blow be seen
const SHOP_MIN := 2.0      ## shortest shop, so the last round's blasts burn out
const SHOP_GRACE := 3.0    ## the host waits this long past the shop clock for a slow peer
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
var _builds := {}                ## host: peer -> the last build that player sent
var _bots := {}                  ## host: peer -> Draft.Shop
var _pool_builds := {}           ## every peer: equipped draft skills/ults by player
var _boss_clears := {}           ## host: whose personal boss died this round
var _arena_bag: Array[int] = []
var _upcoming_arena := -1
var _active_arena := 0
var _persistent_nodes := {}
var _ready_peers := {}           ## host: peers done shopping
var _out: Array[int] = []        ## host: sides knocked out this fight, first one first
var _kills_before := {}
var _clock := 0.0                ## host: seconds left in a round, seconds spent in a shop
var _shop_time := 0.0            ## host: this shop's length
var _over_in := INF
var _next_creep := 1
var _sync_in := 0.0

func _ready() -> void:
	shop.rng.randomize()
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
	_net_opening_shop.rpc(_roll_arena())

@rpc("authority", "call_local", "reliable")
func _net_opening_shop(next_arena: int) -> void:
	_upcoming_arena = next_arena
	for node: Node in arena.get_children() + arena._map.get_children():
		if node not in arena._map._owned:
			_persistent_nodes[node.get_instance_id()] = true
	phase = Phase.SHOP
	_clock = 0.0
	_shop_time = arena._cfg.shop_time
	arena._time_left = _shop_time
	arena._set_players_active(false)
	shop.open_starting_shop()
	shop_ui.open("Choose your starting build", Draft.START_GOLD)

func _roll_arena() -> int:
	if _arena_bag.is_empty():
		for i in Arenas.DRAFT.size():
			_arena_bag.append(i)
		_arena_bag.shuffle()
		if _arena_bag.back() == _upcoming_arena:
			_arena_bag.reverse()
	return _arena_bag.pop_back()

func next_arena_notice() -> String:
	var fight_round := round_no + 1
	while not Draft.is_fight(fight_round):
		fight_round += 1
	return "NEXT PvP MAP  ·  %s  ·  ROUND %d" % [Arenas.draft_name(_upcoming_arena), fight_round]

func start_next() -> void:
	var number := round_no + 1
	_boss_clears.clear()
	var builds := {}
	for id: int in arena._players:
		if arena._players[id].ai != null and not _bots.has(id):
			_bots[id] = Draft.Shop.new()
			_bots[id].rng.randomize()
			_bots[id].open_starting_shop()
			_bots[id].auto_buy()
		builds[id] = _bots[id].build if _bots.has(id) else _builds.get(id, {})
	_net_round.rpc(number, builds, [] if Draft.is_fight(number) else _roll_creeps(number), _upcoming_arena)
	_publish_skill_pool()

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
	_kills_before = arena._kills.duplicate()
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
		p.apply_build(Draft.sanitize(builds.get(id, {}), false), level, Draft.relic_rank_for_round(number))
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
	var gold: int = Draft.CREEP_GOLD[e.kind]
	var peer := e.pen_of   # only the yard's owner can have killed it
	if multiplayer.is_server() and e.kind == "boss":
		_boss_clears[peer] = true
	e.die()
	var p: Player = arena._players.get(peer)
	if p == null:
		return
	p.float_text("+%d gold" % gold, ArenaUi.GOLD)
	if peer == Net.local_id():
		shop.gold += gold
		Sfx.play("coin", Vector2.INF, -6.0)
		if e.kind == "boss":
			p.float_text("RELIC EARNED", Draft.color("r:second_wind"), 24)
			Sfx.play("crown")
		elif not creeps.is_empty() and creeps.values().all(func(c: Enemy) -> bool: return c.pen_of != peer):
			arena._say("Your camp is clear.   Waiting for the others", 1.6)
	if multiplayer.is_server() and _bots.has(peer):
		_bots[peer].gold += gold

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
		var everyone: bool = arena._players.keys().all(
			func(id: int) -> bool: return not alive(id) or arena._players[id].ai != null or _ready_peers.has(id))
		if (_clock >= SHOP_MIN and everyone) or _clock >= _shop_time + SHOP_GRACE:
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
	var tiers := {}      # fight only: how good each survivor's reward is
	var won := {}
	var headline: String
	if fight:
		var order := _fight_order(standing)
		for id: int in before:
			var place := order.size() - order.find(side(id))   # 1 = winner
			var loss := Draft.fight_loss(place, order.size(), Draft.cycle_of(round_no))
			losses[id] = roundi(12.0 * (place - 1) / maxi(order.size() - 1, 1)) if round_no < Draft.BOSS_EVERY else loss
			tiers[id] = Draft.reward_tier(place, order.size())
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
	var ranked: Array = after.keys()
	ranked.sort_custom(func(a: int, b: int) -> bool: return after[a] > after[b])
	var income := {}
	for id: int in after:
		if after[id] <= 0:
			continue
		var behind := ranked.find(id)
		income[id] = Draft.income(arena._kills[id] - int(_kills_before.get(id, 0)), won.has(id), behind) if fight \
			else Draft.creep_income(behind, round_no)
	var next_arena := _roll_arena() if fight else _upcoming_arena
	_net_round_end.rpc(headline, after, places, income, tiers, _boss_clears.keys(), next_arena)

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
func _net_round_end(headline: String, after: Dictionary, places: Dictionary, income: Dictionary, tiers: Dictionary, boss_clears: Array, next_arena: int) -> void:
	var fight := Draft.is_fight(round_no)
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
	phase = Phase.SHOP
	_clock = 0.0
	_shop_time = arena._cfg.reward_time if fight or not boss_clears.is_empty() else arena._cfg.shop_time
	arena._time_left = _shop_time
	var level := Draft.level_for_round(round_no + 1)
	if level > Draft.level_for_round(round_no):
		headline += "  ·  Level %d" % level
		if level in [4, 8]:
			headline += "  ·  Double skill growth"
	Sfx.play("coin")
	shop.skill_demand = _skill_demand(Net.local_id())
	if multiplayer.is_server():
		_ready_peers.clear()
		for id: int in income:
			if _bots.has(id) and arena._players.has(id):
				_bots[id].skill_demand = _skill_demand(id)
				_bots[id].payday(income[id])
				if id in boss_clears:
					_bots[id].offer_relics()
					_bots[id].auto_reward()
				elif tiers.has(id):
					_bots[id].offer_rewards(tiers[id])
					_bots[id].auto_reward()
				_bots[id].auto_buy()
		_publish_skill_pool()
	var me := Net.local_id()
	if income.has(me):
		shop.payday(income[me])
		if me in boss_clears:
			shop.offer_relics()
		elif tiers.has(me):
			shop.offer_rewards(tiers[me])
		elif Draft.is_boss(round_no):
			headline = "Boss survived · no relic earned"
		shop_ui.open(headline, income[me])
	else:
		arena._say("You are out.  Watching the rest." if places.has(me) else headline, 2.5)

## Spells are siblings of fighters or direct children of the match scene.
func _clear_round_effects() -> void:
	for node: Node in arena.get_children() + arena._map.get_children():
		if not _persistent_nodes.has(node.get_instance_id()) and node not in arena._map._owned:
			node.queue_free()

## Host only: the last side with match HP wins.
func _end_match() -> void:
	var left := alive_sides()
	var winner := 0
	for id: int in arena._players:
		if left.has(side(id)) and alive(id) and (winner == 0 or health[id] > health[winner]):
			winner = id
	arena._end.rpc(winner, arena._teams.get(winner, -1))

# --- buying

## Intermission purchases update the pool without marking the player ready.
func bought() -> void:
	if phase == Phase.SHOP:
		_submit_build.rpc_id(1, Net.local_id(), shop.build, false)

## The local player is done shopping.
func submit() -> void:
	if phase == Phase.SHOP:
		shop.auto_reward()   # a reward nobody picked before the clock ran out
		_submit_build.rpc_id(1, Net.local_id(), shop.build, true)

func _may_shop(peer: int) -> bool:
	if not multiplayer.is_server() or not alive(peer):
		return false
	var sender := multiplayer.get_remote_sender_id()
	return sender == 0 or sender == peer or Net.solo   # a peer can only shop for its own player

@rpc("any_peer", "call_local", "reliable")
func _submit_build(peer: int, build: Dictionary, ready: bool) -> void:
	if phase != Phase.SHOP or not _may_shop(peer) or _ready_peers.has(peer):
		return
	var checked := Draft.sanitize(build, false)
	var previous := Draft.owned_of_kind(_builds.get(peer, {}), "r")
	var relic := Draft.owned_of_kind(checked, "r")
	if relic != previous and (not Draft.is_boss(round_no) or not _boss_clears.has(peer) or relic == ""):
		checked.erase(relic)
		if previous != "":
			checked[previous] = 1
	_builds[peer] = checked
	if ready:
		_ready_peers[peer] = true
	_publish_skill_pool()

func _publish_skill_pool() -> void:
	var equipped := {}
	for id: int in arena._players:
		if not alive(id):
			continue
		var build: Dictionary = _bots[id].build if _bots.has(id) else _builds.get(id, {})
		var skills := {}
		for id_in_build: String in build:
			if Draft.kind(id_in_build) in ["s", "u"]:
				skills[id_in_build] = build[id_in_build]
		equipped[id] = skills
	if equipped != _pool_builds:
		_net_skill_pool.rpc(equipped)

@rpc("authority", "call_local", "reliable")
func _net_skill_pool(equipped: Dictionary) -> void:
	_pool_builds = equipped
	shop.skill_demand = _skill_demand(Net.local_id())

func _skill_demand(peer: int) -> Dictionary:
	var demand := {}
	for other: int in _pool_builds:
		if other == peer or not alive(other):
			continue
		for id: String in _pool_builds[other]:
			demand[id] = int(demand.get(id, 0)) + int(_pool_builds[other][id])
	return demand
