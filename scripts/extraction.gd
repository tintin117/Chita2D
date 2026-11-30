class_name Extraction extends ExtractionLevel
## The night half of Extraction (scenes/pvp_match.gd adds this as "Night"), on a generated WorldMap, after a day at the
## camp (ExtractionDay). Arrive through the gate, gather what the camp needs, then hold the gate to get home with what
## you carry. Being out there fills the threat bar (gathering and kills fill it faster); full, the Demon wakes and its
## horde hunts you until you leave (ExtractionHorde). A fallen player drops their pack and stays down until a teammate
## stands by them. Dawn brings the haul home (ExtractionRules.dawn) and the next day starts at the camp.
## The host owns loot, gathering, creeps, threat, revives and extraction; every peer mirrors them from reliable RPCs. The
## gate, gathering and revive bars are also counted on every peer, for display only.

enum Phase { WAIT, RAID, DONE }

# --- tuning (first guesses, none playtested); the camp's food, buildings and costs are in ExtractionRules
const NIGHT_TIME := 360.0       ## seconds until dawn; whoever is still out then comes home with nothing
const GATE_SEALED := 30.0       ## seconds after arrival before the gate can take anyone home
const GATE_HOLD := 12.0         ## charge needed to go home (one player charges 1 per second)
const GATE_HELPER := 0.35       ## each further player in the gate charges it this much faster
const GATE_DECAY := 2.0         ## charge lost per second while the gate stands empty
const GATE_RADIUS := 200.0
const THREAT_MAX := 100.0
const THREAT_STIR := 60.0       ## from here small packs come looking
const THREAT_PER_SEC := 0.45    ## about 3.5 minutes of just being there
const THREAT_PER_DAY := 0.1     ## night n: the passive rate times 1 + this * (n - 1)
const HP_PER_DAY := 0.1         ## night n: creep health times 1 + this * (n - 1)
const DAMAGE_PER_DAY := 0.06    ## ... and their damage
const ESSENCE_CHANCE := 0.4     ## a slain horde chaser leaves essence this often
const THREAT_GATHER := 0.6      ## per unit gathered
const THREAT_KILL := 1.0
const GATHER_TIME := 1.2        ## seconds per unit
const GATHER_RADIUS := 90.0
const TAKE_RADIUS := 48.0
const REVIVE_TIME := 4.0
const REVIVE_RADIUS := 90.0
const REVIVE_HP := 0.4
const MEAT := 1                 ## meat a camp creep drops
const NODES_PER_CHAMBER := 3
const NODE_RING := 170.0
const NEAR_CHAMBERS := 5        ## this many chambers nearest the gate are poor and unguarded
const NEAR_AMOUNT := 3
const FAR_AMOUNT := 6
const CACHE_AMOUNT := 8         ## the alcoves
## What the chambers near the gate and far from it grow: two nodes of a main kind and one extra each. Dealt out in a
## shuffled order, so every night has all of them somewhere. Meat and most essence come from creeps.
const NEAR_MAINS := ["wood", "wood", "stone", "veg", "seed"]
const NEAR_EXTRAS := ["stone", "veg", "wood", "stone", "seed"]
const FAR_MAINS := ["iron", "iron", "herb", "wood", "stone"]
const FAR_EXTRAS := ["herb", "veg", "iron", "seed", "veg"]
const CACHES := ["iron", "herb", "essence", "essence", "seed", "veg"]
const CAMP_KINDS := ["grunt", "grunt", "archer"]
const GATE_CHAMBER := 0         ## a corner of the WorldMap grid
const REGEN_DELAY := 6.0        ## seconds without damage before health comes back (there are no heal drops on this map)
const REGEN_RATE := 0.05        ## of max HP per second
const SYNC_EVERY := 0.1         ## host: creep positions and threat
const BOT_ESCORT := 450.0       ## a bot with a human teammate stays about this close
const BOT_LOW_HP := 0.35
const BOT_LEAVE_BY := 90.0      ## a bot on its own heads home once this little of the night is left
const BOT_RESCUE := 2500.0      ## a bot walks this far to pull a teammate up
const BOT_PLENTY := 60.0        ## px a node seems further for each unit of its kind the camp already has

