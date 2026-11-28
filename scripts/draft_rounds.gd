class_name DraftRounds extends Node
## Draft Rounds on top of the PvP match (scenes/pvp_match.gd adds this as "Rounds"): FIGHT (last side standing, or the
## clock) -> SHOP -> next round. The host runs the phases, points and gold; every peer shops for itself and sends its
## build when ready; the host shops for the bots. The rules for what is sold are in Draft.

enum Phase { WAIT, FIGHT, SHOP, DONE }
const END_DELAY := 1.5     ## after the last side falls: lets a trade land and the last blow be seen
const SHOP_MIN := 2.0      ## shortest shop, so the last round's blasts burn out
const SHOP_GRACE := 3.0    ## the host waits this long past the shop clock for a slow peer

var arena: Node                  ## the match
var shop := Draft.Shop.new()     ## the local player's
var shop_ui := DraftShop.new()
var phase := Phase.WAIT
var round_no := 0
var total := 5
var _builds := {}                ## host: peer -> the last build that player sent
var _bots := {}                  ## host: peer -> Draft.Shop
var _ready_peers := {}           ## host: peers done shopping
var _out: Array[int] = []        ## host: sides knocked out this round, first one first
var _kills_before := {}
var _clock := 0.0                ## host: seconds left in a fight, seconds spent in a shop
var _over_in := INF

## Points for finishing at `index` of `count` sides ordered first-out first: one per side outlasted, one more for winning.
static func placement_points(index: int, count: int) -> int:
	return index + (1 if index == count - 1 else 0)

func _ready() -> void:
	total = maxi(int(Net.settings.get("rounds", 5)), 1)
	shop.rng.randomize()
	shop_ui.rounds = self

func label() -> String:
	return "Round %d / %d" % [maxi(round_no, 1), total]

## Who fights together: the team in a team match, else the player alone.
func side(id: int) -> int:
	return arena._teams[id] if arena._tdm else id

## Host only.
func start_next() -> void:
	var builds := {}
	for id: int in arena._players:
		builds[id] = _bots[id].build if _bots.has(id) else _builds.get(id, {})
	_net_round.rpc(round_no + 1, builds)

@rpc("authority", "call_local", "reliable")
func _net_round(number: int, builds: Dictionary) -> void:
	phase = Phase.FIGHT
	round_no = number
	shop_ui.close()
	_out.clear()
	_over_in = INF
	_clock = arena._cfg.round_time
	_kills_before = arena._kills.duplicate()
	var ids: Array = arena._players.keys()
	ids.sort_custom(func(a: int, b: int) -> bool: return arena._players[a].player_index < arena._players[b].player_index)
	var seats := [0, 0]
	for i in ids.size():
		var p: Player = arena._players[ids[i]]
		var points: Array[Vector2] = arena.team_points(arena._map.spawn_points, p.team)
		var seat := i
		if p.team >= 0:
			seat = seats[p.team]
			seats[p.team] += 1
		p.no_respawn = true
		p.apply_build(Draft.sanitize(builds.get(ids[i], {})))
		p._net_respawn(points[(seat + number - 1) % points.size()])   # every peer runs this; the start spots rotate
		p.set_physics_process(true)
	arena._time_left = _clock
	arena._say("ROUND %d" % number, 1.4)
	Sfx.play("fight")

func _process(delta: float) -> void:
	if arena._over:
		shop_ui.close()
		return
	_follow()
	if not multiplayer.is_server():
		return
	if phase == Phase.FIGHT:
		var standing := {}
		for id: int in arena._players:
			var up: bool = not arena._players[id].down
			standing[side(id)] = standing.get(side(id), false) or up
		for s: int in standing:
			if not standing[s] and s not in _out:
				_out.append(s)
		var alive := standing.keys().filter(func(s: int) -> bool: return standing[s])
		_clock -= delta
		if _over_in == INF and alive.size() <= 1:
			_over_in = END_DELAY
		_over_in -= delta
		if _over_in <= 0.0 or _clock <= 0.0:
			_finish_round(standing)
	elif phase == Phase.SHOP:
		_clock += delta
		var everyone: bool = arena._players.keys().all(func(id: int) -> bool: return _bots.has(id) or _ready_peers.has(id))
		if (_clock >= SHOP_MIN and everyone) or _clock >= float(arena._cfg.shop_time) + SHOP_GRACE:
			phase = Phase.WAIT
			start_next()

