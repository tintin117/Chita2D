class_name ExtractionDay extends ExtractionLevel
## The day half of Extraction: a walkable camp. Plant, water and harvest the field; at the buildings cook and eat meals,
## build and upgrade, craft gear and train skills (ExtractionPanel). Daylight runs out (ExtractionRules.DAY_SECONDS), or
## everyone stands in the portal to set out early; then whoever has not eaten is fed or goes hungry (ExtractionRules.dusk)
## and the night level loads. Nobody can fight here.
## The host owns the camp: a peer asks for a piece of work (request), the host checks it against the rules and sends the
## new camp to everyone. Each peer counts the clock and the portal bar for display; only the host calls nightfall.

enum Phase { WAIT, DAY, DUSK }

const HALF := Vector2(17.0, 12.0)    ## cells: the camp clearing
const PORTAL := Vector2(820, 120)    ## all positions here are relative to the middle of the camp
const PORTAL_RADIUS := 130.0
const PORTAL_HOLD := 3.0             ## seconds everyone stands in the portal before the night starts
const DUSK_PAUSE := 3.5              ## the nightfall banner, before the night level loads
const REACH := 90.0                  ## beyond a building's footprint
const PLOT_REACH := 58.0
const PLOT_ORIGIN := Vector2(-540, 150)
const PLOT_STEP := Vector2(108, 96)
const PLOT_COLUMNS := 4
const ACT_TIME := {"plant": 0.45, "water": 0.45, "harvest": 0.6}
const BOT_WORK := 0.9                ## seconds a bot takes over a job
const BOT_TO_PORTAL := 35.0          ## with this little daylight left bots wait at the portal
## at: where it stands; art under ART (empty: drawn by ExtractionDayView); solid: footprint radius.
const ART := "res://assets/isometric_tileset/"
const STATIONS := {
	"kitchen": {"at": Vector2(-290, -300), "art": "market_square/bakery.png", "scale": 1.6, "solid": 80.0},
	"house": {"at": Vector2(-660, -280), "art": "market_square/inn.png", "scale": 1.45, "solid": 80.0},
	"forge": {"at": Vector2(120, -330), "art": "market_square/forge.png", "scale": 1.5, "solid": 85.0},
	"shrine": {"at": Vector2(470, -300), "art": "forest_shrine/column.png", "scale": 1.8, "solid": 55.0},
	"tower": {"at": Vector2(800, -210), "art": "market_square/gatehouse.png", "scale": 1.4, "solid": 60.0},
	"store": {"at": Vector2(-760, 70), "art": "market_square/barn.png", "scale": 1.4, "solid": 85.0},
	"farm": {"at": Vector2(-770, 380), "art": "market_square/orchard_cottage.png", "scale": 1.4, "solid": 70.0},
	"ward": {"at": Vector2(400, 350), "art": "", "scale": 3.0, "solid": 55.0},
}

var phase := Phase.WAIT
var origin := Vector2.ZERO
var crop := "carrot"            ## what the local player plants
var held := 0.0                 ## local: seconds the work key has been held on the same job
var panel: ExtractionPanel      ## the open station menu, or null
var portal_time := 0.0
var view: ExtractionDayView
var _job: Array = []            ## local: the job `held` counts for
var _dusk_in := INF             ## host: seconds until the night level loads
var _bot_jobs := {}             ## host: bot peer -> job key it has claimed

func make_bot() -> BotBrain:
	var bot := ExtractionDayBot.new()
	bot.day = self
	return bot

func build(world: WorldMap) -> void:
	camp = Net.settings.camp
	lay_out(world)

## The clearing, the middle of it and the walking grid round the buildings.
func lay_out(world: WorldMap, build_visuals := true) -> void:
	map = world
	var keep: Array[Vector2] = [PORTAL, Vector2.ZERO]
	for id: String in STATIONS:
		keep.append(STATIONS[id].at)
	for i in ExtractionRules.MAX_PLOTS:
		keep.append(PLOT_ORIGIN + PLOT_STEP * Vector2(i % PLOT_COLUMNS, i / PLOT_COLUMNS))
	map.generate_camp(HALF, keep, build_visuals)
	origin = map.spawn_point
	map.build_grid_nav()
	for id: String in STATIONS:
		map.block_nav(station_at(id), STATIONS[id].solid + 22.0)

func seat(p: Player, index: int) -> void:
	super(p, index)
	p.peaceful = true

