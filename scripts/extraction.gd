class_name Extraction extends Node
## The Extraction mode on top of the PvP match (scenes/pvp_match.gd adds this as "Raid"), on a generated WorldMap.
## GATHER: truce (no player can hurt another), loot crates, creep camps and three side quests; a death respawns at the
## team base and drops everything carried. EXTRACT: truce off, no respawns. Zones open once the horde is on its way: stay
## in one to bank your loot, or die and lose it. Only extracted loot counts; the richest team wins.
## Quests: clear a bounty camp, hold a shrine, carry a relic back to your base. Each pays loot.
## The extraction phase opens with the Behemoth and its horde (ExtractionHorde).
## The host owns loot, quests, creeps, phases and extraction; every peer mirrors them from reliable RPCs. The extraction
## and shrine bars are also counted on every peer, for display only.

enum Phase { WAIT, GATHER, EXTRACT, DONE }

# --- tuning (first guesses, none playtested)
const TEAM_SIZE := 2            ## wanted players per team; team count = players / this, clamped to 2..MAX_TEAMS
const MAX_TEAMS := 4
const GATHER_TIME := 180.0
const EXTRACT_TIME := 240.0
const PHASE_WARNING := 30.0     ## seconds before extraction opens: banner, and bots start walking to a zone
const EXTRACT_STAY := 6.0       ## seconds inside a zone to extract (leaving or dying starts over)
const ZONE_RADIUS := 160.0
const HOLD_STAY := 15.0         ## seconds one team must stand in a shrine alone (two teams inside: paused)
const SITE_RADIUS := 180.0
const BASE_RADIUS := 220.0      ## a relic is delivered this close to your base
const TAKE_RADIUS := 48.0
const CRATES := 36
const CRATE_EVERY := 6.0        ## gather phase: a new crate this often while fewer than CRATES pieces of loot lie around
const CRATE_VALUE := Vector2i(10, 30)
const CRATE_BASE_CLEAR := 600.0
const CREEP_VALUE := {"grunt": 8, "archer": 10}
const CAMP_REWARD := 80
const HOLD_REWARD := 100
const RELIC_REWARD := 120
const BOUNTY_CAMPS := 3
const SHRINES := 3
const RELICS := 3               ## shrines + relics use the map's 6 alcoves
const CAMP_KINDS := ["grunt", "grunt", "archer"]
const BOUNTY_KINDS := ["grunt", "grunt", "grunt", "archer", "archer"]
const REGEN_DELAY := 6.0        ## seconds without damage before health comes back (there are no heal drops on this map)
const REGEN_RATE := 0.05        ## of max HP per second
const SYNC_EVERY := 0.1         ## host: creep positions
const BASE_CHAMBERS := [0, 11, 3, 8]   ## WorldMap grid corners; the first two are diagonal, so two teams start farthest apart
const ZONE_CHAMBERS := [5, 6]   ## the two middle chambers: the same walk from every corner
const TEAM_NAMES := ["Red", "Blue", "Yellow", "Black"]   ## matches Player.TEAM_SPRITES
const BOT_ESCORT := 450.0       ## a bot with a human teammate stays about this close
const BOT_LOW_HP := 0.35
const BOT_GREED := 450          ## a bot carrying this much stops hunting the Behemoth and extracts
const BOT_LEAVE_BY := 75.0      ## ... and every bot extracts once this little of the phase is left
const BOT_MUSTER := 320.0
const BOT_PILE_RADIUS := 600.0  ## loot this close to the lair is worth a hunting bot's detour
const LAIR_CHAMBERS := [1, 2, 9, 10]   ## top and bottom middle: next to the zones

var arena: Node                 ## the match
var map: WorldMap
var phase := Phase.WAIT
var team_total := 2
var bases: Array[Vector2] = []
var zones: Array[Vector2] = []
var camps: Array[Dictionary] = []   ## {pos, bounty, kinds, left}
var shrines: Array[Dictionary] = [] ## {pos, owner (-1 = open), progress: team -> seconds}
var relic_spots: Array[Vector2] = []
var loot := {}                  ## id -> {pos, value, team (-1 = anyone), relic}
var carried := {}               ## peer -> loot value on them
var banked := {}                ## peer -> extracted value
var team_of := {}               ## peer -> team; kept after a disconnect, so extracted loot still counts
var relics := {}                ## peer -> true while carrying a relic
var out := {}                   ## peer -> "extracted" | "dead": out of the raid for good
var progress := {}              ## peer -> seconds inside an extraction zone
var creeps := {}                ## id -> ExtractionCreep (kept, hidden, after death: spells may still hold a reference)
var hud := ExtractionHud.new()
var horde := ExtractionHorde.new()
var lair := Vector2.ZERO        ## where the Behemoth wakes
var _next_loot := 1
var _health := {}               ## owned peer -> {hp, wait, bank}: regeneration
var _sync := 0.0
var _warned := false
var _crate_in := CRATE_EVERY

