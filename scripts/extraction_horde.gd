class_name ExtractionHorde extends Node
## What the threat bar wakes (Extraction adds this as "Horde"). Past Extraction.THREAT_STIR small packs come looking;
## at a full bar the Demon wakes in its lair and hunts across the whole map, with waves of its horde, until dawn.
## Opening the way home is loud too: a pack comes for the gate. The Demon can be killed, and leaves a hoard.
## The host decides everything; the Demon and the horde are ExtractionCreeps in Extraction.creeps, so their moves,
## attacks, HP and deaths use the same RPCs as camp creeps.

# --- tuning (first guesses, none playtested); creep stats are in ExtractionCreep.STATS
const DROP_KINDS := ["essence", "iron", "essence", "meat", "iron", "essence"]   ## the Demon's hoard, one pile each
const DROP_AMOUNT := 3
const DROP_RING := 120.0
const FIRST_WAVE := 5.0          ## warning between the Demon waking and the first wave
const WAVE_EVERY := 10.0
const STIR_EVERY := 25.0
const AMBUSH_EVERY := 20.0
const MAX_ALIVE := 24
const SPAWN_RING := Vector2(450.0, 650.0)

var raid: Extraction
var monster: ExtractionCreep     ## null while the Demon sleeps
var awake := false
var _stirred := false
var _wave_in := 2.0
var _ambush_in := 0.0

## Chasers in a full wave: more players and later days both bring more.
static func wave_size(players: int, day: int) -> int:
	return mini(1 + players + (day - 1) / 2, MAX_ALIVE)

## Chasers still up.
func chasing() -> int:
	return raid.creeps.values().filter(func(c: ExtractionCreep) -> bool: return c.kind == "chaser" and not c.down).size()

## Host only, every frame of an expedition.
func tick(delta: float) -> void:
	_ambush_in -= delta
	if not awake:
		if raid.threat >= Extraction.THREAT_MAX:
			_wave_in = FIRST_WAVE
			_net_wake.rpc(raid.next_creep_id(), raid.lair)
		elif raid.threat >= Extraction.THREAT_STIR:
			if not _stirred:
				_net_stir.rpc()
			_wave_in -= delta
			if _wave_in <= 0.0:
				_wave_in = STIR_EVERY
				_hunt(ceili(_size() / 2.0))
		return
	_wave_in -= delta
	if _wave_in <= 0.0:
		_wave_in = WAVE_EVERY
		_hunt(_size())

## Host only, while the gate charges: a pack comes for whoever is holding it.
func ambush(at: Vector2) -> void:
	if _ambush_in <= 0.0:
		_ambush_in = AMBUSH_EVERY
		_wave(at, _size())

func _size() -> int:
	return wave_size(raid.arena._players.size(), raid.camp.day)

## A wave round one of the players still standing.
func _hunt(count: int) -> void:
	var prey: Array = raid.arena._players.keys().filter(raid.active)
	if not prey.is_empty():
		_wave(raid.arena._players[prey.pick_random()].global_position, count)

func _wave(at: Vector2, count: int) -> void:
	var ids := PackedInt32Array()
	var spots := PackedVector2Array()
	var first := raid.next_creep_id()
	for i in mini(count, MAX_ALIVE - chasing()):
		ids.append(first + i)
		spots.append(_spawn_spot(at))
	if not ids.is_empty():
		_net_wave.rpc(ids, spots)

func _spawn_spot(at: Vector2) -> Vector2:
	for attempt in 20:
		var p := at + Vector2.from_angle(randf() * TAU) * randf_range(SPAWN_RING.x, SPAWN_RING.y)
		if raid.map.is_reachable(p):
			return p
	return raid.lair

## Host only: the Demon's hoard.
func drop_pile(at: Vector2) -> void:
	for i in DROP_KINDS.size():
		var p := at + Vector2.from_angle(i * TAU / DROP_KINDS.size()) * DROP_RING
		raid._add_loot(p if raid.map.is_reachable(p) else at, DROP_KINDS[i], DROP_AMOUNT)

@rpc("authority", "call_local", "reliable")
func _net_stir() -> void:
	_stirred = true
	raid.arena._say("Something stirs...   packs are looking for you", 3.0)
	Sfx.play("coin")

@rpc("authority", "call_local", "reliable")
func _net_wake(id: int, pos: Vector2) -> void:
	awake = true
	monster = raid.add_creep(id, "demon", -1, pos)
	monster.add_child(ExtractionLevel.light(Color(1.0, 0.25, 0.2), 380.0, 1.3))
	raid.arena._say("THE DEMON IS AWAKE!   get to the gate", 3.5)
	Sfx.play("ult")

@rpc("authority", "call_local", "reliable")
func _net_wave(ids: PackedInt32Array, at: PackedVector2Array) -> void:
	for i in mini(ids.size(), at.size()):
		raid.add_creep(ids[i], "chaser", -1, at[i])
