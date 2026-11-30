class_name ExtractionDayBot extends BotBrain
## A bot at the day camp: it takes one job at a time (ripe plot, dry plot, empty plot, supper for the camp), walks there,
## works a moment and asks again; with nothing left, or evening near, it waits by the portal.
## Bots never build, craft or train: spending the camp's materials is for people (who can also upgrade a bot's gear).
## ponytail: jobs are picked nearest-first with a simple claim, no planning; enough for a field of 16 plots.

const ARRIVE := 26.0
const RETHINK := 0.5

var day: ExtractionDay
var _task := {}        ## {at, reach, job}
var _work := 0.0

func think(delta: float) -> void:
	_dash_priority = DashPriority.NONE
	_react -= delta
	_mark_t += delta
	_unstick_t -= delta
	_blocked_t -= delta
	_hop_t -= delta
	_dash_cd -= delta
	held.fill(false)
	var me := _p.global_position
	if not day.running():
		move = Vector2.ZERO
		return
	if _react <= 0.0 or _task.is_empty():
		_react = RETHINK
		var next := choose()
		if next.get("job", []) != _task.get("job", []):
			_work = 0.0
		_task = next
	_last_goal = Vector2.INF
	var want := Vector2.ZERO
	if me.distance_to(_task.at) > _task.reach:
		want = _go(me, _task.at)
		_work = 0.0
		if want != Vector2.ZERO:
			aim_pos = me + want * 100.0
	elif not _task.job.is_empty():
		_work += delta
		if _work >= ExtractionDay.BOT_WORK:
			_work = 0.0
			day.act(_p.peer_id, _task.job)
			_react = 0.0
	if _check_progress(me, want):
		want = Vector2.ZERO
	move = (_unstick_dir if _unstick_t > 0.0 else want).limit_length(1.0)

## The next thing to do. Claims it, so two bots do not walk to one plot.
func choose() -> Dictionary:
	var me := _p.global_position
	var id := _p.peer_id
	day._bot_jobs.erase(id)
	var camp := day.camp
	var around := Vector2.from_angle(id % 8 * TAU / 8.0) * 80.0
	var waiting := {"at": day.portal_at() + around, "reach": ARRIVE, "job": []}
	var people := day.humans()
	if day.arena._time_left <= ExtractionDay.BOT_TO_PORTAL or (not people.is_empty() and day.humans_in_portal() == people.size()):
		return waiting
	# supper first: cook what is missing, then eat what the people will not need
	var hungry := ExtractionRules.unfed(camp, day.arena._players.keys())
	var kitchen := {"at": day.station_at("kitchen") + Vector2(0, ExtractionDay.STATIONS.kitchen.solid + 40.0), "reach": 50.0}
	var spare: bool = ExtractionRules.total(camp.pantry) > hungry.filter(func(o: int) -> bool: return o in people).size()
	if id in hungry and spare:
		return kitchen.merged({"job": ["eat", id, ExtractionRules.plainest_meal(camp)]})
	if ExtractionRules.total(camp.pantry) < hungry.size() and ExtractionRules.refusal(camp, ["cook", "stew"]) == "" \
			and not day._bot_jobs.values().has("cook"):
		day._bot_jobs[id] = "cook"
		return kitchen.merged({"job": ["cook", "stew"]})
	var best := {}
	var best_cost := INF
	for i in camp.plots.size():
		var job := day.plot_job(i, "carrot")
		if job.is_empty() or day._bot_jobs.values().has(i) or ExtractionRules.refusal(camp, job) != "":
			continue
		var cost: float = me.distance_to(day.plot_at(i)) + {"harvest": 0.0, "water": 250.0, "plant": 500.0}[job[0]]
		if cost < best_cost:
			best_cost = cost
			best = {"at": day.plot_at(i), "reach": ARRIVE, "job": job, "plot": i}
	if best.is_empty():   # nothing to do: warm by the fire until it is time to go
		return {"at": day.origin + around * 1.3, "reach": ARRIVE, "job": []}
	day._bot_jobs[id] = best.plot
	return best