# --- rules (pure, tested in tests/test_extraction.gd) -------------------------------------------------------------

static func team_count(players: int) -> int:
	return clampi(ceili(players / float(TEAM_SIZE)), 2, MAX_TEAMS)

static func team_totals(values: Dictionary, teams: Dictionary, count: int) -> Array[int]:
	var sums: Array[int] = []
	sums.resize(count)
	for id: int in values:
		if teams.has(id):
			sums[teams[id]] += int(values[id])
	return sums

## The team with the most extracted loot, then the fewest deaths; -1 on a full tie or when nobody extracted anything.
static func winner_team(extracted: Dictionary, deaths: Dictionary, teams: Dictionary, count: int) -> int:
	var value := team_totals(extracted, teams, count)
	var lost := team_totals(deaths, teams, count)
	var best := 0
	var tied := false
	for t in range(1, count):
		if value[t] > value[best] or (value[t] == value[best] and lost[t] < lost[best]):
			best = t
			tied = false
		elif value[t] == value[best] and lost[t] == lost[best]:
			tied = true
	return -1 if tied or value[best] == 0 else best

## The team that counts for a shrine: the only one standing in it, else -1.
static func holding_team(present: Array) -> int:
	if present.is_empty():
		return -1
	return present[0] if present.all(func(t: int) -> bool: return t == present[0]) else -1