var phase := Phase.WAIT
var gate := Vector2.ZERO        ## where everyone arrives, and the only way home
var lair := Vector2.ZERO        ## where the Demon wakes
var camps: Array[Dictionary] = []  ## creep camps: {pos, kinds}
var nodes: Array[Dictionary] = []  ## {pos, kind, left}
var loot := {}                  ## id -> {pos, kind, amount}: piles on the ground
var carried := {}               ## peer -> {kind: amount} in their pack
var haul := {}                  ## kind -> amount brought home today
var out := {}                   ## peer -> true: home, out of this expedition
var charge := 0.0               ## the gate's
var gathering := {}             ## peer -> {node, t}
var reviving := {}              ## downed peer -> seconds a teammate has stood by
var threat := 0.0
var creeps := {}                ## id -> ExtractionCreep (kept, hidden, after death: spells may still hold a reference)
var horde := ExtractionHorde.new()
var view: ExtractionNightView
var screen: ExtractionPanel.Dawn
var _next_loot := 1
var _health := {}               ## owned peer -> {hp, wait, bank}: regeneration
var _sync := 0.0

# --- rules (pure, tested in tests/test_extraction.gd) -------------------------------------------------------------

static func threat_rate(day: int, ward: int) -> float:
	return THREAT_PER_SEC * (1.0 + THREAT_PER_DAY * (day - 1)) * (1.0 - ExtractionRules.WARD_SLOW * ward)

## Gate charge per second with `inside` players in it: standing together gets everyone home sooner, and so does the
## camp's Watchtower.
static func gate_rate(inside: int, tower := 0) -> float:
	return 0.0 if inside <= 0 else (1.0 + GATE_HELPER * (inside - 1)) * (1.0 + ExtractionRules.TOWER_SPEED * tower)

