class_name Minigame extends Node2D
## Friendslop mini-games: a shared goal instead of kills. The Bonker, the drops and the knockback stay; they become the way
## to get ahead or to hold the others back.
##   race  everyone runs the same course of gates; touch your next one; first through all of them (score_limit) wins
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

var arena: Node              ## the PvpMatch
var game := ""
var limit := 1
var course := PackedVector2Array()
var radii := PackedFloat32Array()   ## per gate: how close counts as through (GATE_R for rolled gates)
var coins := {}              ## id -> Vector2
var hill := Vector2.INF
var hill_left := 0.0

var _next_coin := 1
var _coin_t := 0.0
var _sync_t := 0.0
var _dirty := false
var _asked_gate := {}        ## owner side: peer -> gate index already claimed (waiting for the host)
var _asked_coin := {}        ## owner side: coin id -> true
var _top: Node2D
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
			var i := int(arena._score.get(p.peer_id, 0))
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
	var i := int(arena._score.get(peer, 0))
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

func gate_r(i: int) -> float:
	return radii[i] if i < radii.size() else GATE_R

func goal_text() -> String:
	match game:
		"race":
			return "Race to the finish" if tracked() else "Race through %d gates" % limit
		"gold":
			return "First to %d gold" % limit
		"hill":
			return "Hold the hill %d s" % limit
	return ""

func unit() -> String:
	return {"race": "gates", "gold": "gold", "hill": "s"}.get(game, "pts")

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
	if arena._running and not arena._over:
		_touch()
		if multiplayer.is_server():
			_host_tick(delta)
	queue_redraw()
	_top.queue_redraw()

## Every peer: its own players (and a solo host's bots) report the gate / coin they stand on.
func _touch() -> void:
	for p: Player in arena._players.values():
		if not p.owns() or p.down:
			continue
		var pos := p.global_position
		match game:
			"race":
				var i := int(arena._score.get(p.peer_id, 0))
				if i < course.size() and _gate_dist(pos, i) < gate_r(i) and _asked_gate.get(p.peer_id, -1) != i:
					_asked_gate[p.peer_id] = i
					_claim_gate.rpc_id(1, p.peer_id, i)
			"gold":
				for id: int in coins:
					if not _asked_coin.has(id) and pos.distance_to(coins[id]) < COIN_R:
						_asked_coin[id] = true
						_claim_coin.rpc_id(1, id, p.peer_id)

func _host_tick(delta: float) -> void:
	match game:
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
	return arena._map.is_reachable(p) and not arena._map.is_water(p)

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

@rpc("any_peer", "call_local", "reliable")
func _claim_gate(peer: int, idx: int) -> void:
	if not multiplayer.is_server() or arena._over or not _sender_ok(peer) or int(arena._score.get(peer, 0)) != idx:
		return
	_net_gate.rpc(peer, idx + 1)
	if idx + 1 >= limit:
		arena._end.rpc(peer, -1)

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
	arena._score[peer] = float(n)
	_asked_gate.erase(peer)
	var p: Player = arena._players.get(peer)
	if p:
		Sfx.play("pickup", p.global_position)
		p.float_text("%d / %d" % [n, limit], GOLD, 22)
	if n == limit - 1:
		arena._say("LAST GATE!   %s is one gate from winning" % arena._name_of(peer), 1.8)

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
			var i := int(arena._score.get(Net.local_id(), 0))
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
			var i := int(arena._score.get(Net.local_id(), 0))
			if i < course.size():
				_beam(course[i], GOLD)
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

## A light pillar over the goal, seen from across the map (like the crown's).
func _beam(c: Vector2, col: Color) -> void:
	var a := Color(col, 0.22 + 0.12 * sin(_t * 3.0))
	_top.draw_polygon(PackedVector2Array([c + Vector2(-22, 0), c + Vector2(22, 0), c + Vector2(7, -600), c + Vector2(-7, -600)]),
		PackedColorArray([a, a, Color(col, 0.0), Color(col, 0.0)]))