## Where everything goes on a generated map. Deterministic for (map seed, teams), so every peer builds the same raid.
static func layout(world: WorldMap, teams: int, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var at := func(i: int) -> Vector2: return world.center_of(world.cell_of(world.chambers[i].c * WorldMap.TILE))
	var plan := {"bases": [] as Array[Vector2], "zones": [] as Array[Vector2], "camps": [] as Array[Dictionary],
		"shrines": [] as Array[Vector2], "relics": [] as Array[Vector2], "lair": Vector2.ZERO}
	var used: Array = ZONE_CHAMBERS.duplicate()
	for t in teams:
		plan.bases.append(at.call(BASE_CHAMBERS[t]))
		used.append(BASE_CHAMBERS[t])
	for i: int in ZONE_CHAMBERS:
		plan.zones.append(at.call(i))
	var lairs: Array = LAIR_CHAMBERS.duplicate()
	_mix(lairs, rng)
	var worst := INF
	for i: int in lairs:   # the one whose farthest base is closest
		var far: float = plan.bases.reduce(func(m: float, b: Vector2) -> float: return maxf(m, b.distance_to(at.call(i))), 0.0)
		if far < worst - 1.0:
			worst = far
			plan.lair = at.call(i)
	used.append_array(lairs.filter(func(i: int) -> bool: return at.call(i) == plan.lair))
	var free: Array = range(WorldMap.GRID.x * WorldMap.GRID.y).filter(func(i: int) -> bool: return i not in used)
	_mix(free, rng)
	for n in free.size():
		var bounty := n < BOUNTY_CAMPS
		plan.camps.append({"pos": at.call(free[n]), "bounty": bounty, "kinds": BOUNTY_KINDS if bounty else CAMP_KINDS})
	var sites := world.objective_sites.duplicate()
	_mix(sites, rng)
	for i in sites.size():
		if i < SHRINES:
			plan.shrines.append(sites[i])
		elif i < SHRINES + RELICS:
			plan.relics.append(sites[i])
	return plan

## Seeded Fisher-Yates (Array.shuffle would differ between peers).
static func _mix(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: Variant = a[i]
		a[i] = a[j]
		a[j] = t

# --- setup --------------------------------------------------------------------------------------------------------

## Called by the match before it spawns anybody.
func build(world: WorldMap) -> void:
	map = world
	var seed_value := int(Net.settings.get("map_seed", 0))
	map.generate(seed_value)
	map.build_grid_nav()
	team_total = team_count(Net.roster.size())
	var plan := layout(map, team_total, seed_value)
	bases = plan.bases
	zones = plan.zones
	relic_spots = plan.relics
	lair = plan.lair
	for camp: Dictionary in plan.camps:
		camp.left = camp.kinds.size()
		camps.append(camp)
	for pos: Vector2 in plan.shrines:
		shrines.append({"pos": pos, "owner": -1, "progress": {}})
	map.spawn_points = bases

## Called by the match for each player, in slot order, before add_child.
func seat(p: Player, id: int, index: int) -> void:
	p.team = index % team_total
	team_of[id] = p.team
	p.friendly_fire = false
	p.position = _spawn_at(p.team, index / team_total)

func _spawn_at(team: int, place: int) -> Vector2:
	return bases[team] + Vector2.from_angle(place * TAU / 4.0 + PI / 4.0) * 70.0

func respawn_point(id: int) -> Vector2:
	var p: Player = arena._players[id]
	return _spawn_at(p.team, p.player_index / team_total)

func _ready() -> void:
	hud.raid = self
	var rng := RandomNumberGenerator.new()
	rng.seed = int(Net.settings.get("map_seed", 0)) + 1
	for i in camps.size():
		for kind: String in camps[i].kinds:
			add_creep(next_creep_id(), kind, i, camps[i].pos + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(40.0, 170.0))
	horde.name = "Horde"   # fixed: RPC paths must match on every peer
	horde.raid = self
	add_child(horde)
	var marks := ExtractionHud.Marks.new()
	marks.raid = self
	map.add_child(marks)
	var me: Player = arena._players.get(Net.local_id())
	var seen := MapDiscovery.new()
	seen.setup()
	seen.tracks = func(p: Player) -> bool: return me != null and p.team == me.team
	add_child(seen)
	var minimap := Minimap.new()
	minimap.overlay = hud.draw_minimap
	add_child(minimap)
	minimap.setup(map, seen)
	var cam := get_tree().get_first_node_in_group("camera") as GameCamera
	if cam:
		cam.limit_left = int(map.bounds.position.x)
		cam.limit_top = int(map.bounds.position.y)
		cam.limit_right = int(map.bounds.end.x)
		cam.limit_bottom = int(map.bounds.end.y)

func _exit_tree() -> void:
	Player.truce = false

## Every peer, with the same id; camp -1 for the event's creeps.
func add_creep(id: int, kind: String, camp: int, at: Vector2) -> ExtractionCreep:
	var c := ExtractionCreep.new()
	c.name = "creep%d" % id
	c.raid = self
	c.id = id
	c.camp = camp
	c.kind = kind
	c.position = at
	map.add_child(c)
	creeps[id] = c
	return c

func next_creep_id() -> int:
	return creeps.size() + 1   # creeps are never removed from the dictionary

## Host only, at match go.
func start() -> void:
	_net_phase.rpc(Phase.GATHER)
	for i in CRATES:
		_add_crate()
	for pos in relic_spots:
		_add_loot(pos, 0, -1, true)

## Host only: a crate somewhere on open ground, away from the bases.
func _add_crate() -> void:
	var pos := map.random_open_point()
	for attempt in 20:
		if bases.all(func(b: Vector2) -> bool: return b.distance_to(pos) > CRATE_BASE_CLEAR):
			break
		pos = map.random_open_point()
	_add_loot(pos, randi_range(CRATE_VALUE.x, CRATE_VALUE.y))

# --- queries ------------------------------------------------------------------------------------------------------

func running() -> bool:
	return (phase == Phase.GATHER or phase == Phase.EXTRACT) and not arena._over

## In the raid and on their feet.
func active(id: int) -> bool:
	return arena._players.has(id) and not out.has(id) and not arena._players[id].down

## Zones take loot only after the horde is called, so nobody leaves before the choice is on the table.
func zones_open() -> bool:
	return phase == Phase.EXTRACT and horde.open

func zone_at(pos: Vector2) -> int:
	for i in zones.size():
		if zones[i].distance_to(pos) <= ZONE_RADIUS:
			return i
	return -1

func can_take(entry: Dictionary, id: int) -> bool:
	var p: Player = arena._players[id]
	return (entry.team < 0 or entry.team == p.team) and not (entry.relic and relics.has(id))

func team_value(values: Dictionary, team: int) -> int:
	return team_totals(values, team_of, team_total)[team]

# --- every frame --------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not running():
		return
	for id: int in out:   # a respawn already under way when the truce ended must not bring back someone who is out
		if arena._players.has(id) and not arena._players[id].down:
			_remove(arena._players[id])
	_follow()
	_regen(delta)
	_count_bars(delta)
	if phase == Phase.GATHER and not _warned and arena._time_left <= PHASE_WARNING:
		_warned = true
		arena._say("Truce ends in %d s   something is stirring..." % int(PHASE_WARNING), 2.5)
		Sfx.play("coin")
	if multiplayer.is_server():
		_host_tick(delta)

func _count_bars(delta: float) -> void:
	for id: int in arena._players:
		if zones_open() and active(id) and zone_at(arena._players[id].global_position) >= 0:
			progress[id] = progress.get(id, 0.0) + delta
		else:
			progress.erase(id)
	for site in shrines:
		if site.owner >= 0:
			continue
		var present: Array = []
		for id: int in arena._players:
			if active(id) and site.pos.distance_to(arena._players[id].global_position) <= SITE_RADIUS:
				present.append(arena._players[id].team)
		var team := holding_team(present)
		if team >= 0:
			site.progress[team] = site.progress.get(team, 0.0) + delta

func _host_tick(delta: float) -> void:
	for id: int in arena._players.keys():
		if not active(id):
			continue
		var p: Player = arena._players[id]
		for lid: int in loot.keys():
			if loot[lid].pos.distance_to(p.global_position) <= TAKE_RADIUS and can_take(loot[lid], id):
				_net_take.rpc(lid, id)
		if relics.has(id) and bases[p.team].distance_to(p.global_position) <= BASE_RADIUS:
			_net_deliver.rpc(id)
		if progress.get(id, 0.0) >= EXTRACT_STAY:
			_net_extracted.rpc(id, horde.leave(p, carried.get(id, 0)))
	if phase == Phase.EXTRACT:
		horde.tick(delta)
	for i in shrines.size():
		var site: Dictionary = shrines[i]
		if site.owner >= 0:
			continue
		for team: int in site.progress:
			if site.progress[team] >= HOLD_STAY:
				_net_shrine.rpc(i, team)
				_add_loot(site.pos, HOLD_REWARD, team)
				break
	if phase == Phase.GATHER:
		_crate_in -= delta
		if _crate_in <= 0.0:
			_crate_in = CRATE_EVERY
			if loot.size() < CRATES:
				_add_crate()
	_sync -= delta
	if _sync <= 0.0:
		_sync = SYNC_EVERY
		_send_creeps()
	if phase == Phase.GATHER and arena._time_left <= 0.0:
		_net_phase.rpc(Phase.EXTRACT)
	elif phase == Phase.EXTRACT and (arena._time_left <= 0.0 or arena._players.keys().all(func(id: int) -> bool: return out.has(id))):
		_finish()

func _finish() -> void:
	var team := winner_team(banked, arena._deaths, team_of, team_total)
	var best := 0
	for id: int in arena._players:
		if arena._players[id].team == team and (best == 0 or banked.get(id, 0) > banked.get(best, 0)):
			best = id
	arena._end.rpc(best, team)
	if Net.solo:
		Net.settings.map_seed = randi()   # "Play again" is a new map

## Health comes back after a quiet spell. Owner of the player only.
func _regen(delta: float) -> void:
	for id: int in arena._players:
		var p: Player = arena._players[id]
		if not p.owns() or not active(id):
			_health.erase(id)
			continue
		var h: Dictionary = _health.get_or_add(id, {"hp": p.hp, "wait": 0.0, "bank": 0.0})
		if p.hp < h.hp:
			h.wait = REGEN_DELAY
		h.wait -= delta
		if h.wait <= 0.0 and p.hp < p.max_hp:
			h.bank += p.max_hp * REGEN_RATE * delta
			if h.bank >= 1.0:
				p.heal(int(h.bank))
				h.bank -= int(h.bank)
				p._net_hp.rpc(p.hp)
		h.hp = p.hp

## Out of the raid (or dead until it ends): the camera follows somebody still in it, a teammate first.
func _follow() -> void:
	var cam := get_tree().get_first_node_in_group("camera") as GameCamera
	var me: Player = arena._players.get(Net.local_id())
	if cam == null or me == null:
		return
	if not out.has(Net.local_id()):
		cam.target = me
		return
	var watched := cam.target as Player
	if watched and watched != me and not watched.down:
		return
	var pick: Player = null
	for p: Player in arena._players.values():
		if not p.down and (pick == null or p.team == me.team):
			pick = p
	if pick:
		cam.target = pick

# --- events from the match ----------------------------------------------------------------------------------------

## Every peer, from Player.fragged; only the host acts.
func on_fragged(victim: Player) -> void:
	if multiplayer.is_server() and not out.has(victim.peer_id):
		_drop(victim.peer_id, victim.global_position, phase == Phase.EXTRACT)

## Host only: a player disconnected (still in arena._players when this is called).
func on_left(id: int) -> void:
	if multiplayer.is_server() and running() and arena._players.has(id) and not out.has(id):
		_drop(id, arena._players[id].global_position, false)

## Host only: everything carried falls where they were, for anyone to take. `dead`: they are out of the raid.
func _drop(id: int, pos: Vector2, dead: bool) -> void:
	if carried.get(id, 0) > 0:
		_add_loot(pos + Vector2(22, 0), carried[id])
	if relics.has(id):
		_add_loot(pos - Vector2(22, 0), 0, -1, true)
	_net_dropped.rpc(id, dead)

## Host only, from a creep that just died.
func creep_killed(c: ExtractionCreep, killer: Player) -> void:
	var at := c.global_position
	var camp := c.camp
	_net_creep_died.rpc(c.id)
	if camp < 0:
		if c.kind == "behemoth":
			horde.drop_pile(at)
		return   # chasers drop nothing: they are the price, not the prize
	_add_loot(at, CREEP_VALUE[c.kind])
	if camps[camp].left == 0 and camps[camp].bounty:
		_add_loot(camps[camp].pos, CAMP_REWARD, killer.team)

func _add_loot(pos: Vector2, value: int, team := -1, relic := false) -> void:
	_net_loot.rpc(_next_loot, pos, value, team, relic)
	_next_loot += 1

func _send_creeps() -> void:
	var ids := PackedInt32Array()
	var at := PackedVector2Array()
	for c: ExtractionCreep in creeps.values():
		if not c.down and c.position.distance_squared_to(c.sent_pos) > 4.0:
			c.sent_pos = c.position
			ids.append(c.id)
			at.append(c.position)
	if not ids.is_empty():
		_net_creep_moves.rpc(ids, at)

# --- host -> everyone ---------------------------------------------------------------------------------------------

@rpc("authority", "call_local", "reliable")
func _net_phase(next: Phase) -> void:
	phase = next
	Player.truce = next == Phase.GATHER
	if next == Phase.GATHER:
		arena._time_left = GATHER_TIME
		arena._say("GATHER!   truce: loot, quests, creeps", 3.0)
	elif next == Phase.EXTRACT:
		arena._time_left = EXTRACT_TIME
		for p: Player in arena._players.values():
			p.no_respawn = true
		arena._say("A BEHEMOTH WAKES!   truce over, no respawns", 3.5)
		Sfx.play("ult")

@rpc("authority", "call_local", "reliable")
func _net_loot(id: int, pos: Vector2, value: int, team: int, relic: bool) -> void:
	loot[id] = {"pos": pos, "value": value, "team": team, "relic": relic}

@rpc("authority", "call_local", "reliable")
func _net_take(id: int, peer: int) -> void:
	var entry: Dictionary = loot.get(id, {})
	var p: Player = arena._players.get(peer)
	if entry.is_empty() or p == null:
		return
	loot.erase(id)
	if entry.relic:
		relics[peer] = true
		p.float_text("RELIC! take it to your base", ExtractionHud.RELIC, 20)
	else:
		carried[peer] = carried.get(peer, 0) + entry.value
		p.float_text("+%d" % entry.value, ExtractionHud.GOLD, 18)
	if peer == Net.local_id():
		Sfx.play("pickup")

@rpc("authority", "call_local", "reliable")
func _net_deliver(peer: int) -> void:
	var p: Player = arena._players.get(peer)
	if p == null or not relics.erase(peer):
		return
	carried[peer] = carried.get(peer, 0) + RELIC_REWARD
	p.float_text("RELIC DELIVERED  +%d" % RELIC_REWARD, ExtractionHud.RELIC, 22)
	arena._say("%s team delivered a relic" % TEAM_NAMES[p.team], 1.8)
	Sfx.play("coin")

@rpc("authority", "call_local", "reliable")
func _net_dropped(peer: int, dead: bool) -> void:
	carried.erase(peer)
	relics.erase(peer)
	if dead:
		out[peer] = "dead"

@rpc("authority", "call_local", "reliable")
func _net_shrine(index: int, team: int) -> void:
	shrines[index].owner = team
	arena._say("%s team took a shrine" % TEAM_NAMES[team], 1.8)
	Sfx.play("coin")

## The host's word is final, even if this peer saw the player die in the same instant.
@rpc("authority", "call_local", "reliable")
func _net_extracted(peer: int, bonus: int) -> void:
	var p: Player = arena._players.get(peer)
	if p == null:
		return
	var value: int = carried.get(peer, 0) + bonus
	out[peer] = "extracted"
	banked[peer] = banked.get(peer, 0) + value
	arena._score[peer] = banked[peer]
	carried.erase(peer)
	relics.erase(peer)
	progress.erase(peer)
	_remove(p)
	arena._say("%s extracted with %d%s" % [p.display_name, value, "   (+%d escort bonus)" % bonus if bonus > 0 else ""], 2.0)
	Sfx.play("coin")

## Takes a player out of the world for the rest of the match.
static func _remove(p: Player) -> void:
	p.no_respawn = true
	p.down = true
	p.visible = false
	p.collision_layer = 0
	p.set_physics_process(false)

@rpc("authority", "call_local", "reliable")
func _net_creep_attack(id: int, dir: Vector2) -> void:
	if creeps.has(id):
		creeps[id].windup(dir)

@rpc("authority", "call_remote", "reliable")
func _net_creep_hp(id: int, value: int) -> void:
	if creeps.has(id):
		creeps[id].hp = value

@rpc("authority", "call_local", "reliable")
func _net_creep_died(id: int) -> void:
	var c: ExtractionCreep = creeps.get(id)
	if c == null:
		return
	c.die()
	if c.camp < 0:
		if c.kind == "behemoth":
			arena._say("THE BEHEMOTH IS DOWN!   its hoard is on the ground", 3.0)
			Sfx.play("coin")
		return
	var camp: Dictionary = camps[c.camp]
	camp.left -= 1
	if camp.left == 0 and camp.bounty:
		arena._say("Bounty camp cleared!", 1.8)
		Sfx.play("coin")

@rpc("authority", "call_remote", "unreliable_ordered")
func _net_creep_moves(ids: PackedInt32Array, at: PackedVector2Array) -> void:
	for i in mini(ids.size(), at.size()):
		if creeps.has(ids[i]):
			creeps[ids[i]].net_pos = at[i]

# --- results ------------------------------------------------------------------------------------------------------

func result_title(team: int) -> String:
	if team < 0:
		return "Draw: %s" % ("nobody extracted anything" if banked.values().all(func(v: int) -> bool: return v == 0) else "a tie")
	return "%s team wins with %d!" % [TEAM_NAMES[team], team_value(banked, team)]

func award_rows() -> Array[Dictionary]:
	var best := 0
	for id: int in banked:
		if arena._players.has(id) and banked[id] > banked.get(best, 0):
			best = id
	var rows: Array[Dictionary] = []
	if best != 0:
		rows.append({"title": "Pack Mule", "who": arena._name_of(best), "detail": "extracted %d" % banked[best]})
	return rows

# --- bots ---------------------------------------------------------------------------------------------------------

## True when a bot should still be after the Behemoth or its pile rather than leaving.
static func wants_hoard(carrying: int, hp_frac: float, time_left: float, alone := false) -> bool:
	return not alone and carrying < BOT_GREED and hp_frac >= BOT_LOW_HP and time_left > BOT_LEAVE_BY

## Extraction phase. A bot with a human teammate stays with them and does what they are near; the others go for the
## Behemoth, then its pile, while wants_hoard; else the nearest zone.
## ponytail: each bot decides alone (no team call, no rival headcount at the lair); a shared plan if they look foolish.
func _bot_exit(p: Player) -> Vector2:
	var me := p.global_position
	var hp := float(p.hp) / maxf(p.max_hp, 1.0)
	var time_left: float = arena._time_left
	var anchor: Player = null
	for other: Player in arena._players.values():
		if other != p and other.team == p.team and other.ai == null and active(other.peer_id):
			anchor = other
	var leave := _nearest(me, zones)
	if anchor:
		if hp < BOT_LOW_HP or time_left <= BOT_LEAVE_BY * 0.5:
			return leave
		if me.distance_to(anchor.global_position) > BOT_ESCORT:
			return anchor.global_position
		if zone_at(anchor.global_position) >= 0:
			return zones[zone_at(anchor.global_position)]
		if anchor.global_position.distance_to(lair) > BOT_PILE_RADIUS + BOT_ESCORT:
			return anchor.global_position
	elif not wants_hoard(carried.get(p.peer_id, 0), hp, time_left,
			horde.open and not arena._players.keys().any(func(id: int) -> bool: return id != p.peer_id and active(id))):
		return leave
	if horde.monster == null or not horde.monster.down:
		return horde.monster.global_position if horde.monster else lair
	var best := Vector2.INF
	for entry: Dictionary in loot.values():
		if can_take(entry, p.peer_id) and entry.pos.distance_to(lair) <= BOT_PILE_RADIUS \
				and me.distance_squared_to(entry.pos) < me.distance_squared_to(best):
			best = entry.pos
	if best.is_finite():
		return best
	return anchor.global_position if anchor else leave

## Where a bot waits for the Behemoth: its team's side of the lair, outside the slam.
func muster_point(team: int, id: int) -> Vector2:
	var at := lair + Vector2.from_angle(team * TAU / team_total + (id % 3 - 1) * 0.3) * BOT_MUSTER
	return at if map.is_reachable(at) else lair

## Where a bot should walk right now (ExtractionBot handles any fighting on the way).
func bot_goal(p: Player) -> Vector2:
	var me := p.global_position
	var id := p.peer_id
	if phase == Phase.EXTRACT:
		return _bot_exit(p)
	var human_mate: bool = arena._players.values().any(func(o: Player) -> bool: return o != p and o.team == p.team and o.ai == null and active(o.peer_id))
	if arena._time_left <= PHASE_WARNING and not human_mate:   # the announcement: bank a big load, else gather at the lair
		return _nearest(me, zones) if carried.get(id, 0) >= BOT_GREED else muster_point(p.team, id)
	if float(p.hp) / maxf(p.max_hp, 1.0) < BOT_LOW_HP:
		return bases[p.team]
	var anchor := me
	for other: Player in arena._players.values():
		if other != p and other.team == p.team and other.ai == null and active(other.peer_id):
			anchor = other.global_position
			if me.distance_to(anchor) > BOT_ESCORT:
				return anchor
	if relics.has(id):
		return bases[p.team]
	var best := Vector2.INF
	var best_cost := INF
	var options: Array = []   # [pos, cost multiplier]
	for entry: Dictionary in loot.values():
		if can_take(entry, id):
			options.append([entry.pos, 0.6])
	for site in shrines:
		if site.owner < 0 and _ahead(site.progress, p.team):
			options.append([site.pos, 1.0])
	for c: ExtractionCreep in creeps.values():
		if not c.down and c.camp >= 0:
			options.append([c.global_position, 0.8 if camps[c.camp].bounty else 1.2])
	for o: Array in options:
		var cost: float = anchor.distance_to(o[0]) * o[1]
		if cost < best_cost:
			best_cost = cost
			best = o[0]
	return best if best.is_finite() else bases[p.team]

## False when another team has the better claim on a shrine: rival bots must not wait each other out inside it.
static func _ahead(claims: Dictionary, team: int) -> bool:
	var mine: float = claims.get(team, 0.0)
	return claims.keys().all(func(t: int) -> bool: return t == team or claims[t] < mine or (claims[t] == mine and t > team))

static func _nearest(from: Vector2, points: Array[Vector2]) -> Vector2:
	var best := points[0]
	for q in points:
		if from.distance_squared_to(q) < from.distance_squared_to(best):
			best = q
	return best
