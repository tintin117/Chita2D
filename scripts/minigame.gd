class_name Minigame extends Node2D
## Friendslop mini-games: a shared goal instead of kills. The Bonker, the drops and the knockback stay; they become the way
## to get ahead or to hold the others back.
##   race  HEATS heats on the same course of gates; touch your next one. When the first racer is through them all the rest
##         get FINISH_GRACE s; then placement points (POINTS, the final heat double), a standings card, back to the start.
##         Most points after the last heat wins. arena._score holds the points; `gates` the progress in this heat.
##         A racer who finishes floats on as a spirit until the heat ends: it cannot be hit or take anything, and LMB drops
##         a slime bomb at the cursor (SLIME_DELAY s of warning, then it blows racers out of SLIME_R, no damage)
##   gold  coins fall in clumps; walking over one is +1; dying drops half your gold where you fell; first to score_limit
##   hill  one ring on the map that hops every HILL_MOVE s; standing in it ALONE scores a point a second; first to score_limit
## The host owns the score (arena._score), the course, the coins and the ring; the owning peer of a player reports what that
## player touched (like a pickup claim). Ground marks draw under the players (z -5), beams and gold counts on top (_top).

const T := preload("res://scripts/ui/chita_theme.gd")
const GATE_R := 70.0
const GATE_MIN := 450.0      ## px between consecutive gates
const GATE_MAX := 1000.0
const COIN_R := 40.0         ## pickup reach (player centre to coin)
const COIN_MAX := 14         ## coins lying around before the clumps stop
const COIN_EVERY := 2.2      ## seconds between clumps
const HILL_R := 170.0
const HILL_MOVE := 20.0      ## seconds the ring stays put
const HILL_HOP := 600.0      ## at least this far each hop
const SYNC_EVERY := 0.25     ## host: hill score broadcast
const GOLD := Color(1.0, 0.84, 0.3)
const HEATS := 3
const POINTS := [10, 8, 6, 5, 4, 3, 2, 1]
const FINISH_GRACE := 15.0   ## seconds the rest get once the first racer finishes a heat
const CARD_TIME := 5.0       ## seconds the standings card stays up between heats
const RACE_GAP := 3000.0     ## px behind the leader for the full catch-up boost
const SPIRIT_SPEED := 520.0
const SPIRIT_TINT := Color(0.6, 0.95, 1.0, 0.5)
const SLIME_DELAY := 1.0     ## seconds a slime bomb shows its ring before it blows
const SLIME_R := 150.0       ## blast reach on the 2:1 floor
const SLIME_KNOCK := 1000.0  ## a launch: it rings out an Off-Balance racer (Player.knock_guard), stops at the shore otherwise
const SLIME_CD := 3.0
const SLIME := Color(0.55, 1.0, 0.35)
const DROP_AHEAD := Vector2(300.0, 650.0)   ## a catch-up drop lands this far ahead of the racer it is for, along the course

var arena: Node              ## the PvpMatch
var game := ""
var limit := 1
var course := PackedVector2Array()
var radii := PackedFloat32Array()   ## per gate: how close counts as through (GATE_R for rolled gates)
var coins := {}              ## id -> Vector2
var hill := Vector2.INF
var hill_left := 0.0
var gates := {}              ## race: peer -> gates cleared in this heat
var heat := 1
var finished: Array[int] = []   ## race: who finished this heat, in order
var grace_left := -1.0       ## race: the countdown after the first finish (-1: nobody has finished)
var card := {}               ## race, between heats: {heat, rows: [[peer, gained, total]]}; empty while racing
var bombs: Array = []        ## race: live slime bombs {pos, left, by}, on every peer
var bombs_dropped := 0
var _spirit_cd := {}         ## owner side: spirit peer -> seconds until its next bomb
var _bomb_at := {}           ## host: spirit peer -> msec of its last bomb (the cooldown it checks)

var _next_coin := 1
var _coin_t := 0.0
var _sync_t := 0.0
var _dirty := false
var _asked_gate := {}        ## owner side: peer -> gate index already claimed (waiting for the host)
var _asked_coin := {}        ## owner side: coin id -> true
var _top: Node2D
var _card_ui: Control         ## race: the standings card between heats (screen space)
var _t := 0.0

func _ready() -> void:
	z_index = -5   # over the ground (-10), under the y-sorted players
	limit = int(arena._cfg.get("score_limit", 1))
	if tracked():
		limit = arena._map.checkpoints.size()   # a race track: its own checkpoints, the last is the finish
	_top = Node2D.new()
	_top.z_as_relative = false
	_top.z_index = 60
	_top.draw.connect(_draw_top)
	add_child(_top)
	if game == "race":
		var layer := CanvasLayer.new()
		layer.layer = 30
		add_child(layer)
		_card_ui = Control.new()
		_card_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
		_card_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_card_ui.draw.connect(_draw_card)
		layer.add_child(_card_ui)

