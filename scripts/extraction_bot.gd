class_name ExtractionBot extends BotBrain
## A bot on the big map: walk the grid to Extraction.bot_goal (fallen teammate, node, pile, human, gate) and hit the
## creeps in the way. A bot on its way home keeps moving while it hits chasers and holds its ground inside the gate.
## Every bot steps out of the Demon's slam.
## ponytail: it never uses its ult on creeps and ignores camp creep telegraphs. A real planner if solo practice needs
## better company.

const CREEP_NOTICE := 220.0   ## px past our own attack range at which a creep is worth stopping for
const RETHINK := 0.4
const ARRIVE := 24.0

var raid: Extraction
var _dest := Vector2.INF

func think(delta: float) -> void:
	if _p.down:
		return
	var leaving := _dest.is_finite() and raid.in_gate(_dest)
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
	if creep and leaving:   # shoot on the run; once in the gate, stay put and fight there
		_strike_at(me, creep.global_position)
		if raid.gate.distance_to(me) < Extraction.GATE_RADIUS * 0.6:
			want = Vector2.ZERO
	var boss := raid.horde.monster
	if boss and not boss.down and boss.slamming() > 0.0 and me.distance_to(boss.global_position) < boss.slamming() + 40.0:
		want = boss.global_position.direction_to(me)
	want += _dodge(me) * 2.0
	if _check_progress(me, want):
		want = Vector2.ZERO
	move = (_unstick_dir if _unstick_t > 0.0 else want).limit_length(1.0)
	if _dash_priority != DashPriority.NONE:
		move = _dash_dir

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
