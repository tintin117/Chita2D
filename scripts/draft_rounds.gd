class_name DraftRounds extends Node
## Draft Rounds on top of the PvP match (scenes/pvp_match.gd adds this as "Rounds"). A cycle is Draft.CREEP_ROUNDS creep
## rounds (each player alone in a private yard, CreepPen, with creeps only they can fight; kills pay gold, B opens the shop)
## and then one fight (everyone against everyone, on the arena). Every round ends in a shop; after a fight each survivor first picks a big
## reward. Players carry match HP: placing below first in a fight takes it, dying to creeps takes a little, at 0 you are
## out and watch, and the last side with HP wins.
## The host runs the phases, the match HP and the creeps; every peer shops for itself and sends its build (at once in a
## creep round, else when ready); the host shops for the bots. The numbers and what is sold are in Draft.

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
const SHOP_KEY := KEY_B    ## opens the shop in a creep round (gamepad: Back)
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
	var n := maxi(round_no, 1)
	if Draft.is_fight(n):
		return "Cycle %d  FIGHT" % Draft.cycle_of(n)
	return "Cycle %d  %d/%d" % [Draft.cycle_of(n), Draft.step_of(n), Draft.CREEP_ROUNDS]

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
func start_next() -> void:
	var number := round_no + 1
	var builds := {}
	for id: int in arena._players:
		if arena._players[id].ai != null and not _bots.has(id):
			_bots[id] = Draft.Shop.new()
			_bots[id].rng.randomize()
			_bots[id].payday(Draft.START_GOLD)
			_bots[id].auto_buy()
		builds[id] = _bots[id].build if _bots.has(id) else _builds.get(id, {})
	_net_round.rpc(number, builds, [] if Draft.is_fight(number) else _roll_creeps(number))

## Host only: each player still in gets the round's wave in their own yard. Entries are [id, kind, position, owner].
func _roll_creeps(number: int) -> Array:
	var out := []
	for peer: int in pens:
		if not alive(peer):
			continue
		for kind: String in Draft.creep_wave(number):
			var off := Vector2.from_angle(randf() * TAU) * randf_range(CAMP_SPREAD.x, CAMP_SPREAD.y)
			out.append([_next_creep, kind, pens[peer].spawn_point + YARD_CAMP + off, peer])
			_next_creep += 1
	return out

@rpc("authority", "call_local", "reliable")
func _net_round(number: int, builds: Dictionary, wave: Array) -> void:
	var creep_round := not Draft.is_fight(number)
	phase = Phase.CREEPS if creep_round else Phase.FIGHT
	round_no = number
	shop_ui.close()
	_out.clear()
	_over_in = INF
	_clock = arena._cfg.creep_time if creep_round else arena._cfg.round_time
	_kills_before = arena._kills.duplicate()
	_clear_creeps()
	var spots := start_spots(number)
	for id: int in spots:
		var p: Player = arena._players[id]
		if not alive(id):
			_bench(p)
			continue
		p.no_respawn = true
		p.pvp_off = creep_round
		p.apply_build(Draft.sanitize(builds.get(id, {})))
		var space: WorldMap = pens[id] if creep_round else arena._map
		p.water_check = space.is_water
		p.ground_check = space.off_ground
		if p.ai:
			p.ai.enter(space)
		p._net_respawn(pens[id].spawn_point + YARD_START if creep_round else spots[id])   # every peer runs this
		p.set_physics_process(true)
	for c: Array in wave:
		_spawn_creep(c[0], c[1], c[2], c[3], number)
	_follow(arena._players.get(Net.local_id()))
	if number == 1:
		shop.payday(Draft.START_GOLD)
	arena._time_left = _clock
	if creep_round:
		var hint := "   B: shop" if alive(Net.local_id()) else ""
		arena._say("CREEPS  %d / %d%s" % [Draft.step_of(number), Draft.CREEP_ROUNDS, hint], 1.6)
	else:
		arena._say("FIGHT!   everyone against everyone", 1.6)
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
	e.die()
	var p: Player = arena._players.get(peer)
	if p == null:
		return
	p.float_text("+%d gold" % gold, ArenaUi.GOLD)
	if peer == Net.local_id():
		shop.gold += gold
		Sfx.play("coin", Vector2.INF, -6.0)
		shop_ui.refresh()
		if not creeps.is_empty() and creeps.values().all(func(c: Enemy) -> bool: return c.pen_of != peer):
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
	if me:
		me.ui_open = shop_ui.visible and shop_ui.live
	_follow(me)
	if not multiplayer.is_server() or round_no == 0:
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
			func(id: int) -> bool: return not alive(id) or _bots.has(id) or _ready_peers.has(id))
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
			losses[id] = Draft.fight_loss(place, order.size(), Draft.cycle_of(round_no))
			tiers[id] = Draft.reward_tier(place, order.size())
			if place == 1:
				won[id] = true
		headline = "%s wins the fight" % _side_name(won.keys()[0]) if not won.is_empty() else "The fight is over"
	else:
		for id: int in before:
			if arena._players[id].down:
				losses[id] = Draft.CREEP_DEATH_LOSS
		headline = "Creeps cleared" if creeps.is_empty() else "Creep round over"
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
			else Draft.creep_income(behind)
	_net_round_end.rpc(headline, after, places, income, tiers)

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
func _net_round_end(headline: String, after: Dictionary, places: Dictionary, income: Dictionary, tiers: Dictionary) -> void:
	var fight := Draft.is_fight(round_no)
	for id: int in after:
		health[id] = maxi(after[id], 0)
		arena._score[id] = health[id]
	for id: int in places:
		arena._score[id] = -places[id]   # out: ranked behind everyone with HP, by finishing place (the HUD reads "OUT")
	_clear_creeps()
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
	_shop_time = arena._cfg.reward_time if fight else arena._cfg.shop_time
	arena._time_left = _shop_time
	Sfx.play("coin")
	if multiplayer.is_server():
		_ready_peers.clear()
		for id: int in income:
			if _bots.has(id) and arena._players.has(id):
				_bots[id].payday(income[id])
				if tiers.has(id):
					_bots[id].offer_rewards(tiers[id])
					_bots[id].auto_reward()
				_bots[id].auto_buy()
	var me := Net.local_id()
	if income.has(me):
		shop.payday(income[me])
		if tiers.has(me):
			shop.offer_rewards(tiers[me])
		shop_ui.open(headline, income[me])
	else:
		arena._say("You are out.  Watching the rest." if places.has(me) else headline, 2.5)