## Host, at FIGHT: lays out the game on every peer.
func start() -> void:
	match game:
		"race":
			if tracked():
				var pts := PackedVector2Array()
				for cp: Dictionary in arena._map.checkpoints:
					pts.append(cp.pos)
				_net_course.rpc(pts)
			else:
				_net_course.rpc(build_course(arena._map, limit))
		"gold":
			_spawn_clump()
			_spawn_clump()
		"hill":
			_net_hill.rpc(arena._map.spawn_point, HILL_MOVE)

## What a bot should walk to (INF = nothing).
func goal_for(p: Player) -> Vector2:
	match game:
		"race":
			var i := int(gates.get(p.peer_id, 0))
			return course[i] if i < course.size() else Vector2.INF
		"gold":
			var best := Vector2.INF
			for c: Vector2 in coins.values():
				if best == Vector2.INF or p.global_position.distance_squared_to(c) < p.global_position.distance_squared_to(best):
					best = c
			return best
		"hill":
			return hill
	return Vector2.INF

## True for a race on a track with authored checkpoints (the Gauntlet), false for rolled gates.
func tracked() -> bool:
	return game == "race" and not arena._map.checkpoints.is_empty()

## The race start grid: two rows of four round the Start marker, facing the first checkpoint. INF off a track.
func start_spot(slot: int) -> Vector2:
	var map: WorldMap = arena._map
	if not tracked() or map.race_start == Vector2.INF:
		return Vector2.INF
	var fwd: Vector2 = (map.checkpoints[0].pos - map.race_start).normalized()
	var side := Vector2(-fwd.y, fwd.x)
	return map.race_start - fwd * ((slot / 4) * 110.0 - 55.0) + side * ((slot % 4) - 1.5) * 85.0

## Where a racer comes back after dying: the last gate they cleared (the start grid before the first). INF = the
## match's usual spawn. Only in a race: the other games keep the spawn farthest from the fight.
func respawn_for(peer: int) -> Vector2:
	if game != "race" or course.is_empty():
		return Vector2.INF
	var i := int(gates.get(peer, 0))
	if i <= 0:
		var p: Player = arena._players.get(peer)
		var spot := start_spot(p.player_index if p else 0)
		return spot if spot != Vector2.INF else Vector2.INF
	return course[mini(i, course.size()) - 1] + Vector2.from_angle(randf() * TAU) * randf_range(0.0, 60.0)

## Distance on the 2:1 floor (a gate is the ellipse it is drawn as, like Terrain's areas).
static func _floor_dist(a: Vector2, b: Vector2) -> float:
	return Vector2(a.x - b.x, (a.y - b.y) * 2.0).length()

## How far `pos` is from gate `i`: on a track the gates lie on the 2:1 floor, rolled gates are plain circles.
func _gate_dist(pos: Vector2, i: int) -> float:
	return _floor_dist(pos, course[i]) if tracked() else pos.distance_to(course[i])

## How far along the course a racer is (px): the legs it has cleared plus how much of the current leg is behind it.
## Leg 0 runs from `start` to the first gate. Finished racers are past the end.
static func progress_of(pts: PackedVector2Array, start: Vector2, cleared: int, pos: Vector2) -> float:
	var done := 0.0
	var prev := start
	for i in pts.size():
		var leg := prev.distance_to(pts[i])
		if i >= cleared:
			return done + maxf(leg - pos.distance_to(pts[i]), 0.0)
		done += leg
		prev = pts[i]
	return done + 1000.0

func progress(peer: int) -> float:
	var p: Player = arena._players.get(peer)
	var start: Vector2 = arena._map.race_start if arena._map.race_start != Vector2.INF else arena._map.spawn_point
	return progress_of(course, start, int(gates.get(peer, 0)), p.global_position if p else start)

## Racers by progress, the leader first.
func race_order() -> Array:
	var ids: Array = arena._players.keys()
	var at := {}
	for id: int in ids:
		at[id] = progress(id)
	ids.sort_custom(func(a: int, b: int) -> bool: return at[a] > at[b] or at[a] == at[b] and a < b)
	return ids

## The race's catch-up: {peer, boost} for the racer furthest behind by gates and distance (not kills). boost grows to 1
## at RACE_GAP behind the leader; peer 0 when nobody is behind.
func race_catchup() -> Dictionary:
	var order := race_order()
	if order.size() < 2:
		return {"peer": 0, "boost": 0.0}
	var last: int = order[order.size() - 1]
	var gap := progress(order[0]) - progress(last)
	return {"peer": last if gap > 0.0 else 0, "boost": clampf(gap / RACE_GAP, 0.0, 1.0)}

## True if `peer` is in the back half of the race (where the Swap Hook is rolled).
func back_half(peer: int) -> bool:
	var order := race_order()
	return order.find(peer) >= order.size() / 2