## Where everything goes on a generated map. Deterministic for a map seed, so every peer builds the same night.
## Chambers far from the gate hold more, rarer things and are guarded.
static func layout(world: WorldMap, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var at := func(i: int) -> Vector2: return world.center_of(world.cell_of(world.chambers[i].c * WorldMap.TILE))
	var home: Vector2 = at.call(GATE_CHAMBER)
	var rest: Array = range(WorldMap.GRID.x * WorldMap.GRID.y).filter(func(i: int) -> bool: return i != GATE_CHAMBER)
	rest.sort_custom(func(a: int, b: int) -> bool:
		var da := home.distance_squared_to(at.call(a))
		var db := home.distance_squared_to(at.call(b))
		return da < db if da != db else a < b)
	var plan := {"gate": home, "lair": at.call(rest.pop_back()), "camps": [] as Array[Dictionary],
		"nodes": [] as Array[Dictionary]}
	var mains: Array = [NEAR_MAINS.duplicate(), FAR_MAINS.duplicate()]
	var extras: Array = [NEAR_EXTRAS.duplicate(), FAR_EXTRAS.duplicate()]
	for deck: Array in mains + extras:
		_mix(deck, rng)
	for n in rest.size():
		var centre: Vector2 = at.call(rest[n])
		var far := int(n >= NEAR_CHAMBERS)
		var slot := n - far * NEAR_CHAMBERS
		var spin := rng.randf() * TAU
		for k in NODES_PER_CHAMBER:
			var pos := centre + Vector2.from_angle(spin + k * TAU / NODES_PER_CHAMBER) * NODE_RING
			var deck: Array = (mains if k < NODES_PER_CHAMBER - 1 else extras)[far]
			plan.nodes.append({"pos": pos if world.is_reachable(pos) else centre, "kind": deck[slot % deck.size()],
				"left": FAR_AMOUNT if far else NEAR_AMOUNT})
		if far:
			plan.camps.append({"pos": centre, "kinds": CAMP_KINDS})
	var sites := world.objective_sites.duplicate()
	_mix(sites, rng)
	var caches: Array = CACHES.duplicate()
	_mix(caches, rng)
	for i in sites.size():
		plan.nodes.append({"pos": sites[i], "kind": caches[i % caches.size()], "left": CACHE_AMOUNT})
	return plan

## Seeded Fisher-Yates (Array.shuffle would differ between peers).
static func _mix(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: Variant = a[i]
		a[i] = a[j]
		a[j] = t

# --- setup --------------------------------------------------------------------------------------------------------

func build(world: WorldMap) -> void:
	map = world
	camp = Net.settings.camp
	var seed_value := int(Net.settings.get("map_seed", 0))
	map.generate(seed_value)
	map.build_grid_nav()
	var plan := layout(map, seed_value)
	gate = plan.gate
	lair = plan.lair
	camps = plan.camps
	nodes = plan.nodes
	map.spawn_points = [gate] as Array[Vector2]

func make_bot() -> BotBrain:
	var bot := ExtractionBot.new()
	bot.raid = self
	return bot

func _spawn_at(place: int) -> Vector2:
	return gate + Vector2.from_angle(place * TAU / 8.0) * 90.0

func _ready() -> void:
	var screen_hud := ExtractionHud.new()
	screen_hud.raid = self
	hud = screen_hud
	equip_all()
	for p: Player in arena._players.values():
		var focus: int = ExtractionRules.member(camp, p.peer_id).focus
		if focus > 0 and p.spells.size() > Player.ULT_SLOT:
			p.ult_charge = p.hero.ult_cost * minf(ExtractionRules.FOCUS_CHARGE * focus, 1.0)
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
	var seen := MapDiscovery.new()
	seen.setup()
	seen.tracks = func(_p: Player) -> bool: return true
	add_child(seen)
	var minimap := Minimap.new()
	minimap.overlay = hud.draw_minimap
	add_child(minimap)
	minimap.setup(map, seen)
	limit_camera(map.bounds)
	view = ExtractionNightView.new()
	view.raid = self
	view.build()

## Every peer, with the same id; camp_index -1 for the Demon and its horde.
func add_creep(id: int, kind: String, camp_index: int, at: Vector2) -> ExtractionCreep:
	var c := ExtractionCreep.new()
	c.name = "creep%d" % id
	c.raid = self
	c.id = id
	c.camp = camp_index
	c.kind = kind
	c.position = at
	map.add_child(c)
	creeps[id] = c
	return c

func next_creep_id() -> int:
	return creeps.size() + 1   # creeps are never removed from the dictionary

func start() -> void:
	_net_start.rpc()

# --- queries ------------------------------------------------------------------------------------------------------

func running() -> bool:
	return phase == Phase.RAID and not arena._over

## Out in the world and on their feet.
func active(id: int) -> bool:
	return arena._players.has(id) and not out.has(id) and not arena._players[id].down

func in_gate(pos: Vector2) -> bool:
	return gate.distance_to(pos) <= GATE_RADIUS

func gate_users() -> Array:
	return arena._players.keys().filter(func(id: int) -> bool: return active(id) and in_gate(arena._players[id].global_position))

## Seconds until the gate can be used.
func sealed_for() -> float:
	return maxf(GATE_SEALED - (NIGHT_TIME - arena._time_left), 0.0)

func capacity() -> int:
	return ExtractionRules.capacity(camp)

func room(id: int) -> int:
	return capacity() - ExtractionRules.total(carried.get(id, {}))

## How much of one kind is in everybody's packs.
func team_carrying(kind: String) -> int:
	return carried.values().reduce(func(sum: int, pack: Dictionary) -> int: return sum + pack.get(kind, 0), 0)

## Suppers the camp will have tomorrow, counting what has been brought home so far.
func suppers() -> int:
	var raw: int = camp.stock.veg + camp.stock.meat + haul.get("veg", 0) + haul.get("meat", 0)
	return ExtractionRules.total(camp.pantry) + raw / ExtractionRules.RAW_MEAL

## The node `id` would gather from where they stand, or -1.
func node_for(id: int) -> int:
	var me: Vector2 = arena._players[id].global_position
	var best := -1
	var best_d := GATHER_RADIUS
	for i in nodes.size():
		var d := me.distance_to(nodes[i].pos)
		if nodes[i].left > 0 and d <= best_d:
			best = i
			best_d = d
	return best

## Where a teammate has to stand to pull up a body at `pos` (a body in the water is reached from the bank).
func rescue_spot(pos: Vector2) -> Vector2:
	if map == null or map.is_reachable(pos):
		return pos
	var c := map._nav_nearest_open(pos)
	return map.nav_point(c) if c.x >= 0 else gate

# --- every frame --------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not running():
		return
	_follow()
	_regen(delta)
	_count_bars(delta)
	if multiplayer.is_server():
		_host_tick(delta)

func _count_bars(delta: float) -> void:
	var inside := gate_users().size()
	if inside > 0 and sealed_for() <= 0.0:
		charge += delta * gate_rate(inside, ExtractionRules.level(camp, "tower"))
	else:
		charge = maxf(charge - delta * GATE_DECAY, 0.0)
	for id: int in arena._players:
		var node := node_for(id) if active(id) and room(id) > 0 else -1
		if node < 0:
			gathering.erase(id)
		else:
			if gathering.get(id, {}).get("node", -1) != node:
				gathering[id] = {"node": node, "t": 0.0}
			gathering[id].t += delta
		var body: Player = arena._players[id]
		var spot := rescue_spot(body.global_position) if body.down and not out.has(id) else Vector2.INF
		if spot.is_finite() and arena._players.keys().any(func(o: int) -> bool:
				return active(o) and arena._players[o].global_position.distance_to(spot) <= REVIVE_RADIUS):
			reviving[id] = reviving.get(id, 0.0) + delta
		else:
			reviving.erase(id)

func _host_tick(delta: float) -> void:
	for id: int in arena._players.keys():
		if reviving.get(id, 0.0) >= REVIVE_TIME:
			_net_revive.rpc(id, rescue_spot(arena._players[id].global_position))
		if not active(id):
			continue
		var p: Player = arena._players[id]
		for lid: int in loot.keys():
			if room(id) > 0 and loot[lid].pos.distance_to(p.global_position) <= TAKE_RADIUS:
				_net_take.rpc(lid, id)
		var g: Dictionary = gathering.get(id, {})
		if g.get("t", 0.0) >= GATHER_TIME and nodes[g.node].left > 0 and room(id) > 0:
			_net_gather.rpc(g.node, id)
			add_threat(THREAT_GATHER)
	if charge > 0.0:
		horde.ambush(gate)
	if charge >= GATE_HOLD:
		_net_extracted.rpc(PackedInt32Array(gate_users()))
	add_threat(delta * threat_rate(camp.day, ExtractionRules.level(camp, "ward")))
	horde.tick(delta)
	_sync -= delta
	if _sync <= 0.0:
		_sync = SYNC_EVERY
		_send_creeps()
		_net_threat.rpc(threat)
	# dawn, or nobody left standing out there
	if arena._time_left <= 0.0 or not arena._players.keys().any(active):
		_net_dawn.rpc(ExtractionRules.dawn(camp, haul))

## Host only.
func add_threat(amount: float) -> void:
	threat = minf(threat + amount, THREAT_MAX)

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

## Once home, the camera follows somebody still out there.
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
	for p: Player in arena._players.values():
		if not p.down:
			cam.target = p
			return

# --- events from the match ----------------------------------------------------------------------------------------

## Every peer, from Player.fragged; only the host acts.
func on_fragged(victim: Player) -> void:
	if multiplayer.is_server() and running() and not out.has(victim.peer_id):
		_drop(victim.peer_id, rescue_spot(victim.global_position))

## Host only: a player disconnected (still in arena._players when this is called).
func on_left(id: int) -> void:
	if multiplayer.is_server() and running() and arena._players.has(id) and not out.has(id):
		_drop(id, rescue_spot(arena._players[id].global_position))

## Host only: the whole pack falls where they were, for anyone to pick up.
func _drop(id: int, pos: Vector2) -> void:
	var pack: Dictionary = carried.get(id, {})
	var i := 0
	for kind: String in pack:
		if pack[kind] > 0:
			_add_loot(pos + Vector2.from_angle(i * TAU / pack.size()) * 28.0, kind, pack[kind])
		i += 1
	_net_dropped.rpc(id)

## Host only, from a creep that just died.
func creep_killed(c: ExtractionCreep, _killer: Player) -> void:
	var at := c.global_position
	var from_camp := c.camp >= 0
	_net_creep_died.rpc(c.id)
	add_threat(THREAT_KILL)
	if from_camp:
		_add_loot(at, "meat", MEAT)
	elif c.kind == "demon":
		horde.drop_pile(at)
	elif randf() < ESSENCE_CHANCE:
		_add_loot(at, "essence", 1)

func _add_loot(pos: Vector2, kind: String, amount: int) -> void:
	_net_loot.rpc(_next_loot, pos, kind, amount)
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
func _net_start() -> void:
	phase = Phase.RAID
	arena._time_left = NIGHT_TIME
	for p: Player in arena._players.values():
		p.no_respawn = true
	arena._say("NIGHT %d   gather, and get home before the Demon wakes" % camp.day, 3.5)

@rpc("authority", "call_local", "reliable")
func _net_loot(id: int, pos: Vector2, kind: String, amount: int) -> void:
	loot[id] = {"pos": pos, "kind": kind, "amount": amount}

func _give(peer: int, kind: String, amount: int) -> void:
	var pack: Dictionary = carried.get_or_add(peer, {})
	pack[kind] = pack.get(kind, 0) + amount
	var p: Player = arena._players[peer]
	p.float_text("+%d %s" % [amount, ExtractionRules.NAMES[kind]], ExtractionRules.COLORS[kind], 18)
	if peer == Net.local_id():
		Sfx.play("pickup")

## Takes as much of a pile as fits in the pack; the rest stays on the ground.
@rpc("authority", "call_local", "reliable")
func _net_take(id: int, peer: int) -> void:
	var entry: Dictionary = loot.get(id, {})
	if entry.is_empty() or not arena._players.has(peer):
		return
	var amount := mini(entry.amount, room(peer))
	if amount <= 0:
		return
	entry.amount -= amount
	if entry.amount == 0:
		loot.erase(id)
	_give(peer, entry.kind, amount)

@rpc("authority", "call_local", "reliable")
func _net_gather(index: int, peer: int) -> void:
	if nodes[index].left <= 0 or not arena._players.has(peer):
		return
	nodes[index].left -= 1
	if view:
		view.refresh_node(index)
	if gathering.has(peer):
		gathering[peer].t = 0.0
	_give(peer, nodes[index].kind, 1)

@rpc("authority", "call_local", "reliable")
func _net_dropped(peer: int) -> void:
	carried.erase(peer)

@rpc("authority", "call_local", "reliable")
func _net_revive(peer: int, pos: Vector2) -> void:
	var p: Player = arena._players.get(peer)
	reviving.erase(peer)
	if p == null or not p.down or out.has(peer):
		return
	p._net_respawn(pos)   # clears every status; the health is cut down right after
	p.hp = maxi(int(p.max_hp * REVIVE_HP), 1)
	p.hp_changed.emit(p.hp, p.max_hp)
	arena._say("%s is back up" % p.display_name, 1.5)

## The host's word is final, even if this peer saw a player die in the same instant.
@rpc("authority", "call_local", "reliable")
func _net_extracted(peers: PackedInt32Array) -> void:
	var names: PackedStringArray = []
	for peer in peers:
		var p: Player = arena._players.get(peer)
		if p == null or out.has(peer):
			continue
		var pack: Dictionary = carried.get(peer, {})
		for kind: String in pack:
			haul[kind] = haul.get(kind, 0) + pack[kind]
		carried.erase(peer)
		out[peer] = true
		_remove(p)
		names.append(p.display_name)
	charge = 0.0
	if not names.is_empty():
		arena._say("%s made it home" % ", ".join(names), 2.0)
		Sfx.play("coin")

## Takes a player out of the world for the rest of the day.
static func _remove(p: Player) -> void:
	p.down = true
	p.visible = false
	p.collision_layer = 0
	p.set_physics_process(false)

@rpc("authority", "call_remote", "unreliable_ordered")
func _net_threat(value: float) -> void:
	threat = value

## The night is over: `next` is the camp at dawn.
@rpc("authority", "call_local", "reliable")
func _net_dawn(next: Dictionary) -> void:
	phase = Phase.DONE
	camp = next
	Net.settings.camp = next
	arena._over = true
	arena._set_players_active(false)
	arena._match_menu.close()
	arena._banner.modulate.a = 0.0
	hud.visible = false
	Sfx.play("ult" if next.over else "win")
	screen = ExtractionPanel.Dawn.new()
	screen.level = self
	arena._banner.get_parent().add_child(screen)
	arena._banner.get_parent().move_child(screen, arena._match_menu.get_index())   # the Esc menu stays on top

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
	if c.kind == "demon":
		arena._say("THE DEMON IS DOWN!   take its hoard and run", 3.0)
		Sfx.play("coin")

@rpc("authority", "call_remote", "unreliable_ordered")
func _net_creep_moves(ids: PackedInt32Array, at: PackedVector2Array) -> void:
	for i in mini(ids.size(), at.size()):
		if creeps.has(ids[i]):
			creeps[ids[i]].net_pos = at[i]

# --- bots ---------------------------------------------------------------------------------------------------------

## Where a bot should walk right now (ExtractionBot handles any fighting on the way). In order: pull up a fallen
## teammate; stay with a human and gather around them; on its own, gather until full, hurt, late or hunted, then go home.
## ponytail: each bot decides alone (no shared plan, no guarding the gate for a late teammate); a team call if they look foolish.
func bot_goal(p: Player) -> Vector2:
	var me := p.global_position
	var id := p.peer_id
	var hurt := float(p.hp) / maxf(p.max_hp, 1.0) < BOT_LOW_HP
	var late: bool = arena._time_left <= BOT_LEAVE_BY
	if not hurt:
		var bodies: Array[Vector2] = []
		for o: int in arena._players:
			if o != id and not out.has(o) and arena._players[o].down:
				var spot := rescue_spot(arena._players[o].global_position)
				if me.distance_to(spot) <= BOT_RESCUE:
					bodies.append(spot)
		if not bodies.is_empty():
			return _nearest(me, bodies)
	var anchor: Player = null
	for o: Player in arena._players.values():
		if o != p and o.ai == null and active(o.peer_id):
			anchor = o
	if anchor:
		if (hurt and horde.awake) or arena._time_left <= BOT_LEAVE_BY * 0.5 or in_gate(anchor.global_position):
			return gate
		if me.distance_to(anchor.global_position) > BOT_ESCORT:
			return anchor.global_position
	elif hurt or late or horde.awake or room(id) <= 0:
		return gate
	var around := anchor.global_position if anchor else me
	var best := Vector2.INF
	var best_cost := INF
	if room(id) > 0:
		for entry: Dictionary in nodes + loot.values():
			if entry.get("left", 1) <= 0 or (anchor and around.distance_to(entry.pos) > BOT_ESCORT):
				continue
			var have: int = camp.stock[entry.kind] + team_carrying(entry.kind)   # near, and something the camp is short of
			var cost: float = around.distance_to(entry.pos) + BOT_PLENTY * mini(have, 30)
			if cost < best_cost:
				best_cost = cost
				best = entry.pos
	if best.is_finite():
		return best
	return anchor.global_position if anchor else gate

static func _nearest(from: Vector2, points: Array[Vector2]) -> Vector2:
	var best := points[0]
	for q in points:
		if from.distance_squared_to(q) < from.distance_squared_to(best):
			best = q
	return best