## Host only: the last side with match HP wins.
func _end_match() -> void:
	var left := alive_sides()
	var winner := 0
	for id: int in arena._players:
		if left.has(side(id)) and alive(id) and (winner == 0 or health[id] > health[winner]):
			winner = id
	arena._end.rpc(winner, arena._teams.get(winner, -1))

# --- buying

## The shop opens and closes on its key in a creep round (_input, so a focused button cannot swallow it). Space also
## closes it: somebody reaching for a dash must not buy the focused card.
func _input(event: InputEvent) -> void:
	if phase != Phase.CREEPS or arena._over or ChatBox.typing or arena._match_menu.visible or not alive(Net.local_id()):
		return
	var toggle: bool = (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == SHOP_KEY) \
		or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_BACK)
	var leave: bool = event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and event.keycode == KEY_SPACE)
	if toggle and not shop_ui.visible:
		shop_ui.open_live()
	elif toggle or (shop_ui.visible and leave):
		shop_ui.close()
	else:
		return
	get_viewport().set_input_as_handled()

## The local player bought or rerolled in a creep round: the new build counts at once.
func bought() -> void:
	if phase == Phase.CREEPS:
		_submit_live.rpc_id(1, Net.local_id(), shop.build)

## The local player is done shopping.
func submit() -> void:
	if phase == Phase.SHOP:
		shop.auto_reward()   # a reward nobody picked before the clock ran out
		_submit_build.rpc_id(1, Net.local_id(), shop.build)

func _may_shop(peer: int) -> bool:
	if not multiplayer.is_server() or not alive(peer):
		return false
	var sender := multiplayer.get_remote_sender_id()
	return sender == 0 or sender == peer or Net.solo   # a peer can only shop for its own player

@rpc("any_peer", "call_local", "reliable")
func _submit_build(peer: int, build: Dictionary) -> void:
	if phase != Phase.SHOP or not _may_shop(peer):
		return
	_builds[peer] = Draft.sanitize(build)
	_ready_peers[peer] = true

@rpc("any_peer", "call_local", "reliable")
func _submit_live(peer: int, build: Dictionary) -> void:
	if phase != Phase.CREEPS or not _may_shop(peer):
		return
	_builds[peer] = Draft.sanitize(build)
	_net_build.rpc(peer, _builds[peer])

## A build bought mid-round, on every peer. Cooldowns and dashes carry over, so shopping is not a reset button.
@rpc("authority", "call_local", "reliable")
func _net_build(peer: int, build: Dictionary) -> void:
	var p: Player = arena._players.get(peer)
	if p == null or p.build == build:
		return
	var cooldowns := p.cooldowns.duplicate()
	var dashes := p.dash_charges
	p.cancel_charge()
	p.apply_build(build)
	p.cooldowns.assign(cooldowns)
	p.dash_charges = dashes