## Host: a racer behind the leader for the next drop (the further back the likelier) and its boost. peer 0: nobody.
func drop_target() -> Dictionary:
	var order := race_order()
	if order.size() < 2:
		return {"peer": 0, "boost": 0.0}
	var lead := progress(order[0])
	var pool := []
	var total := 0.0
	for i in range(1, order.size()):
		var gap := lead - progress(order[i])
		if gap <= 0.0 or finished.has(order[i]):
			continue
		pool.append([order[i], gap])
		total += gap
	var x := randf() * total
	for e: Array in pool:
		x -= e[1]
		if x <= 0.0:
			return {"peer": e[0], "boost": clampf(e[1] / RACE_GAP, 0.0, 1.0)}
	return {"peer": 0, "boost": 0.0}

## Host: a spot on dry, reachable ground DROP_AHEAD along the course from racer `peer`, toward its next gate and past it.
## INF if none.
func drop_ahead(peer: int) -> Vector2:
	var p: Player = arena._players.get(peer)
	var i := int(gates.get(peer, 0))
	if p == null or i >= course.size():
		return Vector2.INF
	for k in 20:
		var want := randf_range(DROP_AHEAD.x, DROP_AHEAD.y)
		var at := p.global_position
		var j := i
		while j < course.size() and want > 0.0:   # walk the course: to the next gate, then on to the one after
			var leg := at.distance_to(course[j])
			if leg >= want:
				at = at.move_toward(course[j], want)
				want = 0.0
			else:
				want -= leg
				at = course[j]
				j += 1
		at += Vector2.from_angle(randf() * TAU) * randf_range(0.0, 50.0)
		if _land(at):
			return at
	return Vector2.INF

## A Swap Hook landing on `target`: if it is a racer ahead of `caster`, they swap places and the hook is spent (true).
## On every peer the hook sim runs this; the hooked racer's own peer moves it, and asks the caster's owner to move it.
func swap_hit(caster: Player, target: Player) -> bool:
	if game != "race" or not caster.swap_hook or progress(target.peer_id) <= progress(caster.peer_id):
		return false
	var a := caster.global_position
	var b := target.global_position
	var map: WorldMap = arena._map
	if map.is_water(a + Vector2(0, 14)) or map.is_water(b + Vector2(0, 14)):
		return false   # one of them is over water (a dash over a gap, a knock, sinking ground): no swap into the sea
	if not target.online:   # offline (tests, local play): just do it
		target._net_swap(a)
		caster._net_swap(b)
	elif target.owns():
		target._net_swap.rpc(a)
		caster._swap_req.rpc_id(caster.get_multiplayer_authority(), b)
	return true

func gate_r(i: int) -> float:
	return radii[i] if i < radii.size() else GATE_R

func goal_text() -> String:
	match game:
		"race":
			var what := "race to the finish" if tracked() else "race through %d gates" % limit
			return "Heat %d of %d: %s%s" % [heat, HEATS, what, "   double points!" if heat >= HEATS else ""]
		"gold":
			return "First to %d gold" % limit
		"hill":
			return "Hold the hill %d s" % limit
	return ""

func unit() -> String:
	return {"race": "pts", "gold": "gold", "hill": "s"}.get(game, "pts")

## Placement points: `place` 0 = first, -1 = did not finish. The final heat counts double.
static func points(place: int, final: bool) -> int:
	if place < 0:
		return 0
	return (POINTS[place] if place < POINTS.size() else 1) * (2 if final else 1)

