class_name ExtractionBot extends BotBrain
## A bot on the big map: walk the grid to Extraction.bot_goal (loot, quests, teammate, Behemoth, zone), hit the creeps in
## the way, and once the truce is over hand a nearby rival to the normal BotBrain fight. A bot on its way out (goal: a
## zone) keeps moving while it hits chasers, holds its ground inside the zone, and only fights a rival who gets close
## while no chaser is on it. While the Behemoth is healthy bots leave rivals alone unless hit, so teams bring it down
## together; once it is nearly dead they fight for the hoard. Every bot steps out of its slam.
## ponytail: it does not escort a relic carrier, ambush a zone, choose between zones, or save itself for a better fight;
## it never uses its ult on creeps; it ignores camp creep telegraphs; it does not seek a rival to extract with. A real planner if solo practice needs a harder raid.

const FIGHT_RANGE := 520.0
const SELF_DEFENCE := 220.0   ## a bot on its way out only turns on a rival this close ...
const SWARMED := 200.0        ## ... and not while a chaser is this close
const GRAB_AT := 0.35         ## Behemoth health share below which bots start on each other
const PROVOKED_AT := 3        ## recent hits from players that make a bot angry (one stray splash does not) ...
const FORGET := 2.0           ## ... one of them forgotten this often, seconds
const CREEP_NOTICE := 220.0   ## px past our own attack range at which a creep is worth stopping for
const RETHINK := 0.4
const ARRIVE := 24.0

var raid: Extraction
var _fighting := false
var _dest := Vector2.INF
var _hits_seen := 0
var _heat := 0.0

## How close a rival must be for the bot to go for them. `boss`: the Behemoth's health share, 0 once it is dead.
static func rival_reach(leaving: bool, boss: float, provoked: bool) -> float:
	if leaving:
		return SELF_DEFENCE
	return 0.0 if boss > GRAB_AT and not provoked else FIGHT_RANGE

func think(delta: float) -> void:
	if _p.down:
		return
	var leaving := raid.phase == Extraction.Phase.EXTRACT and _dest.is_finite() and raid.zone_at(_dest) >= 0
	_heat = minf(maxf(_heat - delta / FORGET, 0.0) + (_p.rival_hits - _hits_seen), PROVOKED_AT * 2.0)
	_hits_seen = _p.rival_hits
	var boss := raid.horde.monster
	var share := float(boss.hp) / boss.max_hp if boss and not boss.down else 0.0
	var rival := not Player.truce and _rival_near(rival_reach(leaving, share, _heat > PROVOKED_AT - 1.0)) \
		and not (leaving and _creep_near(_p.global_position, SWARMED) != null)
	if rival != _fighting:
		_fighting = rival
		_p.cancel_charge()
		reset_intent()
	if rival:
		super(delta)
		return
	_dash_priority = DashPriority.NONE
	_react -= delta
	_mark_t += delta
	_unstick_t -= delta
	_blocked_t -= delta
	_hop_t -= delta
	_dash_cd -= delta
	held.fill(false)
	var me := _p.global_position
	if _react <= 0.0 or not _dest.is_finite():
		_react = RETHINK
		_dest = raid.bot_goal(_p)
	_last_goal = Vector2.INF
	var want := Vector2.ZERO
	var creep := _creep_near(me, _p.hero.attack_range + (0.0 if leaving else CREEP_NOTICE))
	if creep and not leaving:
		want = _fight(me, creep.global_position)
	elif me.distance_to(_dest) > ARRIVE:
		want = _go(me, _dest)
		if want != Vector2.ZERO:
			aim_pos = me + want * 100.0
	if creep and leaving:   # shoot on the run; once in the zone, stay put and fight there
		_strike_at(me, creep.global_position)
		if me.distance_to(_dest) < Extraction.ZONE_RADIUS * 0.6:
			want = Vector2.ZERO
	if boss and not boss.down and boss.slamming() > 0.0 and me.distance_to(boss.global_position) < boss.slamming() + 40.0:
		want = boss.global_position.direction_to(me)
	want += _dodge(me) * 2.0
	if _check_progress(me, want):
		want = Vector2.ZERO
	move = (_unstick_dir if _unstick_t > 0.0 else want).limit_length(1.0)
	if _dash_priority != DashPriority.NONE:
		move = _dash_dir

func _rival_near(reach: float) -> bool:
	var me := _p.global_position
	return _foes().any(func(f: Player) -> bool:
		return me.distance_to(f.global_position) < reach and _map.nav_clear(me, f.global_position))

func _creep_near(me: Vector2, reach: float) -> ExtractionCreep:
	var best: ExtractionCreep = null
	var best_d := reach
	for c: ExtractionCreep in raid.creeps.values():
		var d := me.distance_to(c.global_position)
		if not c.down and d < best_d and _map.nav_clear(me, c.global_position):
			best = c
			best_d = d
	return best

## Aim and attack without moving.
func _strike_at(me: Vector2, at: Vector2) -> void:
	aim_pos = at
	var in_reach := me.distance_to(at) <= maxf(_p.hero.attack_range, 80.0)
	held[0] = in_reach
	if in_reach and _p.spells.size() > 1 and _p.cooldowns[1] <= 0.0:
		held[1] = _p.spells[1].worth_casting(_p, at)

## Attack, closing in or backing off.
func _fight(me: Vector2, at: Vector2) -> Vector2:
	_strike_at(me, at)
	var dist := me.distance_to(at)
	var reach := maxf(_p.hero.attack_range, 80.0)
	if dist > reach * 0.8:
		return _go(me, at)
	return at.direction_to(me) if reach > 200.0 and dist < 170.0 else Vector2.ZERO
