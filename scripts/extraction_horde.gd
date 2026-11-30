class_name ExtractionHorde extends Node
## The Extraction mode's event (Extraction adds this as "Horde"). When extraction opens a Behemoth wakes in its lair: it
## is slow, hits everything around it, and drops a pile of loot anyone may take. Once players gather (or hit it, or take
## too long) the horde comes: waves of chasers that hunt whoever is left in the raid until it ends. The extraction zones
## open a little later, with the horde already on its way, and rivals who extract from the same zone are both paid an
## escort bonus.
## The host decides everything; the Behemoth and the chasers are ExtractionCreeps in Extraction.creeps, so their moves,
## attacks, HP and deaths use the same RPCs as camp creeps.

# --- tuning (first guesses, none playtested); creep stats are in ExtractionCreep.STATS
const DROP_PIECES := 8
const DROP_VALUE := 75           ## per piece: the whole pile is 600, a camp quest pays 80
const DROP_RING := 120.0         ## px: pieces land this far out, so one player cannot sweep them all up at once
const GATHER_RADIUS := 450.0
const GATHER_COUNT := 2          ## this many players at the lair (any teams) call the horde ...
const FALLBACK := 25.0           ## ... and it comes anyway this long after the Behemoth wakes
const FIRST_WAVE := 4.0          ## warning between the call and the first wave
const ZONES_AFTER := 20.0        ## seconds from the call until the zones open: long enough for the horde to reach them
const WAVE_EVERY := 8.0
const WAVE_SIZE := 8             ## not scaled by player count: more people, rivals included, means fewer chasers each
const MAX_ALIVE := 24
const SPAWN_RING := Vector2(320.0, 520.0)
const ESCORT_BONUS := 100        ## paid to someone extracting loot with a rival team ...
const ESCORT_WINDOW := 12.0      ## ... standing in the same zone, or gone from it at most this long ago

var raid: Extraction
var monster: ExtractionCreep     ## null until extraction opens
var loose := false               ## the horde has been called
var open := false                ## the extraction zones take loot
var _open_in := ZONES_AFTER
var _since := 0.0
var _wave_in := FIRST_WAVE
var _left := {}                  ## host: zone -> {team: match time left when one of theirs extracted there}

## True when the horde should come.
static func due(near: int, in_raid: int, hurt: bool, since: float) -> bool:
	return hurt or since >= FALLBACK or (near > 0 and near >= mini(GATHER_COUNT, in_raid))

## True when a rival of `team` is in the zone (`inside`: teams there) or left it just now (`recent`: team -> time left then).
static func escorted(team: int, inside: Array, recent: Dictionary, time_left: float) -> bool:
	return inside.any(func(t: int) -> bool: return t != team) \
		or recent.keys().any(func(t: int) -> bool: return t != team and recent[t] - time_left <= ESCORT_WINDOW)

## Chasers still up.
func chasing() -> int:
	return raid.creeps.values().filter(func(c: ExtractionCreep) -> bool: return c.kind == "chaser" and not c.down).size()

## Host only, every frame of the extraction phase.
func tick(delta: float) -> void:
	if monster == null:
		_net_wake.rpc(raid.next_creep_id(), raid.lair)
		return
	if not loose:
		_since += delta
		var near := 0
		var in_raid := 0
		for id: int in raid.arena._players:
			if raid.active(id):
				in_raid += 1
				if raid.lair.distance_to(raid.arena._players[id].global_position) <= GATHER_RADIUS:
					near += 1
		if due(near, in_raid, monster.down or monster.hp < monster.max_hp, _since):
			_net_loose.rpc()
		return
	if not open:
		_open_in -= delta
		if _open_in <= 0.0:
			_net_open.rpc()
	_wave_in -= delta
	if _wave_in <= 0.0:
		_wave_in = WAVE_EVERY
		var ids := PackedInt32Array()
		var at := PackedVector2Array()
		var first := raid.next_creep_id()
		for i in mini(WAVE_SIZE, MAX_ALIVE - chasing()):
			ids.append(first + i)
			at.append(_spawn_spot())
		if not ids.is_empty():
			_net_wave.rpc(ids, at)

func _spawn_spot() -> Vector2:
	for attempt in 20:
		var p := raid.lair + Vector2.from_angle(randf() * TAU) * randf_range(SPAWN_RING.x, SPAWN_RING.y)
		if raid.map.is_reachable(p):
			return p
	return raid.lair

## Host only, as `p` (carrying loot or not) extracts: the escort bonus they earn, and remembers they left from there.
func leave(p: Player, carrying: int) -> int:
	var zone := raid.zone_at(p.global_position)
	var inside: Array = []
	for id: int in raid.arena._players:
		var other: Player = raid.arena._players[id]
		if other != p and raid.active(id) and raid.zone_at(other.global_position) == zone:
			inside.append(other.team)
	var recent: Dictionary = _left.get_or_add(zone, {})
	var bonus := ESCORT_BONUS if carrying > 0 and escorted(p.team, inside, recent, raid.arena._time_left) else 0
	recent[p.team] = raid.arena._time_left
	return bonus

## Host only: the Behemoth's pile.
func drop_pile(at: Vector2) -> void:
	for i in DROP_PIECES:
		var p := at + Vector2.from_angle(i * TAU / DROP_PIECES) * DROP_RING
		raid._add_loot(p if raid.map.is_reachable(p) else at, DROP_VALUE)

@rpc("authority", "call_local", "reliable")
func _net_wake(id: int, pos: Vector2) -> void:
	monster = raid.add_creep(id, "behemoth", -1, pos)

@rpc("authority", "call_local", "reliable")
func _net_loose() -> void:
	loose = true
	raid.arena._say("THE HORDE IS COMING!   extraction opens in %d s" % int(ZONES_AFTER), 3.0)
	Sfx.play("ult")

@rpc("authority", "call_local", "reliable")
func _net_open() -> void:
	open = true
	raid.arena._say("EXTRACTION IS OPEN!   fight for the hoard, or run", 3.0)
	Sfx.play("coin")

@rpc("authority", "call_local", "reliable")
func _net_wave(ids: PackedInt32Array, at: PackedVector2Array) -> void:
	for i in mini(ids.size(), at.size()):
		raid.add_creep(ids[i], "chaser", -1, at[i])