## The race course: the first gate near the centre (everyone converges on it), then a chain of hops across the map,
## each GATE_MIN..GATE_MAX from the last, clear of cover and away from the shore.
static func build_course(map: WorldMap, n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var prev := map.spawn_point
	for i in n:
		var pick := Vector2.INF
		for k in 300:
			var p := map.random_open_point()
			var d := p.distance_to(prev)
			if (d > 260.0) if i == 0 else (d < GATE_MIN or d > GATE_MAX):
				continue
			if _safe_spot(map, p, 60.0):
				pick = p
				break
		if pick == Vector2.INF:
			pick = map.spawn_point if i == 0 else map.random_open_point(prev, GATE_MIN * 0.5)
		out.append(pick)
		prev = pick
	return out

## Open land: no water within `margin` either way, no cover within 90 px.
static func _safe_spot(map: WorldMap, p: Vector2, margin: float) -> bool:
	for d in [Vector2.ZERO, Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		if map.is_water(p + d * margin):
			return false
	for c: Vector2 in map.cover:
		if p.distance_to(c) < 90.0:
			return false
	return true

func _process(delta: float) -> void:
	_t += delta
	hill_left = maxf(hill_left - delta, 0.0)
	if game == "race" and arena._running and not arena._over and card.is_empty():
		_tick_spirits(delta)
	_tick_bombs(delta)
	if arena._running and not arena._over:
		_touch()
		if multiplayer.is_server():
			_host_tick(delta)
	queue_redraw()
	_top.queue_redraw()
	if _card_ui:
		_card_ui.queue_redraw()

## Every peer: its own players (and a solo host's bots) report the gate / coin they stand on.
func _touch() -> void:
	for p: Player in arena._players.values():
		if not p.owns() or p.down:
			continue
		var pos := p.global_position
		match game:
			"race":
				var i := int(gates.get(p.peer_id, 0))
				if i < course.size() and card.is_empty() and _gate_dist(pos, i) < gate_r(i) and _asked_gate.get(p.peer_id, -1) != i:
					_asked_gate[p.peer_id] = i
					_claim_gate.rpc_id(1, p.peer_id, i)
			"gold":
				for id: int in coins:
					if not _asked_coin.has(id) and pos.distance_to(coins[id]) < COIN_R:
						_asked_coin[id] = true
						_claim_coin.rpc_id(1, id, p.peer_id)

func _host_tick(delta: float) -> void:
	match game:
		"race":
			if card.is_empty() and heat_due(delta):
				_heat_over()
		"gold":
			_coin_t -= delta
			if _coin_t <= 0.0:
				_coin_t = COIN_EVERY
				if coins.size() < COIN_MAX:
					_spawn_clump()
		"hill":
			if hill_left <= 0.0:
				_net_hill.rpc(_pick_hill(), HILL_MOVE)
			var inside := _inside_hill()
			if inside.size() == 1:
				var id: int = inside[0]
				arena._score[id] = float(arena._score.get(id, 0.0)) + delta
				_dirty = true
				if arena._score[id] >= limit:
					_net_scores.rpc(arena._score)
					arena._end.rpc(id, -1)
					return
			_sync_t -= delta
			if _sync_t <= 0.0 and _dirty:
				_sync_t = SYNC_EVERY
				_dirty = false
				_net_scores.rpc(arena._score)

func _inside_hill() -> Array[int]:
	var out: Array[int] = []
	if hill == Vector2.INF:
		return out
	for id: int in arena._players:
		var p: Player = arena._players[id]
		if not p.down and p.global_position.distance_to(hill) < HILL_R:
			out.append(id)
	return out

func _pick_hill() -> Vector2:
	var map: WorldMap = arena._map
	for i in 80:
		var p := map.random_open_point(hill, HILL_HOP)
		if p.distance_to(hill) >= HILL_HOP and _safe_spot(map, p, HILL_R * 0.6):
			return p
	return map.random_open_point(hill, HILL_HOP)

func _land(p: Vector2) -> bool:
	return arena._map.is_reachable(p) and not arena._map.is_water(p) and Terrain.at(p, "sinking").is_empty()

func _spawn_clump() -> void:
	var c: Vector2 = arena._map.random_open_point()
	var pts := PackedVector2Array()
	for i in randi_range(3, 5):
		var q := c + Vector2.from_angle(randf() * TAU) * randf_range(0.0, 80.0)
		if _land(q):
			pts.append(q)
	if not pts.is_empty():
		_net_coins.rpc(_next_coin, pts)

## Host, from PvpMatch._on_fragged on every death: Gold Rush spills half the victim's gold round where they fell (coins that
## would land in the water are lost: a ring-out drowns the purse).
func on_fragged(victim: Player) -> void:
	if game != "gold" or not multiplayer.is_server() or arena._over:
		return
	var have := int(arena._score.get(victim.peer_id, 0))
	var drop := ceili(have / 2.0)
	if drop <= 0:
		return
	var pts := PackedVector2Array()
	for i in drop:
		var q := victim.global_position + Vector2.from_angle(randf() * TAU) * randf_range(40.0, 150.0)
		if _land(q):
			pts.append(q)
	_net_spill.rpc(victim.peer_id, have - drop, _next_coin, pts)

func _sender_ok(peer: int) -> bool:
	var sender := multiplayer.get_remote_sender_id()
	return sender == 0 or sender == peer or Net.solo   # a peer claims only for its own player (solo: the host's bots too)

## Host, every frame of a heat: runs the countdown after the first finish; true once the heat is over (the countdown ran
## out, or everyone is through).
func heat_due(delta: float) -> bool:
	if grace_left < 0.0:
		return false
	grace_left = maxf(grace_left - delta, 0.0)
	return grace_left <= 0.0 or all_in()

## True once every racer still in the match has finished this heat (one who finished and left does not count).
func all_in() -> bool:
	for id: int in arena._players:
		if not finished.has(id):
			return false
	return true

## Host: the heat is done. Points by place, then the card, then the next heat (or the end after the last one).
func _heat_over() -> void:
	var final := heat >= HEATS
	var rows := []
	for id: int in arena._players:
		var gained := points(finished.find(id), final)
		rows.append([id, gained, int(arena._score.get(id, 0)) + gained])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2] or a[2] == b[2] and a[1] > b[1])
	_net_heat_over.rpc(heat, rows)
	await get_tree().create_timer(CARD_TIME).timeout
	if not is_inside_tree() or arena._over:
		return
	if final:
		arena._end.rpc(rows[0][0], -1)
	else:
		_net_heat.rpc(heat + 1)