## Knocked out: the camera follows somebody still fighting.
func _follow() -> void:
	var cam := get_tree().get_first_node_in_group("camera") as GameCamera
	var me: Player = arena._players.get(Net.local_id())
	if cam == null or me == null:
		return
	if phase != Phase.FIGHT or not me.down:
		cam.target = me
		return
	var watched := cam.target as Player
	if watched and watched != me and not watched.down:
		return
	for p: Player in arena._players.values():
		if not p.down:
			cam.target = p
			return

## Host only: ranks the sides (knocked out in order, then the survivors by health), pays everyone and opens the shop.
func _finish_round(standing: Dictionary) -> void:
	phase = Phase.WAIT
	var health := {}
	for id: int in arena._players:
		var p: Player = arena._players[id]
		if not p.down:
			health[side(id)] = health.get(side(id), 0.0) + float(p.hp) / maxf(p.max_hp, 1.0)
	var survivors: Array = health.keys()
	survivors.sort_custom(func(a: int, b: int) -> bool: return health[a] < health[b])
	var order: Array = _out.filter(func(s: int) -> bool: return standing.has(s) and s not in survivors)
	order.append_array(survivors)
	var score := {}
	var winner := 0
	for id: int in arena._players:
		var at := order.find(side(id))
		score[id] = int(arena._score.get(id, 0)) + placement_points(at, order.size())
		if at == order.size() - 1:
			winner = id
	var ranked: Array = score.keys()
	ranked.sort_custom(func(a: int, b: int) -> bool:
		return score[a] > score[b] if score[a] != score[b] else arena._kills[a] > arena._kills[b])
	var income := {}
	for id: int in score:
		income[id] = Draft.income(arena._kills[id] - int(_kills_before.get(id, 0)),
			not order.is_empty() and side(id) == order.back(), ranked.find(id))
	_net_round_end.rpc(winner, score, income)
	if round_no >= total:
		var best: int = arena._leader()
		arena._end.rpc(best, arena._teams.get(best, -1))

@rpc("authority", "call_local", "reliable")
func _net_round_end(winner: int, score: Dictionary, income: Dictionary) -> void:
	for id: int in score:
		arena._score[id] = score[id]
	arena._set_players_active(false)
	var who: String = arena._name_of(winner) if winner != 0 else "Nobody"
	if arena._tdm and winner != 0:
		who = "%s team" % Net.TEAM_NAMES[arena._teams.get(winner, 0)]
	if round_no >= total:
		phase = Phase.DONE
		return
	phase = Phase.SHOP
	_clock = 0.0
	arena._time_left = arena._cfg.shop_time
	Sfx.play("coin")
	if multiplayer.is_server():
		_ready_peers.clear()
		for id: int in income:
			if arena._players.has(id) and arena._players[id].ai != null:
				if not _bots.has(id):
					_bots[id] = Draft.Shop.new()
					_bots[id].rng.randomize()
				_bots[id].payday(income[id])
				_bots[id].auto_buy()
	var me := Net.local_id()
	if income.has(me):
		shop.payday(income[me])
		shop_ui.open("%s wins round %d" % [who, round_no], income[me])

## The local player is done shopping.
func submit() -> void:
	if phase == Phase.SHOP:
		_submit_build.rpc_id(1, Net.local_id(), shop.build)

@rpc("any_peer", "call_local", "reliable")
func _submit_build(peer: int, build: Dictionary) -> void:
	if not multiplayer.is_server() or phase != Phase.SHOP or not arena._players.has(peer):
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != peer and not Net.solo:
		return   # a peer can only shop for its own player
	_builds[peer] = Draft.sanitize(build)
	_ready_peers[peer] = true