func _spawn_at(place: int) -> Vector2:
	return origin + Vector2.from_angle(place * TAU / 8.0 + PI / 8.0) * 110.0

func _ready() -> void:
	_bind("camp_use", [KEY_E, KEY_F], JOY_BUTTON_X)
	_bind("camp_cycle", [KEY_Q, KEY_R], JOY_BUTTON_Y)
	view = ExtractionDayView.new()
	view.day = self
	view.build()
	var screen := ExtractionDayHud.new()
	screen.day = self
	hud = screen
	equip_all()
	limit_camera(Rect2(origin, Vector2.ZERO).grow_individual(1200, 880, 1200, 880))

static func _bind(action: String, keys: Array, button: JoyButton) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for key: Key in keys:
		var press := InputEventKey.new()
		press.physical_keycode = key
		InputMap.action_add_event(action, press)
	var pad := InputEventJoypadButton.new()
	pad.device = -1
	pad.button_index = button
	InputMap.action_add_event(action, pad)

func start() -> void:
	_net_begin.rpc()

# --- queries ------------------------------------------------------------------------------------------------------

func running() -> bool:
	return phase == Phase.DAY

func station_at(id: String) -> Vector2:
	return origin + STATIONS[id].at

func plot_at(index: int) -> Vector2:
	return origin + PLOT_ORIGIN + PLOT_STEP * Vector2(index % PLOT_COLUMNS, index / PLOT_COLUMNS)

func portal_at() -> Vector2:
	return origin + PORTAL

func me() -> Player:
	return arena._players.get(Net.local_id())

## Players who are people, not bots.
func humans() -> Array:
	return arena._players.keys().filter(func(id: int) -> bool: return arena._players[id].ai == null)

func humans_in_portal() -> int:
	return humans().filter(func(id: int) -> bool: return arena._players[id].global_position.distance_to(portal_at()) <= PORTAL_RADIUS).size()

## The work waiting at plot `index` with `seed_crop` in hand, or [] when there is none.
func plot_job(index: int, seed_crop: String) -> Array:
	var plot: Dictionary = camp.plots[index]
	if plot.crop == "":
		return ["plant", index, seed_crop]
	if ExtractionRules.ripe(plot):
		return ["harvest", index]
	return [] if plot.watered else ["water", index]

## The plot at `pos`, or -1.
func plot_near(pos: Vector2) -> int:
	var best := -1
	var best_d := PLOT_REACH
	for i in camp.plots.size():
		var d := pos.distance_to(plot_at(i))
		if d <= best_d:
			best = i
			best_d = d
	return best

## The building at `pos`, or "".
func station_near(pos: Vector2) -> String:
	var best := ""
	var best_d := INF
	for id: String in STATIONS:
		var d: float = pos.distance_to(station_at(id)) - STATIONS[id].solid
		if d <= REACH and d < best_d:
			best = id
			best_d = d
	return best

# --- every frame --------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if phase == Phase.DUSK:
		if multiplayer.is_server():
			_dusk_in -= delta
			if _dusk_in <= 0.0:
				_dusk_in = INF
				Net.next_level()
		return
	if not running():
		return
	if Net.solo and panel:
		arena._time_left += delta   # reading a menu costs no daylight when nobody else is waiting
	var everyone := humans().size()
	portal_time = portal_time + delta if everyone > 0 and humans_in_portal() == everyone else 0.0
	_interact(delta)
	if multiplayer.is_server() and (arena._time_left <= 0.0 or portal_time >= PORTAL_HOLD):
		_net_dusk.rpc(ExtractionRules.dusk(camp, arena._players.keys()))

## The local player's hands: hold the work key on a plot, press it at a building.
func _interact(delta: float) -> void:
	var p := me()
	if p == null or panel or ChatBox.typing or arena._match_menu.visible:
		held = 0.0
		return
	if Input.is_action_just_pressed("camp_cycle"):
		var kinds := ExtractionRules.CROPS.keys()
		crop = kinds[(kinds.find(crop) + 1) % kinds.size()]
		Sfx.play("emote", Vector2.INF, -6.0, 1.4)
	var plot := plot_near(p.global_position)
	if plot < 0:
		held = 0.0
		var station := station_near(p.global_position)
		if station != "" and Input.is_action_just_pressed("camp_use"):
			open(station)
		return
	var job := plot_job(plot, crop)
	if job != _job:
		_job = job
		held = 0.0
	if job.is_empty() or not Input.is_action_pressed("camp_use") or ExtractionRules.refusal(camp, job) != "":
		held = 0.0
		return
	held += delta
	if held >= ACT_TIME[job[0]]:
		held = 0.0
		request(job)