@rpc("authority", "call_local", "reliable")
func _net_heat_over(n: int, rows: Array) -> void:
	for r: Array in rows:
		arena._score[r[0]] = float(r[2])
	card = {"heat": n, "rows": rows}
	grace_left = -1.0
	bombs.clear()
	arena._set_players_active(false)
	Sfx.play("crown")

## Every peer: the next heat. Each peer puts its own racers back on the start grid; 3, 2, 1 and go.
@rpc("authority", "call_local", "reliable")
func _net_heat(n: int) -> void:
	heat = n
	gates.clear()
	for id: int in finished:
		var sp: Player = arena._players.get(id)
		if sp:
			_end_spirit(sp)
	finished.clear()
	_asked_gate.clear()
	for p: Player in arena._players.values():
		if p.owns() and not p.down:
			var spot := respawn_for(p.peer_id)
			p._net_respawn.rpc(spot if spot != Vector2.INF else p.respawn_point.call())
	card = {}
	if arena._overlay != null:
		await arena._overlay.count_to_fight("Heat %d of %d%s" % [n, HEATS, "   double points!" if n >= HEATS else ""])
	if is_inside_tree() and not arena._over:
		arena._set_players_active(true)
		Sfx.play("fight")

@rpc("any_peer", "call_local", "reliable")
func _claim_gate(peer: int, idx: int) -> void:
	if not multiplayer.is_server() or arena._over or not card.is_empty() or not _sender_ok(peer) or int(gates.get(peer, 0)) != idx:
		return
	_net_gate.rpc(peer, idx + 1)
	if idx + 1 >= course.size() and not finished.has(peer):
		_net_finish.rpc(peer)
		if all_in():
			_heat_over()

## Every peer: `peer` is through the last gate. The first finish starts everyone else's countdown.
@rpc("authority", "call_local", "reliable")
func _net_finish(peer: int) -> void:
	finished.append(peer)
	if finished.size() == 1:
		grace_left = FINISH_GRACE
		arena._say("%s FINISHED!   %d s for the rest" % [arena._name_of(peer), int(FINISH_GRACE)], 2.2)
	var p: Player = arena._players.get(peer)
	if p:
		_make_spirit(p)
		p.float_text(["1st!", "2nd", "3rd"][finished.size() - 1] if finished.size() <= 3 else "%dth" % finished.size(), GOLD, 30)

@rpc("any_peer", "call_local", "reliable")
func _claim_coin(id: int, peer: int) -> void:
	if not multiplayer.is_server() or arena._over or not _sender_ok(peer) or not coins.has(id):
		return
	var n := int(arena._score.get(peer, 0)) + 1
	_net_coin_take.rpc(id, peer, n)
	if n >= limit:
		arena._end.rpc(peer, -1)

@rpc("authority", "call_local", "reliable")
func _net_course(pts: PackedVector2Array) -> void:
	course = pts
	radii.clear()
	if tracked():   # every peer has the same track: the radii come from its own copy
		for cp: Dictionary in arena._map.checkpoints:
			radii.append(cp.r)

@rpc("authority", "call_local", "reliable")
func _net_gate(peer: int, n: int) -> void:
	gates[peer] = n
	_asked_gate.erase(peer)
	var p: Player = arena._players.get(peer)
	if p:
		Sfx.play("pickup", p.global_position)
		p.float_text("%d / %d" % [n, limit], GOLD, 22)
	if n == limit - 1 and finished.is_empty():
		arena._say("LAST GATE!   %s is one gate from the finish" % arena._name_of(peer), 1.8)

@rpc("authority", "call_local", "reliable")
func _net_coins(first: int, pts: PackedVector2Array) -> void:
	for i in pts.size():
		coins[first + i] = pts[i]
	_next_coin = maxi(_next_coin, first + pts.size())

@rpc("authority", "call_local", "reliable")
func _net_coin_take(id: int, peer: int, n: int) -> void:
	var pos: Vector2 = coins.get(id, Vector2.INF)
	coins.erase(id)
	_asked_coin.erase(id)
	arena._score[peer] = float(n)
	if pos != Vector2.INF:
		Sfx.play("pickup", pos, -6.0, 1.3)

@rpc("authority", "call_local", "reliable")
func _net_spill(peer: int, left: int, first: int, pts: PackedVector2Array) -> void:
	arena._score[peer] = float(left)
	_net_coins(first, pts)
	var p: Player = arena._players.get(peer)
	if p and not pts.is_empty():
		Sfx.play("pickup", p.global_position, 0.0, 0.7)

@rpc("authority", "call_local", "reliable")
func _net_hill(pos: Vector2, secs: float) -> void:
	var first := hill == Vector2.INF
	hill = pos
	hill_left = secs
	Sfx.play("crown")
	if not first:
		arena._say("THE HILL MOVED!", 1.6)

@rpc("authority", "call_local", "reliable")
func _net_scores(score: Dictionary) -> void:
	for id: int in score:
		arena._score[id] = score[id]

# --- drawing (map space == world space: the map sits at the origin)

func _me() -> Player:
	var me: Player = arena._players.get(Net.local_id())
	return me if me and not me.down else null

func _draw() -> void:
	var me := _me()
	var pulse := 0.5 + 0.5 * sin(_t * 4.0)
	match game:
		"race":
			_draw_bombs()
			var i := int(gates.get(Net.local_id(), 0))
			if i + 1 < course.size():
				_ring(course[i + 1], gate_r(i + 1) * 0.8, Color(1, 1, 1, 0.25), _gate_label(i + 1), 0.0)
			if i < course.size():
				_ring(course[i], gate_r(i), GOLD, _gate_label(i), pulse)
				_arrow(me, course[i], GOLD)
		"gold":
			for id: int in coins:
				var c: Vector2 = coins[id]
				var bob := sin(_t * 3.0 + id) * 3.0
				draw_circle(c + Vector2(0, 6), 10.0, Color(0, 0, 0, 0.3))
				draw_circle(c + Vector2(0, -6 + bob), 12.0, T.INK)
				draw_circle(c + Vector2(0, -6 + bob), 10.0, GOLD)
				draw_circle(c + Vector2(-3, -9 + bob), 3.5, Color(1, 1, 0.85))
		"hill":
			if hill == Vector2.INF:
				return
			var inside := _inside_hill()
			var col := Color.WHITE
			if inside.size() == 1:
				col = arena._color_of(inside[0])
			elif inside.size() > 1:
				col = Color("#ff5a4a")
			draw_circle(hill, HILL_R, Color(col, 0.16 + 0.08 * pulse))
			draw_arc(hill, HILL_R, 0.0, TAU, 64, Color(col, 0.35), 6.0)
			draw_arc(hill, HILL_R, -PI / 2.0, -PI / 2.0 + TAU * hill_left / HILL_MOVE, 64, col, 6.0)   # time left here
			if me == null or me.global_position.distance_to(hill) > HILL_R:
				_arrow(me, hill, col)

func _draw_bombs() -> void:
	for b: Dictionary in bombs:
		var k := 1.0 - clampf(b.left / SLIME_DELAY, 0.0, 1.0)
		draw_set_transform(b.pos, 0.0, Vector2(1.0, 0.5))
		draw_circle(Vector2.ZERO, SLIME_R, Color(SLIME, 0.12 + 0.2 * k))
		draw_arc(Vector2.ZERO, SLIME_R, 0.0, TAU, 48, SLIME, 6.0)
		draw_arc(Vector2.ZERO, SLIME_R * (1.0 - k), 0.0, TAU, 48, Color(1, 1, 0.8, 0.9), 4.0)
		draw_set_transform(Vector2.ZERO)
		draw_circle(b.pos + Vector2(0, -10), 16.0, T.INK)
		draw_circle(b.pos + Vector2(0, -10), 13.0, SLIME)

func _gate_label(i: int) -> String:
	return "FINISH" if i == course.size() - 1 and tracked() else str(i + 1)

func _ring(c: Vector2, r: float, col: Color, label: String, pulse: float) -> void:
	draw_set_transform(c, 0.0, Vector2(1.0, 0.5 if tracked() else 1.0))   # a track's gates lie flat on the 2:1 floor
	draw_circle(Vector2.ZERO, r, Color(col, 0.12 + 0.1 * pulse))
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, col, 8.0)
	draw_arc(Vector2.ZERO, r + 10.0 + pulse * 16.0, 0.0, TAU, 48, Color(col, 0.5 * (1.0 - pulse)), 5.0)
	draw_set_transform(Vector2.ZERO)
	draw_string_outline(T.DISPLAY, c + Vector2(-100, 14), label, HORIZONTAL_ALIGNMENT_CENTER, 200, 40, 8, T.INK)
	draw_string(T.DISPLAY, c + Vector2(-100, 14), label, HORIZONTAL_ALIGNMENT_CENTER, 200, 40, col)

## A pointer at your feet toward the goal, when it is not right here.
func _arrow(me: Player, goal: Vector2, col: Color) -> void:
	if me == null or me.global_position.distance_to(goal) < 220.0:
		return
	var d := (goal - me.global_position).normalized()
	var tip := me.global_position + d * 96.0
	var pts := PackedVector2Array([tip, tip - d * 26.0 + d.orthogonal() * 15.0, tip - d * 26.0 - d.orthogonal() * 15.0])
	draw_colored_polygon(pts, T.INK)
	draw_colored_polygon(PackedVector2Array([tip - d * 4.0, pts[1] + (tip - pts[1]) * 0.15, pts[2] + (tip - pts[2]) * 0.15]), col)