func open(station: String) -> void:
	close()
	var p := me()
	if p:
		p.ui_open = true
	panel = ExtractionPanel.new()
	panel.day = self
	panel.station = station
	var layer: Node = arena._banner.get_parent()
	layer.add_child(panel)
	layer.move_child(panel, arena._match_menu.get_index())   # the Esc menu stays on top

func close() -> void:
	if panel == null:
		return
	panel.queue_free()
	panel = null
	var p := me()
	if p:
		p.ui_open = false

# --- work ---------------------------------------------------------------------------------------------------------

## Any peer: ask the host for a piece of day work (see ExtractionRules).
func request(action: Array) -> void:
	_request.rpc_id(1, action)

@rpc("any_peer", "call_local", "reliable")
func _request(action: Array) -> void:
	if not multiplayer.is_server():
		return
	var from := multiplayer.get_remote_sender_id()
	act(from if from != 0 else Net.local_id(), action)

## Host only: does the work if the rules allow it and tells everyone. `who` is the peer doing it.
func act(who: int, action: Array) -> bool:
	if not running():
		return false
	var next: Dictionary = camp.duplicate(true)
	if ExtractionRules.refusal(next, action) != "":
		return false
	if action[0] in ["eat", "forge", "train"] and not arena._players.has(action[1]):
		return false   # only somebody who is here
	ExtractionRules.apply(next, action)
	_net_camp.rpc(next, action, who)
	return true

@rpc("authority", "call_local", "reliable")
func _net_begin() -> void:
	phase = Phase.DAY
	arena._time_left = ExtractionRules.DAY_SECONDS
	var warn := "   somebody went hungry: feed everyone tonight!" if camp.hungry > 0 else ""
	arena._say("DAY %d%s" % [camp.day, warn if warn != "" else "   farm, cook, build, then set out"], 3.5)

## The host's new camp after `who` did `action`.
@rpc("authority", "call_local", "reliable")
func _net_camp(next: Dictionary, action: Array, who: int) -> void:
	camp = next
	Net.settings.camp = next
	var p: Player = arena._players.get(who)
	var verb: String = action[0]
	if verb in ["build", "eat", "forge", "train"]:
		equip_all()
	if p:
		match verb:
			"plant":
				p.float_text("Planted %s" % ExtractionRules.CROPS[action[2]].name.to_lower(), ExtractionRules.COLORS.seed, 16)
			"water":
				p.float_text("Watered", Color(0.5, 0.75, 1.0), 16)
			"harvest":
				p.float_text("Harvest!", ExtractionRules.COLORS.veg, 20)
			"cook":
				p.float_text("%s is ready" % ExtractionRules.RECIPES[action[1]].name, ExtractionRules.COLORS.veg, 18)
	match verb:
		"build":
			arena._say("%s built: level %d" % [ExtractionRules.BUILDINGS[action[1]].name, ExtractionRules.level(camp, action[1])], 1.8)
			Sfx.play("slam", Vector2.INF, -6.0)
		"forge", "train":
			Sfx.play("coin")
		"eat":
			Sfx.play("heal", p.global_position if p else Vector2.INF)
		"harvest":
			Sfx.play("pickup")
		_:
			Sfx.play("pickup", p.global_position if p else Vector2.INF, -8.0)
	if view:
		view.refresh()
	if panel:
		panel.stale = true

## Nightfall: `next` is the camp after supper; the night level follows.
@rpc("authority", "call_local", "reliable")
func _net_dusk(next: Dictionary) -> void:
	phase = Phase.DUSK
	camp = next
	Net.settings.camp = next
	close()
	_dusk_in = DUSK_PAUSE
	arena._set_players_active(false)
	var hungry: PackedStringArray = []
	for id: int in next.report.hungry:
		hungry.append(arena._name_of(id))
	var text := "NIGHT FALLS   to the wilds!"
	if not hungry.is_empty():
		text += "\n%s go%s hungry" % [", ".join(hungry), "es" if hungry.size() == 1 else ""]
	arena._say(text, DUSK_PAUSE)
	Sfx.play("ult")