func _draw_top() -> void:
	match game:
		"race":
			var i := int(gates.get(Net.local_id(), 0))
			if i < course.size():
				_beam(course[i], GOLD)
			if grace_left >= 0.0 and card.is_empty():   # the countdown, over the finish
				var s := str(ceili(grace_left))
				var at := course[course.size() - 1] + Vector2(-60, -170)
				_top.draw_string_outline(T.DISPLAY, at, s, HORIZONTAL_ALIGNMENT_CENTER, 120, 64, 10, T.INK)
				_top.draw_string(T.DISPLAY, at, s, HORIZONTAL_ALIGNMENT_CENTER, 120, 64, T.CORAL)
		"gold":
			for id: int in arena._players:
				var p: Player = arena._players[id]
				var n := int(arena._score.get(id, 0))
				if p.down or n <= 0:
					continue
				var at := p.global_position + Vector2(0, -132)
				_top.draw_circle(at + Vector2(-16, -8), 9.0, T.INK)
				_top.draw_circle(at + Vector2(-16, -8), 7.0, GOLD)
				_top.draw_string_outline(T.DISPLAY, at + Vector2(-4, 0), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 6, T.INK)
				_top.draw_string(T.DISPLAY, at + Vector2(-4, 0), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, GOLD)
		"hill":
			if hill != Vector2.INF:
				_beam(hill, Color.WHITE)
				var s := str(ceili(hill_left))
				_top.draw_string_outline(T.DISPLAY, hill + Vector2(-40, -HILL_R - 12), s, HORIZONTAL_ALIGNMENT_CENTER, 80, 32, 8, T.INK)
				_top.draw_string(T.DISPLAY, hill + Vector2(-40, -HILL_R - 12), s, HORIZONTAL_ALIGNMENT_CENTER, 80, 32, Color.WHITE)

## The standings between heats: place, who, what this heat gave, the total.
func _draw_card() -> void:
	if card.is_empty():
		return
	var rows: Array = card.rows
	var final: bool = card.heat >= HEATS
	var size := Vector2(560, 120 + rows.size() * 46)
	var r := Rect2((_card_ui.size - size) / 2.0, size)
	T.box(T.SLATE, T.INK, 4, 6).draw(_card_ui.get_canvas_item(), r)
	var title := "FINAL STANDINGS" if final else "HEAT %d OF %d" % [card.heat, HEATS]
	_card_ui.draw_string(T.DISPLAY, r.position + Vector2(0, 58), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 40, T.GOLD_HI)
	if not final:
		_card_ui.draw_string(T.TEXT_600, r.position + Vector2(0, 88), "next heat in a moment%s" % ("   (the last one is worth double)" if card.heat + 1 >= HEATS else ""), HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, T.MUTED)
	for i in rows.size():
		var row: Array = rows[i]
		var y := r.position.y + 132 + i * 46
		var me: bool = row[0] == Net.local_id()
		if me:
			_card_ui.draw_rect(Rect2(r.position.x + 16, y - 32, size.x - 32, 42), Color(T.ALLY, 0.18))
		_card_ui.draw_string(T.DISPLAY, Vector2(r.position.x + 30, y), "%d" % (i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 30, T.CREAM)
		_card_ui.draw_circle(Vector2(r.position.x + 92, y - 10), 10.0, arena._color_of(row[0]))
		_card_ui.draw_string(T.TEXT_700, Vector2(r.position.x + 114, y), arena._name_of(row[0]), HORIZONTAL_ALIGNMENT_LEFT, 250, 24, T.CREAM)
		_card_ui.draw_string(T.DISPLAY, Vector2(r.position.x + 370, y), ("+%d" % row[1]) if row[1] > 0 else "DNF" if not finished.has(row[0]) else "+0", HORIZONTAL_ALIGNMENT_RIGHT, 70, 26, T.LIME if row[1] > 0 else T.CORAL)
		_card_ui.draw_string(T.DISPLAY, Vector2(r.position.x + 450, y), str(row[2]), HORIZONTAL_ALIGNMENT_RIGHT, 80, 30, T.GOLD)

## Every peer: a finished racer turns into a spirit. Down (so nothing hits it, it claims no gate and no pickup, it does
## not drown) without dying: no respawn timer, nothing lost.
func _make_spirit(p: Player) -> void:
	p.down = true
	p.velocity = Vector2.ZERO
	p.knock = Vector2.ZERO
	p.stop_channel()
	p._sprite.rotation = 0.0
	p._sprite.modulate = SPIRIT_TINT
	p._sprite.play("idle")
	p.queue_redraw()

func _end_spirit(p: Player) -> void:
	p._sprite.modulate = Color.WHITE
	p.down = false   # the owner's start-grid respawn (_net_heat) revives it properly

func is_spirit(p: Player) -> bool:
	return game == "race" and finished.has(p.peer_id) and p.down

## Owner side: spirits float where their owner steers (bots: after the nearest racer) and drop bombs. Other peers: the
## spirit eases toward its replicated net_pos (Player's puppet tick stops for down players).
func _tick_spirits(delta: float) -> void:
	for id: int in finished:
		var p: Player = arena._players.get(id)
		if p == null or not is_spirit(p):
			continue
		if p.online and not p.owns():
			p.position = p.position.lerp(p.net_pos, 1.0 - exp(-20.0 * delta))
			p._sprite.rotation = 0.0
			continue
		_spirit_cd[id] = maxf(float(_spirit_cd.get(id, 0.0)) - delta, 0.0)
		var move := Vector2.ZERO
		var drop := Vector2.INF
		if p.ai:
			var prey := _prey_for(p)
			if prey:
				var at := prey.global_position + prey.velocity * 0.4   # lead the target a little
				move = (at - p.global_position).normalized() if at.distance_to(p.global_position) > 60.0 else Vector2.ZERO
				if at.distance_to(p.global_position) < 160.0 and _spirit_cd[id] <= 0.0:
					drop = at
		else:
			if not p._chat_locked():
				move = Input.get_vector(p._p + "left", p._p + "right", p._p + "up", p._p + "down")
			if Input.is_action_just_pressed(p._p + "basic") and _spirit_cd[id] <= 0.0 and not p._chat_locked():
				drop = get_global_mouse_position()
		p.position = (p.position + move * SPIRIT_SPEED * delta).clamp(Vector2.ZERO, Vector2(WorldMap.SIZE) * WorldMap.TILE)   # stays on the map
		p._sprite.rotation = 0.0
		p.net_pos = p.position
		if drop != Vector2.INF:
			_spirit_cd[id] = SLIME_CD
			if p.online:
				_claim_bomb.rpc_id(1, id, drop)
			else:
				_net_bomb(id, drop)

## The closest racer still running (a bot spirit's target).
func _prey_for(sp: Player) -> Player:
	var best: Player = null
	for id: int in arena._players:
		var o: Player = arena._players[id]
		if o and not o.down and not finished.has(id) and (best == null or o.global_position.distance_squared_to(sp.global_position) < best.global_position.distance_squared_to(sp.global_position)):
			best = o
	return best

## Host: may spirit `peer` drop a bomb at `now` (msec of game time)? Records it when it may.
func bomb_ok(peer: int, now: int) -> bool:
	if not finished.has(peer) or not card.is_empty() or now - int(_bomb_at.get(peer, -100000)) < int((SLIME_CD - 0.5) * 1000.0):   # 0.5 s slack for the network
		return false
	_bomb_at[peer] = now
	return true

@rpc("any_peer", "call_local", "reliable")
func _claim_bomb(peer: int, pos: Vector2) -> void:
	if not multiplayer.is_server() or arena._over or not _sender_ok(peer) or not bomb_ok(peer, int(_t * 1000.0)):   # game time, like the spirit's own cooldown
		return
	_net_bomb.rpc(peer, pos)

@rpc("authority", "call_local", "reliable")
func _net_bomb(peer: int, pos: Vector2) -> void:
	bombs.append({"pos": pos, "left": SLIME_DELAY, "by": peer})
	bombs_dropped += 1
	Sfx.play("shoot", pos, -4.0, 0.8)

## Every peer: bombs count down; a blast pushes this peer's own racers out from its centre and credits the spirit for a
## ring-out (like a hit would).
func _tick_bombs(delta: float) -> void:
	for b: Dictionary in bombs.duplicate():
		b.left -= delta
		if b.left > 0.0:
			continue
		bombs.erase(b)
		for id: int in arena._players:
			var p: Player = arena._players[id]
			if p == null or p.down or finished.has(id) or not (not p.online or p.owns()):
				continue
			var feet := p.global_position + Vector2(0, 14)
			if _floor_dist(feet, b.pos) > SLIME_R:
				continue
			var out: Vector2 = feet - b.pos
			p.knock += (out.normalized() if out.length() > 4.0 else Vector2.RIGHT) * SLIME_KNOCK
			p._punch = 1.0
			p.last_hit_peer = b.by
			p.last_hit_msec = Time.get_ticks_msec()
		if is_inside_tree():
			ImpactFx.ring(get_parent(), b.pos, SLIME, SLIME_R * 1.2)
			Sfx.play("bomb_boom", b.pos, -6.0, 1.3)

## A light pillar over the goal, seen from across the map (like the crown's).
func _beam(c: Vector2, col: Color) -> void:
	var a := Color(col, 0.22 + 0.12 * sin(_t * 3.0))
	_top.draw_polygon(PackedVector2Array([c + Vector2(-22, 0), c + Vector2(22, 0), c + Vector2(7, -600), c + Vector2(-7, -600)]),
		PackedColorArray([a, a, Color(col, 0.0), Color(col, 0.0)]))
