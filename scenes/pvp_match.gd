extends Node2D
## One online deathmatch on the fixed arena. Every peer builds the same scene from Net.roster; each owns its own Player.
## Kills are counted on every peer from the same reliable Player.fragged events; only the host decides when the match ends.

const CAM_ZOOM := 0.8             ## <1 = camera higher; at 0.8 a 1280x720 view shows 1600x900 px of the 2048x1472 arena
const PICKUP_EVERY := 15.0        ## Classic defaults (GameMode.CONFIG rules; these back the tests and the fallbacks)
const MAX_PICKUPS := 2
const PICKUP_SPAWN_CLEAR := 380.0 ## pickups never appear this close to a player spawn (the short axis of the spawn ring is only 544 px from the centre)
const PICKUP_COVER_CLEAR := 120.0
const PICKUP_APART := 300.0
const CROWN_MIN_KILLS := 3        ## the kill leader wears the crown from here on (needs a strict lead)
const CATCHUP_GAP := 6.0          ## Friendslop: kills behind the leader for the full catch-up bias
const CATCHUP_NEAR_CHANCE := 0.45 ## chance (at full bias) that a drop falls near the trailing player
const CATCHUP_MIN := 300.0
const CATCHUP_MAX := 600.0
const BOUNTY := 2                 ## kills toward the limit for killing the crown holder

var _cfg := GameMode.cfg(GameMode.CLASSIC)   ## the mode's row (set in _ready from Net.mode)
var _kill_limit := 15
var _fs := false                            ## Friendslop
var survival: Friendslop
var _map: WorldMap
var _pickups := {}          ## id -> PvpPickup
var _next_pickup := 1
var _pickup_timer := PICKUP_EVERY / 2.0
var _players := {}          ## peer_id -> Player
var _kills := {}
var _deaths := {}
var _time_left := INF       ## seconds left, INF when the lobby turned the time limit off
var _tdm := false           ## team deathmatch (Net.settings.mode)
var _teams := {}            ## peer -> 0/1, only filled in a team match
var _team_seen := [0, 0]    ## players placed per team so far; picks each one's spawn point
var _running := false
var _over := false
var _winner := 0
var _banner: Label
var _banner_sub: Label   ## the small line under the banner (see _say)
var _banner_tween: Tween
var _board: MatchHud.Board
var _feed: MatchHud.KillFeed
var _radar: Radar
var _overlay: Node   ## CombatOverlay (preloaded, so it needs no editor class scan)
const ResultsScreen := preload("res://scenes/ui/results_screen.gd")
var _results: Control
var _dealt := {}   ## peer -> damage landed, reported at the end
var _match_menu: MatchOverlay
var _crown := 0             ## peer wearing the crown, 0 = nobody (Classic: the kill leader; Crown mode: whoever picked it up)
var _cm := false            ## Crown mode: the score is seconds worn, the crown is a pickup (see docs/design_pillars_and_crown_mode.md)
var _rounds: DraftRounds     ## Draft Rounds: runs the rounds and the shop, null in every other mode
var _raid: ExtractionLevel   ## Extraction: the day camp or the night in the wilds, null in every other mode
var _score := {}            ## peer -> points. Crown mode: a point per second worn, plus the bounty. Draft Rounds: match HP (below 0: out, minus the place)
var _crown_obj: CrownPickup ## Crown mode: the crown lying on the ground, null while somebody wears it (or before it appears)
var final_hunt := false
var finalists: Array = []
var overtime_hold := 0.0
const OVERTIME_GOAL := 3.0
var _crown_spawn_in := INF  ## host, Crown mode: seconds until the crown first appears
var _crown_free := 0.0      ## host, Crown mode: seconds the crown has lain unworn (it returns to the centre after crown_reset)
var _kill_count := 0        ## every death so far (paces the drops)
var _stats := {}            ## peer -> {streak, best, falls, bombs, pickups, emotes, crown}
var _last_ko := {}          ## victim -> [killer, cause] of the latest death
var _killed_by := {}        ## Vector2i(killer, victim) -> times
var _drops_open := false    ## host: the death gate (drop_after_deaths) has opened, drops fall from now on
var _event := MatchEvent.NONE   ## the match event (MatchEvent), rolled by the host at FIGHT and sent to every peer
var _event_clock := 0.0    ## every peer, Meteor Shower: seconds to the next strike, for the HUD chip (the host's timer decides the real one)
var _meteor_timer := 0.0    ## host, Meteor Shower: seconds to the next strike
var _event_card: MatchHud.EventCard
var _post_for := 0          ## my peer id while my kills still have to go on the leaderboard; 0: practice, co-op, or already posted

## Kills per team from the per-peer kills; `teams` is peer -> 0/1.
static func team_totals(values: Dictionary, teams: Dictionary) -> Array[int]:
	var out: Array[int] = [0, 0]
	for id: int in values:
		if teams.has(id):
			out[teams[id]] += values[id]
	return out

## The winning team (0/1) by kills, then fewer deaths; -1 on a full tie.
static func leading_team(kills: Dictionary, deaths: Dictionary, teams: Dictionary) -> int:
	var k := team_totals(kills, teams)
	if k[0] != k[1]:
		return 0 if k[0] > k[1] else 1
	var d := team_totals(deaths, teams)
	if d[0] != d[1]:
		return 0 if d[0] < d[1] else 1
	return -1

## Spawn points a team uses: the ring split in two halves (all of them when there are no teams).
static func team_points(points: Array[Vector2], team: int) -> Array[Vector2]:
	if team < 0:
		return points
	var half := points.size() / 2
	return points.slice(0, half) if team == 0 else points.slice(half)

## The spawn point that is farthest from every living opponent (respawns land away from the fight).
static func farthest_spawn(points: Array[Vector2], others: Array[Vector2]) -> Vector2:
	var best := points[0]
	var best_d := -1.0
	for p in points:
		var d := INF
		for o in others:
			d = minf(d, p.distance_to(o))
		if d > best_d:
			best_d = d
			best = p
	return best

## The crown holder: the strict kill leader with at least CROWN_MIN_KILLS, else 0. `kills` is peer -> kills.
static func crown_holder(kills: Dictionary) -> int:
	var best := 0
	var best_k := 0
	var second := 0
	for id: int in kills:
		var k: int = kills[id]
		if k > best_k:
			second = best_k
			best_k = k
			best = id
		elif k > second:
			second = k
	return best if best_k >= CROWN_MIN_KILLS and best_k > second else 0

static func new_stats() -> Dictionary:
	return {"streak": 0, "best": 0, "falls": 0, "bombs": 0, "pickups": 0, "emotes": 0, "crown": 0.0}

## The peer with the highest value[key] that reaches `minimum` (ties go to the lowest peer id), or 0.
static func _top(values: Dictionary, minimum: float) -> int:
	var best := 0
	for id: int in values:
		if values[id] >= minimum and (best == 0 or values[id] > values[best] or (values[id] == values[best] and id < best)):
			best = id
	return best

## End-of-match awards, at most 6: [{title, who, detail}]. stats: peer -> new_stats(); kills/deaths: peer -> int;
## killed_by: Vector2i(killer, victim) -> int; names: peer -> String. Only awards somebody actually earned.
static func awards(stats: Dictionary, kills: Dictionary, deaths: Dictionary, killed_by: Dictionary, names: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var by := func(key: String) -> Dictionary:
		var d := {}
		for id: int in stats:
			d[id] = stats[id][key]
		return d
	var add := func(title: String, id: int, detail: String) -> void:
		if id != 0:
			out.append({"title": title, "who": names.get(id, "?"), "detail": detail})
	var id := _top(kills, 1)
	add.call("Top Fragger", id, "%d kills" % kills.get(id, 0))
	id = _top(by.call("best"), 3)
	add.call("Killing Spree", id, "%d in a row" % stats.get(id, {}).get("best", 0))
	var pair := Vector2i.ZERO
	var pair_n := 2
	for k: Vector2i in killed_by:
		if killed_by[k] > pair_n or (killed_by[k] == pair_n and pair != Vector2i.ZERO and k.x < pair.x):
			pair = k
			pair_n = killed_by[k]
	if pair != Vector2i.ZERO:
		add.call("Nemesis", pair.x, "killed %s %d times" % [names.get(pair.y, "?"), pair_n])
	id = _top(by.call("crown"), 10.0)
	add.call("Long Live the King", id, "%d s on the throne" % int(stats.get(id, {}).get("crown", 0.0)))
	id = _top(deaths, 3)
	add.call("Punching Bag", id, "%d deaths" % deaths.get(id, 0))
	id = _top(by.call("falls"), 1)
	add.call("Aquaman", id, "%d swims" % stats.get(id, {}).get("falls", 0))
	id = _top(by.call("bombs"), 1)
	add.call("Well Done", id, "blown up %d times" % stats.get(id, {}).get("bombs", 0))
	id = _top(by.call("pickups"), 3)
	add.call("Hoarder", id, "%d pickups" % stats.get(id, {}).get("pickups", 0))
	id = _top(by.call("emotes"), 4)
	add.call("Chatterbox", id, "%d emotes" % stats.get(id, {}).get("emotes", 0))
	var top: Array[Dictionary] = []
	for i in mini(6, out.size()):
		top.append(out[i])
	return top

func _ready() -> void:
	_cfg = GameMode.cfg(Net.mode)
	_fs = GameMode.is_friendslop(Net.mode)
	_cm = GameMode.is_crown(Net.mode)
	var rounds := GameMode.is_rounds(Net.mode)
	_kill_limit = 0 if _cm or rounds else Net.settings.kill_limit   # the lobby's limits rule; Crown ends on points, Draft on rounds
	_pickup_timer = _cfg.first_pickup
	_drops_open = int(_cfg.drop_after_deaths) <= 0
	MatchEvent.current = MatchEvent.NONE
	if GameMode.is_extraction(Net.mode):
		if not Net.settings.has("camp"):
			Net.settings.camp = ExtractionRules.fresh(Net.roster.size())   # day 1; every peer builds the same one
		var daytime: bool = Net.settings.camp.phase == "day"
		_raid = ExtractionDay.new() if daytime else Extraction.new()
		_raid.name = "Day" if daytime else "Night"   # fixed: RPC paths must match on every peer
		_raid.arena = self
	_map = WorldMap.new() if _raid else Arenas.create(Net.arena)   # the lobby's pick (docs/iso_level_editing.md)
	_map.name = "Arena"   # fixed names: RPC and replication paths must match on every peer
	add_child(_map)
	if _raid:
		_raid.build(_map)   # its own maps and teams: the lobby's arena and team mode do not apply
	else:
		_map.generate_arena()
	_tdm = Net.is_team_mode() and _raid == null
	if _cm:
		_time_left = _cfg.time_limit
	elif Net.settings.time_limit > 0 and not rounds and _raid == null:
		_time_left = float(Net.settings.time_limit)
	if _fs:
		_kill_limit = 0
		_time_left = _cfg.time_limit
		_drops_open = false
		survival = Friendslop.new()
		survival.name = "Friendslop"
		survival.arena = self
		add_child(survival)

	var ids := Net.roster.keys()
	ids.sort_custom(func(a: int, b: int) -> bool: return Net.roster[a].slot < Net.roster[b].slot)
	for id: int in ids:
		_spawn(id, Net.roster[id])

	var cam := GameCamera.new()
	cam.zoom = Vector2(CAM_ZOOM, CAM_ZOOM)
	add_child(cam)
	var me: Player = _players.get(Net.local_id())
	if me:
		cam.target = me
		cam.global_position = me.global_position
		cam.reset_physics_interpolation()
		var hud := Hud.new()
		hud.with_sheet = false
		hud.online = true
		add_child(hud)
		hud.add_player(me)

	var ui := CanvasLayer.new()
	ui.layer = 10
	_board = MatchHud.Board.new()
	_board.arena = self
	ui.add_child(_board)
	if _raid:
		_board.queue_free()   # kills are not the score here: the raid brings its own HUD and minimap
	else:
		_radar = Radar.new()
		_radar.arena = self
		ui.add_child(_radar)
	var arrows := DropArrows.new()
	arrows.player = me
	ui.add_child(arrows)
	_feed = MatchHud.KillFeed.new()
	ui.add_child(_feed)
	_event_card = MatchHud.EventCard.new()
	ui.add_child(_event_card)
	_banner = ArenaUi.heading("", 48)
	_banner.theme = ArenaUi.THEME
	_banner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banner.add_theme_color_override("font_outline_color", Color.BLACK)
	_banner.add_theme_constant_override("outline_size", 12)
	_banner.text = "Waiting for players..."
	ui.add_child(_banner)
	_banner_sub = ArenaUi.label("", 18, ArenaUi.INK)
	_banner_sub.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banner_sub.position.y = 46.0
	_banner_sub.add_theme_color_override("font_outline_color", Color.BLACK)
	_banner_sub.add_theme_constant_override("outline_size", 6)
	_banner.add_child(_banner_sub)
	add_child(FogOverlay.new())   # the Fog event's mist (hidden unless Fog is on)
	ui.add_child(ChatBox.new())
	Net.chat_received.connect(func(line: Dictionary) -> void:
		var talker: Player = _players.get(line.peer)
		if talker:
			talker.say(line.text))
	_match_menu = MatchOverlay.new()
	_match_menu.pause_tree = Net.solo
	_match_menu.configure("Paused" if Net.solo else "Match Settings", Net.leave)
	if rounds:
		_rounds = DraftRounds.new()
		_rounds.name = "Rounds"   # fixed: RPC paths must match on every peer
		_rounds.arena = self
		add_child(_rounds)
		ui.add_child(_rounds.shop_ui)
	if _raid:
		add_child(_raid)
		ui.add_child(_raid.hud)
	ui.add_child(_match_menu)
	if survival:
		survival.setup(ui, cam)
	add_child(ui)
	if not _raid:
		_overlay = preload("res://scenes/ui/combat_overlay.gd").new()
		_overlay.arena = self
		add_child(_overlay)
		OverheadHpBar.nameplates = true
	if not Net.solo and _raid == null:
		_post_for = Net.local_id()
	_set_players_active(false)
	Net.match_go.connect(_on_go, CONNECT_ONE_SHOT)
	Net.player_left.connect(_on_player_left)
	Net.report_loaded()

func _spawn(id: int, info: Dictionary) -> void:
	var p := Player.new()
	p.name = str(id)
	p.online = true
	p.player_index = info.slot
	p.camp_match = _fs
	p.hero = Hero.by_id(_cfg.hero if _cfg.hero != "" else info.hero)
	p.display_name = info.name
	if _raid:
		_raid.seat(p, _players.size())
	elif _cm:
		var seat := 0
		for entry: Dictionary in Net.roster.values():
			if entry.slot < info.slot:
				seat += 1
		p.position = _map.spawn_points[GameMode.CROWN_STARTS[seat]]
	elif survival and Net.arena == 0:
		p.position = Friendslop.opening(_map, _players.size())
	elif _tdm:
		p.team = int(info.get("team", 0))
		p.friendly_fire = Net.settings.friendly_fire
		_teams[id] = p.team
		var pts := team_points(_map.spawn_points, p.team)
		p.position = pts[_team_seen[p.team] % pts.size()]
		_team_seen[p.team] += 1
	else:
		p.position = _map.spawn_points[info.slot % _map.spawn_points.size()]
	p.peer_id = id
	if info.get("bot", false):
		p.ai = _raid.make_bot() if _raid else BotBrain.new()
		p.ai.setup(p, self, info.get("skill", 0.6))   # a bot keeps the local peer's authority, so every RPC and hit runs here
	else:
		p.set_multiplayer_authority(id)
	p.respawn_point = _raid.respawn_point.bind(id) if _raid else _pick_spawn.bind(id)
	p.water_check = _map.is_water
	p.ground_check = _map.off_ground
	p.fragged.connect(_on_fragged)
	p.bomb_touch.connect(_on_bomb_touch.bind(p))
	_map.add_child(p)
	_players[id] = p
	_kills[id] = 0
	_deaths[id] = 0
	_score[id] = 0.0
	_stats[id] = new_stats()
	if _cm:
		p.crown_speed = _cfg.crown_speed
	p.emoted.connect(_on_emoted)

func _pick_spawn(id: int) -> Vector2:
	if survival:
		return survival.safe_spawn(id)
	var others: Array[Vector2] = []
	for k: int in _players:
		if k != id and not _players[k].down and not (_tdm and _teams.get(k) == _teams.get(id)):
			others.append(_players[k].global_position)
	var team: int = _teams.get(id, -1)
	var pts := team_points(_map.spawn_points, team)
	return farthest_spawn(pts, others) if not others.is_empty() else pts[0]

func _set_players_active(on: bool) -> void:
	for p: Player in _players.values():
		p.set_physics_process(on)

func _on_go() -> void:
	_banner.text = ""   # the 'Waiting for players...' line; the callouts take over from here
	_banner_sub.text = ""
	if _overlay != null and not _rounds:   # 3, 2, 1 first: nobody can move until FIGHT! lands
		var goal := "First to %d kills" % _kill_limit if _kill_limit > 0 and not _cm else ""
		if _cm:
			goal = "Hold for %d points   •   Dash becomes Royal Roar" % _cfg.score_limit
		if survival:
			goal = "Clear camps for gear   •   Last alive wins"
		await _overlay.count_to_fight(goal)
	_running = true
	_set_players_active(true)
	Sfx.play("fight")
	if _raid:
		if multiplayer.is_server():
			_raid.start()
	elif _rounds:
		if multiplayer.is_server():
			_rounds.start_next()
	elif _cm:
		if _overlay == null:
			_say("FIGHT!", 1.6)
		if multiplayer.is_server():
			_crown_spawn_in = _cfg.crown_delay
	elif survival:
		survival.start()
	elif _overlay == null:
		_say("FIGHT!", 1.6)
	if multiplayer.is_server() and bool(_cfg.get("events", false)):
		_net_event.rpc(MatchEvent.roll(randf()))   # the host's dice; the rule itself is fixed (docs §6.4)

## The match event on every peer: the FIGHT card, the HUD chip (reads MatchEvent.current) and the host's timers.
@rpc("authority", "call_local", "reliable")
func _net_event(id: String) -> void:
	_event = id if MatchEvent.valid(id) else MatchEvent.NONE
	MatchEvent.current = _event
	_meteor_timer = MatchEvent.METEOR_EVERY
	_event_clock = MatchEvent.METEOR_EVERY
	if _event != MatchEvent.NONE:
		_event_card.show_event(_event)
		Sfx.play("ult", Vector2.INF, -2.0, 1.0)

## Seconds to the next timed event (Meteor Shower), or -1 when the event has no timer.
func event_in() -> int:
	return ceili(maxf(_event_clock, 0.0)) if _event == MatchEvent.METEOR else -1

func _on_fragged(victim: Player, killer_peer: int, cause: String) -> void:
	var vid := victim.peer_id
	if victim.ai:
		victim.ai.on_death(cause)
	var killer_player: Player = _players.get(killer_peer)
	if killer_player and killer_player.ai and killer_peer != vid:
		killer_player.ai.on_kill()
	if multiplayer.is_server() and victim.has_bomb:
		var killer: Player = _players.get(killer_peer)
		if killer != null and killer != victim and not killer.down and not killer.has_bomb:
			_net_bomb_move.rpc(vid, killer_peer, victim.bomb_left)   # revenge potato
		else:
			_net_bomb_boom.rpc(vid)
	_deaths[vid] = _deaths.get(vid, 0) + 1
	_last_ko[vid] = [killer_peer, cause]
	var vs: Dictionary = _stats[vid]
	if survival:
		survival.on_death(victim, killer_peer, vs.streak)
	vs.streak = 0
	if cause == "fall":
		vs.falls += 1
	elif cause == "bomb":
		vs.bombs += 1
	var credited := killer_peer != 0 and killer_peer != vid and _kills.has(killer_peer)
	var killer_name := _name_of(killer_peer) if credited else ""
	_kill_count += 1
	if multiplayer.is_server() and not _over and not _cm:
		_on_death_for_drops()
	if _raid:
		_raid.on_fragged(victim)
	if credited:
		var reign := vid == _crown   # decided before the credit: killing the king pays a bounty
		if _cm:
			_kills[killer_peer] += 1   # kills stay on the board, but only the king's death pays points
			if reign and multiplayer.is_server() and finalists.is_empty() and _players.has(killer_peer):
				_add_crown_score(killer_peer, _cfg.crown_bounty)
		else:
			_kills[killer_peer] += BOUNTY if reign else 1
		_killed_by[Vector2i(killer_peer, vid)] = _killed_by.get(Vector2i(killer_peer, vid), 0) + 1
		var ks: Dictionary = _stats[killer_peer]
		ks.streak += 1
		ks.best = maxi(ks.best, ks.streak)
		Sfx.play("kill")
		var left := _kill_limit - int(_kills[killer_peer])
		if _overlay != null and _kill_limit > 0 and not _tdm and not _cm and (left == 1 or left == 2):
			_overlay.warn(killer_name, left, killer_peer == Net.local_id())
		if reign:
			_say("REGICIDE!   %s ended %s's reign" % [killer_name, _name_of(vid)], 1.8)
		var limit: int = _kill_limit
		if multiplayer.is_server() and limit > 0 and not _over:
			if _tdm:
				var totals := team_totals(_kills, _teams)
				if totals[0] >= limit or totals[1] >= limit:
					_end.rpc(killer_peer, 0 if totals[0] >= limit else 1)
			elif _kills[killer_peer] >= limit:
				_end.rpc(killer_peer, -1)
	var bounty := (int(_cfg.crown_bounty) if _cm else BOUNTY) if finalists.is_empty() and credited and vid == _crown else 0
	_feed.add_kill(killer_name, _color_of(killer_peer) if credited else Color.WHITE, _name_of(vid), _color_of(vid), cause, bounty, killer_peer == Net.local_id() or vid == Net.local_id())
	if _radar != null and victim != null:
		_radar.ping(victim.global_position, "combat")   # a fight just ended there
	if _overlay != null and cause == "fall":
		_overlay.callout("SPLASH!", "%s went for a swim" % _name_of(vid), "splash")
	if _cm:
		if vid == _crown and multiplayer.is_server() and not _over:
			_drop_crown(victim.global_position, cause == "fall")
	elif not _rounds and not _raid and not survival:
		_update_crown()

## Every player for the results screen, best first: name, the hero they played (in its colour), K / D (and points in
## Crown mode), and whether they won.
func scoreboard(winner: int, win_team: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: int in _players:
		var p: Player = _players[id]
		out.append({"id": id, "slot": p.player_index, "hero_id": p.hero.id if p.hero else "", "damage": int(_dealt.get(id, -1)),
			"name": _name_of(id), "hero": Friendslop.kit_text(p) if survival else (p.hero.display_name if p.hero else "?"),
			"color": p.hero.basic_color if p.hero else ArenaUi.INK, "kills": int(_kills.get(id, 0)), "deaths": int(_deaths.get(id, 0)),
			"score": int(_score.get(id, 0.0)) if _cm or _rounds else -1, "unit": "HP" if _rounds else "pts",
			"won": id == winner or (_tdm and win_team >= 0 and p.team == win_team),
			"me": id == Net.local_id()})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if (_cm or survival) and a.won != b.won:
			return a.won
		if a.score != b.score:
			return a.score > b.score
		if a.kills != b.kills:
			return a.kills > b.kills
		return a.deaths < b.deaths)
	return out

func _name_of(id: int) -> String:
	var p: Player = _players.get(id)
	return p.display_name if p else str(Net.roster.get(id, {}).get("name", "?"))

func _color_of(id: int) -> Color:
	var p: Player = _players.get(id)
	if p and p.team >= 0:
		return Player.TEAM_COLORS[p.team]
	return Player.NAME_COLORS[p.player_index % Player.NAME_COLORS.size()] if p else Color.WHITE

## Recomputed from the replicated kill counts, so every peer agrees without extra messages.
func _update_crown() -> void:
	var present := {}   # a player who left cannot keep the crown
	for id: int in _kills:
		if _players.has(id):
			present[id] = _kills[id]
	var holder := crown_holder(present)
	if holder == _crown:
		return
	_crown = holder
	for id: int in _players:
		_players[id].crowned = id == _crown
	if _crown != 0:
		Sfx.play("crown")
		_say("%s took the crown!" % _name_of(_crown), 1.8)

func _on_emoted(p: Player) -> void:
	var id := p.peer_id
	if _stats.has(id):
		_stats[id].emotes += 1

func _on_player_left(id: int) -> void:
	if _raid:
		_raid.on_left(id)
	var p: Player = _players.get(id)
	if p:
		if p.has_bomb and multiplayer.is_server():
			_net_bomb_boom.rpc(id)
		if _cm and id == _crown and multiplayer.is_server() and not _over:
			_drop_crown(p.global_position)
		p.queue_free()
		_players.erase(id)
	if id in finalists:
		finalists.erase(id)
		if multiplayer.is_server() and finalists.size() == 1 and not _over:
			_end.rpc(finalists[0], -1)
	if not multiplayer.is_server() or _over or _raid:
		return   # Extraction ends on its own (see Extraction)
	if _tdm:
		var alive := [0, 0]
		for k: int in _players:
			alive[_teams[k]] += 1
		if alive[0] == 0 or alive[1] == 0:
			_end.rpc(0, -1 if alive[0] == alive[1] else (0 if alive[1] == 0 else 1))
	elif _players.size() < 2:
		_end.rpc(_players.keys()[0] if not _players.is_empty() else 0, -1)

func _process(delta: float) -> void:
	if _event == MatchEvent.METEOR and _running:
		_event_clock -= delta
		if _event_clock <= 0.0:
			_event_clock += MatchEvent.METEOR_EVERY
	if _running and not _over:
		_time_left = maxf(_time_left - delta, 0.0)
		if survival:
			survival.tick(delta)
			return
		if _crown != 0 and _stats.has(_crown):
			_stats[_crown].crown += delta
		if _cm:
			if multiplayer.is_server():
				_tick_crown(delta)
				if not _over and _time_left <= 0.0 and finalists.is_empty():
					_finish_regulation()
			return
		if _time_left <= 0.0 and multiplayer.is_server() and not _rounds and not _raid:
			if _tdm:
				_end.rpc(0, leading_team(_kills, _deaths, _teams))
			else:
				_end.rpc(_leader(), -1)
		if multiplayer.is_server():
			for id: int in _players:
				var carrier: Player = _players[id]
				if carrier.has_bomb and carrier.bomb_left <= 0.0:
					_net_bomb_boom.rpc(id)
			if _drops_open:
				_pickup_timer -= delta
				if _pickup_timer <= 0.0:
					_pickup_timer = _cfg.pickup_every
					if _pickups.size() < _cfg.max_pickups:
						_host_drop()
			for pk: PvpPickup in _pickups.values():
				if pk.life > 0.0 and pk.life_left <= 0.0:
					_net_despawn_pickup.rpc(pk.id)   # the host's clock is the one that counts
					break
			if _event == MatchEvent.METEOR:
				_meteor_timer -= delta
				if _meteor_timer <= 0.0:
					_meteor_timer = MatchEvent.METEOR_EVERY
					var none: Array[Vector2] = []
					_net_meteor.rpc(pick_pickup_pos(_map, none, 0.0, 0.0))

## Host only, on every death: the drop gate (no drops until drop_after_deaths players have died) and the forced drop
## (one more every drop_per_deaths deaths after that). Kills pace the drops, not only the clock.
func _on_death_for_drops() -> void:
	var after := int(_cfg.drop_after_deaths)
	var per := int(_cfg.drop_per_deaths)
	if not _drops_open:
		if _kill_count >= after:
			_drops_open = true
			_pickup_timer = _cfg.first_pickup
		return
	if per > 0 and (_kill_count - after) % per == 0 and _pickups.size() < _cfg.max_pickups:
		_host_drop()
		_pickup_timer = _cfg.pickup_every

## Host only: rolls and places the next drop. Classic: the kinds of the Classic table; rares and epics on the centre circle
## when the mode says so; a drop sometimes falls near whoever is trailing (the catch-up: first option, never a better kind).
## Double Drop (event): the drop comes in a
## pair, on opposite sides of the centre. The kind and the position travel in the spawn RPC, so peers never touch the
## map's RNG or the dice.
func _host_drop() -> void:
	var taken: Array[Vector2] = []
	for pk: PvpPickup in _pickups.values():
		taken.append(pk.position)
	var kind: String
	var pos: Vector2
	var cu := catchup(_living_kills())
	var trailer: Player = _players.get(cu.peer)
	var near_trailer: bool = trailer != null and not trailer.down and randf() < CATCHUP_NEAR_CHANCE * float(cu.boost)
	kind = PvpPickup.roll(randf())
	if bool(_cfg.get("centre_rares", false)) and PvpPickup.tier_of(kind) >= PvpPickup.Tier.RARE:
		pos = pick_pickup_pos_centre(_map, taken)
	elif near_trailer:
		pos = pick_pickup_pos_near(_map, taken, trailer.global_position)
	else:
		pos = pick_pickup_pos(_map, taken)
	_net_spawn_pickup.rpc(_next_pickup, kind, pos)
	if _event == MatchEvent.DOUBLE and _pickups.size() < _cfg.max_pickups:
		taken.append(pos)
		var mirror := _map.spawn_point * 2.0 - pos   # the other side of the centre
		var pos2 := mirror if _map.is_reachable(mirror) and not _map.is_water(mirror) and _clear_of(mirror, taken, _cfg.apart) else pick_pickup_pos(_map, taken, _cfg.spawn_clear, _cfg.apart)
		_net_spawn_pickup.rpc(_next_pickup, PvpPickup.roll(randf()), pos2)

## Meteor Shower (event): every peer shows the telegraph and runs the same blast; damage still lands on each victim's own peer.
@rpc("authority", "call_local", "reliable")
func _net_meteor(pos: Vector2) -> void:
	_map.add_child(Explosion.new().setup(pos, MatchEvent.METEOR_RADIUS, MatchEvent.METEOR_DAMAGE, MatchEvent.METEOR_DELAY, null).as_meteor())
	Sfx.play("ult", pos, -4.0, 1.2)   # the Mage's meteor toll: something is coming

func _living_kills() -> Dictionary:
	var out := {}
	for id: int in _kills:
		if _players.has(id):
			out[id] = _kills[id]
	return out

## The player who trails the leader: {peer, boost}. boost grows 0..1 with the kill gap (full at CATCHUP_GAP kills) and is 0
## when nobody is behind, with fewer than two players, or when the lowest score is shared. Ties for last: lowest peer id.
static func catchup(kills: Dictionary) -> Dictionary:
	if kills.size() < 2:
		return {"peer": 0, "boost": 0.0}
	var lo := 0
	var hi_k := -1
	for id: int in kills:
		hi_k = maxi(hi_k, kills[id])
		if lo == 0 or kills[id] < kills[lo] or (kills[id] == kills[lo] and id < lo):
			lo = id
	var gap: int = hi_k - kills[lo]
	return {"peer": lo if gap > 0 else 0, "boost": clampf(float(gap) / CATCHUP_GAP, 0.0, 1.0)}

## A spot on open ground: away from every player spawn, the cover and other pickups. Classic keeps the defaults (central drops).
static func pick_pickup_pos(map: WorldMap, taken: Array[Vector2], spawn_clear := PICKUP_SPAWN_CLEAR, apart := PICKUP_APART) -> Vector2:
	for i in 150:
		var p := map.random_open_point()
		if _clear_of(p, map.spawn_points, spawn_clear) and _clear_of(p, map.cover, PICKUP_COVER_CLEAR) and _clear_of(p, taken, apart):
			return p
	return map.spawn_point   # arena centre

## Like pick_pickup_pos, but between CATCHUP_MIN and CATCHUP_MAX px from `near` (falls back to any valid spot).
static func pick_pickup_pos_near(map: WorldMap, taken: Array[Vector2], near: Vector2, spawn_clear := PICKUP_SPAWN_CLEAR, apart := PICKUP_APART) -> Vector2:
	for i in 100:
		var p := map.random_open_point()
		var d := p.distance_to(near)
		if d >= CATCHUP_MIN and d <= CATCHUP_MAX and _clear_of(p, map.spawn_points, spawn_clear) and _clear_of(p, map.cover, PICKUP_COVER_CLEAR) and _clear_of(p, taken, apart):
			return p
	return pick_pickup_pos(map, taken, spawn_clear, apart)

## A spot on the centre circle (inside the map's hold radius), off the cover and other drops: where rares and epics fall,
## so the beam says "come to the fort". Falls back to any open spot.
static func pick_pickup_pos_centre(map: WorldMap, taken: Array[Vector2]) -> Vector2:
	var r := map.hold_radius() - 40.0
	for i in 150:
		var p := map.random_open_point()
		if p.distance_to(map.spawn_point) <= r and _clear_of(p, map.cover, PICKUP_COVER_CLEAR) and _clear_of(p, taken, 120.0):
			return p
	return map.spawn_point if _clear_of(map.spawn_point, taken, 60.0) else pick_pickup_pos(map, taken)

static func _clear_of(p: Vector2, points: Array[Vector2], dist: float) -> bool:
	for q in points:
		if p.distance_to(q) < dist:
			return false
	return true

@rpc("authority", "call_local", "reliable")
func _net_spawn_pickup(id: int, kind: String, pos: Vector2) -> void:
	var pk := PvpPickup.new()
	pk.name = "pk%d" % id
	pk.id = id
	pk.kind = kind
	pk.position = pos
	pk.channel_time = GameMode.channel_time(Net.mode, PvpPickup.tier_of(kind))
	pk.life = float(_cfg.get("pickup_life", 0.0))
	pk.touched.connect(_on_pickup_touched)
	_map.add_child(pk)
	_pickups[id] = pk
	_next_pickup = maxi(_next_pickup, id + 1)
	if PvpPickup.tier_of(kind) == PvpPickup.Tier.EPIC:   # an ordinary drop is announced by its arrow and the radar
		_say("EPIC DROP!   %s" % PvpPickup.LABELS[kind], 2.2)

## A drop nobody took in time: gone on every peer (the host's clock decides).
@rpc("authority", "call_local", "reliable")
func _net_despawn_pickup(id: int) -> void:
	var pk: PvpPickup = _pickups.get(id)
	if pk == null:
		return
	_pickups.erase(id)
	pk.queue_free()

func _on_pickup_touched(id: int, peer: int) -> void:
	_claim.rpc_id(1, id, peer)

## The host serialises claims: the first one for an id wins, later ones find it already gone.
@rpc("any_peer", "call_local", "reliable")
func _claim(id: int, taker: int) -> void:
	if not multiplayer.is_server() or not _pickups.has(id):
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != taker and not Net.solo:
		return   # a peer can only claim for its own player (a solo match has the one peer claiming for its bots too)
	var outcome: String = _pickups[id].kind
	if outcome == "mystery":
		outcome = PvpPickup.mystery_outcome(randf(), _fs)   # the host rolls it so every peer sees the same result
	var p: Player = _players.get(taker)
	if outcome == "bomb" and (p == null or p.has_bomb):
		outcome = "damage"   # one potato per player
	_net_take.rpc(id, taker, outcome)

@rpc("authority", "call_local", "reliable")
func _net_take(id: int, peer: int, outcome: String) -> void:
	var pk: PvpPickup = _pickups.get(id)
	if pk == null:
		return
	_pickups.erase(id)
	pk.queue_free()
	Sfx.play("pickup", pk.position)
	if _stats.has(peer):
		_stats[peer].pickups += 1
	var p: Player = _players.get(peer)
	if p:
		if pk.kind == "mystery":
			p.float_text("Mystery box!", PvpPickup.COLORS["mystery"])
		p.apply_pickup(outcome)

# --- hot potato: touching another player passes it on; the host runs the fuse and decides when it blows

func _on_bomb_touch(other: Player, carrier: Player) -> void:
	_bomb_pass.rpc_id(1, carrier.peer_id, other.peer_id)

@rpc("any_peer", "call_local", "reliable")
func _bomb_pass(from_peer: int, to_peer: int) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != from_peer and not Net.solo:
		return
	var a: Player = _players.get(from_peer)
	var b: Player = _players.get(to_peer)
	if a == null or b == null or not a.has_bomb or b.has_bomb or b.down:
		return
	_net_bomb_move.rpc(from_peer, to_peer, a.bomb_left)

@rpc("authority", "call_local", "reliable")
func _net_bomb_move(from_peer: int, to_peer: int, fuse: float) -> void:
	var a: Player = _players.get(from_peer)
	var b: Player = _players.get(to_peer)
	if a:
		a.clear_bomb()
	if b:
		b.give_bomb(fuse)
		b.float_text("HOT POTATO!", PvpPickup.COLORS["bomb"])

@rpc("authority", "call_local", "reliable")
func _net_bomb_boom(peer: int) -> void:
	var p: Player = _players.get(peer)
	if p == null:
		return
	p.clear_bomb()
	Sfx.play("bomb_boom", p.global_position)
	# no source: it hurts the carrier too, and anyone it kills is a "blown up", not a kill for somebody
	_map.add_child(Explosion.new().setup(p.global_position, 150.0, 70, 0.05, null))

func _leader() -> int:
	if _cm or _rounds:
		return score_leader(_score, _kills, _players.keys())
	var best := 0
	for id: int in _players:
		if best == 0 or _kills[id] > _kills[best] or (_kills[id] == _kills[best] and _deaths[id] < _deaths[best]):
			best = id
	return best

## Crown mode: the present peer with the most points, then kills, then the lowest id; 0 when `present` is empty.
static func score_leader(score: Dictionary, kills: Dictionary, present: Array) -> int:
	var best := 0
	for id: int in present:
		if best == 0:
			best = id
			continue
		var s: float = score.get(id, 0.0)
		var bs: float = score.get(best, 0.0)
		if s > bs or (s == bs and (kills.get(id, 0) > kills.get(best, 0) or (kills.get(id, 0) == kills.get(best, 0) and id < best))):
			best = id
	return best

# --- Crown mode: the crown is a pickup, the score is seconds worn; the host owns every state change

func _drop_crown(at: Vector2, fell := false) -> void:
	if fell or _map.is_water(at) or _map.off_ground(at):
		at = _map.spawn_point
	_net_crown.rpc(0, at, _cfg.crown_grace)

# Keep fractional possession on the host. Clients only need changes to visible points.
func _add_crown_score(id: int, amount: float) -> void:
	var before := int(_score[id])
	_score[id] = minf(_score[id] + amount, _cfg.score_limit)
	var points := int(_score[id])
	if points != before:
		_crown_points.rpc(id, points)
	if points >= _cfg.score_limit and not _over:
		_end.rpc(id, -1)

@rpc("authority", "call_local", "reliable")
func _crown_points(id: int, points: int) -> void:
	if not multiplayer.is_server():
		_score[id] = points
	if not final_hunt and points >= ceili(_cfg.score_limit * 0.8):
		final_hunt = true
		Sfx.play("fight")
		_say("FINAL HUNT!   %s needs %d" % [_name_of(id), _cfg.score_limit - points], 2.0)

func _finish_regulation() -> void:
	var leader := _leader()
	var tied := _players.keys().filter(func(id): return int(_score[id]) == int(_score[leader]))
	if tied.size() <= 1:
		_end.rpc(leader, -1)
		return
	_net_crown.rpc(0, _map.spawn_point, _cfg.crown_grace)
	_overtime.rpc(tied)

@rpc("authority", "call_local", "reliable")
func _overtime(tied: Array) -> void:
	finalists = tied
	_time_left = 0.0
	Sfx.play("fight")
	_say("OVERTIME!   Hold for 3 seconds" if Net.local_id() in tied else "OVERTIME!   Only tied leaders can claim", 2.0)

@rpc("authority", "call_remote", "reliable")
func _hold_progress(seconds: float) -> void:
	overtime_hold = seconds

## Host only: the first appearance, the win check and the return to the centre of a crown nobody picks up.
func _tick_crown(delta: float) -> void:
	if _over:
		return
	if _crown_spawn_in != INF:
		_crown_spawn_in -= delta
		if _crown_spawn_in <= 0.0:
			_crown_spawn_in = INF
			_net_crown.rpc(0, _map.spawn_point, 0.0)
		return
	if _crown != 0:
		if finalists.is_empty():
			_add_crown_score(_crown, delta)
		else:
			var previous := int(overtime_hold * 10)
			overtime_hold += delta
			if overtime_hold >= OVERTIME_GOAL:
				_end.rpc(_crown, -1)
			elif int(overtime_hold * 10) != previous:
				_hold_progress.rpc(overtime_hold)
		return
	if _crown_obj == null:
		return
	_crown_free += delta
	if _crown_free >= float(_cfg.crown_reset):
		_crown_free = 0.0
		if _crown_obj.position.distance_to(_map.spawn_point) > 50.0:
			_net_crown.rpc(0, _map.spawn_point, 0.0)   # every peer announces it from the RPC

func _on_crown_touched(peer: int) -> void:
	if not finalists.is_empty() and peer not in finalists:
		return
	_crown_claim.rpc_id(1, peer)

## The host serialises claims: the first living player to touch a free crown wears it.
@rpc("any_peer", "call_local", "reliable")
func _crown_claim(taker: int) -> void:
	if not finalists.is_empty() and taker not in finalists:
		return
	if not multiplayer.is_server() or _over or _crown != 0 or _crown_obj == null or _crown_obj.grace > 0.0:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != taker and not Net.solo:
		return   # a peer can only claim for its own player (a solo match has the one peer claiming for its bots too)
	var p: Player = _players.get(taker)
	if p == null or p.down:
		return
	_net_crown.rpc(taker, Vector2.INF, 0.0)

## The crown's new state on every peer: worn by `holder`, or (holder 0) lying at `pos`, untouchable for `grace` seconds.
@rpc("authority", "call_local", "reliable")
func _net_crown(holder: int, pos: Vector2, grace: float) -> void:
	if _crown_obj != null:
		_crown_obj.queue_free()
		_crown_obj = null
	_crown = holder
	overtime_hold = 0.0
	_crown_free = 0.0
	for id: int in _players:
		_players[id].crowned = id == holder
	if holder != 0:
		Sfx.play("crown")
		if holder == Net.local_id() and finalists.is_empty():
			_say("You're king!   Dash to push hunters away", 1.8)
		else:
			_say("%s took the crown!" % _name_of(holder), 1.8)
		return
	_crown_obj = CrownPickup.new()
	_crown_obj.position = pos
	_crown_obj.grace = grace
	_crown_obj.touched.connect(_on_crown_touched)
	_map.add_child.call_deferred(_crown_obj) # deaths can arrive during physics queries
	if grace <= 0.0:
		Sfx.play("crown")
		_say("CROWN UP!", 1.8)

## Adds my kills to the leaderboard, once: when the match ends, or when I leave it early or the host does (_exit_tree).
func _post_kills() -> void:
	if _post_for != 0:
		Net.ranking.add_kills(_kills.get(_post_for, 0))
		_post_for = 0

@rpc("authority", "call_local", "reliable")
func _end(winner: int, win_team: int) -> void:
	_over = true
	if survival:
		survival.finish()
	_post_kills()
	_winner = winner
	Sfx.play("win")
	_set_players_active(false)
	var who: String = Net.roster[winner].name if Net.roster.has(winner) else "nobody"
	_match_menu.close()
	var names := {}
	for id: int in _stats:
		var p: Player = _players.get(id)
		names[id] = "%s (%s)" % [_name_of(id), p.hero.display_name] if p and p.hero else _name_of(id)   # awards say who on what
	var results: Control = ResultsScreen.new()
	results.board = scoreboard(winner, win_team)
	var mine: bool = winner == Net.local_id() or (_tdm and win_team >= 0 and _players.has(Net.local_id()) and _players[Net.local_id()].team == win_team)
	results.title = "Victory" if mine else "%s wins!" % who
	if _tdm:
		results.title = ("Victory" if mine else "%s team wins!" % Net.TEAM_NAMES[win_team]) if win_team >= 0 else "Draw!"
	if survival and winner == 0:
		results.title = "Draw!"
	results.sub = "%s on %s" % [str(_cfg.name), str(Arenas.info(Net.arena).name)]
	var me: Player = _players.get(Net.local_id())
	if survival and me and me.down and _last_ko.has(me.peer_id):
		var by: Player = _players.get(_last_ko[me.peer_id][0])
		if by and by != me:
			results.sub = "Knocked out by %s with %s" % [by.display_name, Friendslop.kit_text(by)]
		elif _last_ko[me.peer_id][1] == "zone":
			results.sub = "Knocked out by the ring"
	if survival and multiplayer.is_server():
		survival.log_match(winner)
		Net.settings["fs_first_pick"] = survival.last_place()
	results.arena_index = Net.arena
	results.rows = awards(_stats, _kills, _deaths, _killed_by, names)
	results.can_change_hero = Net.solo and bool(_cfg.hero_pick)
	if Net.solo or multiplayer.is_server():
		results.next_label = "Rematch" if Net.solo or survival else "Back to lobby"
		results.proceed = _continue_from_results
		if survival and not Net.solo:
			results.lobby = Net.back_to_lobby
	_results = results
	for pid: int in _players:   # every peer reports what its own players dealt; the Damage column fills in as they arrive
		if _players[pid].owns():
			_net_dealt.rpc(pid, _players[pid].dealt)
	_banner.get_parent().add_child(results)
	_banner.modulate.a = 0.0

@rpc("any_peer", "call_local", "reliable")
func _net_dealt(id: int, value: int) -> void:
	_dealt[id] = value
	if is_instance_valid(_results):
		_results.set_damage(id, value)

## Debug builds only: F9 Results (with made-up stats), F8 Draft shop (Draft Rounds only), F7 Loading screen.
func _debug_key(key: Key) -> bool:
	match key:
		KEY_F9:
			if _over:
				return true
			var ids: Array = _players.keys()
			ids.sort()
			for i in ids.size():
				_kills[ids[i]] = [7, 6, 3, 2, 2, 1, 1, 0][i % 8]
				_deaths[ids[i]] = [2, 4, 5, 7, 3, 6, 4, 8][i % 8]
				_players[ids[i]].dealt = 1840 - i * 230
			_stats[ids[0]].crown = 48.0
			_stats[ids[0]].best = 4
			_stats[ids[mini(1, ids.size() - 1)]].falls = 5
			if ids.size() > 2:
				_killed_by[Vector2i(ids[1], ids[2])] = 3
			_end(Net.local_id() if _players.has(Net.local_id()) else ids[0], -1)
			return true
		KEY_F8:
			if _rounds == null:
				_say("F8: the shop needs Draft Rounds", 2.0)
			elif _rounds.shop_ui.visible:
				_rounds.shop_ui.close()
			else:
				_rounds.shop.gold = maxi(_rounds.shop.gold, 24)
				_rounds.shop_ui.open("Debug shop", 14)
			return true
		KEY_F7:
			Wipe.scene(Net.LOADING_SCENE)
			return true
	return false

func _unhandled_input(event: InputEvent) -> void:
	if ChatBox.typing:
		return
	if OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo and _debug_key(event.keycode):
		get_viewport().set_input_as_handled()
		return
	var menu_pressed: bool = event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START)
	if menu_pressed:
		get_viewport().set_input_as_handled()
		if _over and not _raid:   # Extraction's night screen keeps the menu: one key must not end the run
			Net.leave()
		else:
			_match_menu.open()

func _exit_tree() -> void:
	_post_kills()
	OverheadHpBar.nameplates = false
	MatchEvent.current = MatchEvent.NONE   # the event is this match's; the next scene starts clean

func _continue_from_results() -> void:
	if Net.solo:
		get_tree().reload_current_scene()
	elif survival:
		Net.rematch()
	else:
		Net.back_to_lobby()

## The centre banner: "HEADLINE   small line". The headline punches in big; anything after three spaces is the small
## line under it, so a banner never reads as a sentence.
func _say(text: String, seconds: float) -> void:
	var parts := text.split("   ", false, 1)
	if _overlay != null:   # every big notice is the small strip under the score plate, like a ring-out
		var kind := "regicide" if text.begins_with("REGICIDE") else ("drop" if text.begins_with("EPIC") else "crown")
		_overlay.callout(parts[0].strip_edges() if not parts.is_empty() else "", parts[1].strip_edges() if parts.size() > 1 else "", kind, maxf(seconds - 0.4, 0.8))
		return
	_banner.text = parts[0].strip_edges() if not parts.is_empty() else ""
	_banner_sub.text = parts[1].strip_edges() if parts.size() > 1 else ""
	_banner.modulate.a = 1.0
	_banner.pivot_offset = _banner.size / 2.0
	_banner.scale = Vector2.ONE * 1.6
	if _banner_tween:
		_banner_tween.kill()
	_banner_tween = create_tween()
	_banner_tween.tween_property(_banner, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_banner_tween.tween_property(_banner, "modulate:a", 0.0, 0.5).set_delay(seconds)

## Bottom-right radar of the whole plateau: a framed map with a faint grid, cover, water, pickups by rarity, the crown,
## your camera view, you (pulsing white ring) and everyone else (blue ally / red foe, a crown over the leader).
class Radar extends Control:
	const CU := preload("res://scripts/ui/chita_ui.gd")
	const T := preload("res://scripts/ui/chita_theme.gd")
	const WIDTH := 200.0
	const MARGIN := 16.0
	const PAD := 10.0
	const HEAD := 26.0
	var arena: Node
	const PING_LIFE := 3.5
	const FIGHT_RANGE := 260.0   ## two foes this close (world px) are in a fight
	var _map := Rect2()
	var _scale := 1.0
	var _pings: Array[Dictionary] = []   ## {pos, kind, age}: popups that fade (combat, heal, item)
	var _seen := {}                      ## pickup instance id -> true, so only new drops ping
	var _primed := false

	func _ready() -> void:
		var inner := WIDTH - PAD * 2.0
		_map = Rect2(PAD, HEAD, inner, inner * WorldMap.ARENA_HALF.y / WorldMap.ARENA_HALF.x)
		_scale = inner / (WorldMap.ARENA_HALF.x * 2.0 * WorldMap.TILE)
		size = Vector2(WIDTH, HEAD + _map.size.y + PAD)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func _process(_delta: float) -> void:
		position = (get_viewport_rect().size - size - Vector2(MARGIN, MARGIN)).round()
		visible = not (arena._rounds and arena._rounds.in_yards())   # Draft creep yards are off the arena
		for p in _pings:
			p.age += _delta
		_pings = _pings.filter(func(p: Dictionary) -> bool: return p.age < PING_LIFE)
		var live := {}
		for pk: PvpPickup in arena._pickups.values():
			var key := pk.get_instance_id()
			live[key] = true
			if _primed and not _seen.has(key):
				ping(pk.position, "heal" if pk.kind == "heal" else "item")
		_seen = live
		_primed = true
		queue_redraw()

	## A popup on the map: kind "combat" (crossed swords), "heal" (green cross) or "item" (gold star).
	func ping(world: Vector2, kind: String) -> void:
		_pings.append({"pos": world, "kind": kind, "age": 0.0})

	func _to_radar(world: Vector2) -> Vector2:
		var spawn: Vector2 = arena._map.spawn_point
		var p: Vector2 = _map.get_center() + (world - spawn) * _scale
		return Vector2(clampf(p.x, _map.position.x + 3.0, _map.end.x - 3.0), clampf(p.y, _map.position.y + 3.0, _map.end.y - 3.0))

	func _draw() -> void:
		CU.draw_plate(self, Rect2(Vector2.ZERO, size), 1.0)
		var me_id := Net.local_id()
		var mine: Player = arena._players.get(me_id)
		var ev: String = MatchEvent.current
		MatchHud.outlined(self, T.DISPLAY, Vector2(PAD + 2.0, 19.0), "ARENA", 13, T.MUTED)
		var tag := MatchEvent.title(ev) if ev != MatchEvent.NONE else "%d players" % arena._players.size()
		MatchHud.outlined(self, T.TEXT_600, Vector2(size.x - PAD - 2.0 - 120.0, 18.0), tag, 12, MatchEvent.color(ev) if ev != MatchEvent.NONE else T.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, 120.0)
		draw_rect(_map, T.DEEP)
		for i in range(1, 4):   # the faint grid
			var gx := _map.position.x + _map.size.x * i / 4.0
			var gy := _map.position.y + _map.size.y * i / 4.0
			draw_line(Vector2(gx, _map.position.y), Vector2(gx, _map.end.y), Color(1, 1, 1, 0.05), 1.0)
			draw_line(Vector2(_map.position.x, gy), Vector2(_map.end.x, gy), Color(1, 1, 1, 0.05), 1.0)
		if MatchEvent.is_on(MatchEvent.FOG):   # Fog: the radar stays (vanishing looks like a bug) but shows nothing
			var fog := MatchEvent.color(MatchEvent.FOG)
			draw_rect(_map, Color(fog, 0.14))
			MatchHud.outlined(self, T.DISPLAY, Vector2(_map.position.x, _map.get_center().y + 8.0), "FOG", 24, Color(fog, 0.85), HORIZONTAL_ALIGNMENT_CENTER, _map.size.x)
			draw_rect(_map, T.INK, false, 3.0)
			return
		var cell := maxf(WorldMap.TILE * _scale, 2.0)
		for w: Vector2 in arena._map.water_spots:   # Colosseum: the deadly water
			var wp := _to_radar(w)
			draw_rect(Rect2(wp - Vector2(cell, cell) / 2.0, Vector2(cell, cell)), Color(T.ALLY, 0.55))
		for seg in arena._map.rails:
			draw_line(_to_radar(seg[0]), _to_radar(seg[1]), Color(T.MUTED, 0.7), 1.5)
		for c: Vector2 in arena._map.cover:
			var cp := _to_radar(c)
			draw_rect(Rect2(cp - Vector2(1.5, 1.5), Vector2(3, 3)), Color("#6f8a78"))
		if mine != null:   # what your camera sees
			var half := get_viewport_rect().size / 0.8 * _scale / 2.0
			var c := _to_radar(mine.global_position)
			draw_rect(Rect2(c - half, half * 2.0).intersection(_map), Color(T.CREAM, 0.4), false, 1.0)
		if arena.survival:
			arena.survival.radar(self, _scale)
		for pk: PvpPickup in arena._pickups.values():
			var p := _to_radar(pk.position)
			var col: Color = PvpPickup.COLORS[pk.kind]
			var tier := PvpPickup.tier_of(pk.kind)
			if pk.kind == "heal":   # a healing place reads as a plus
				_plus(p, 4.5, col)
				continue
			var r := 3.5 + tier * 1.5   # bigger = rarer; epics also get a gold ring
			var pts := PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)])
			draw_colored_polygon(pts, col)
			draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), T.INK, 1.0)
			if tier == PvpPickup.Tier.EPIC:
				draw_arc(p, r + 2.5, 0.0, TAU, 20, PvpPickup.TIER_COLORS[tier], 1.0)
		if arena._crown_obj != null:   # Crown mode: the crown on the ground is the objective, so it is the loudest mark
			var kp := _to_radar(arena._crown_obj.position)
			draw_texture_rect(ArenaUi.CROWN, Rect2(kp - Vector2(7, 7), Vector2(14, 14)), false)
			draw_arc(kp, 8.0 + 2.0 * sin(Time.get_ticks_msec() * 0.006), 0.0, TAU, 24, CrownPickup.GOLD, 1.5)
		_draw_fights(mine)
		for id: int in arena._players:
			var pl: Player = arena._players[id]
			if id == me_id or pl.down or pl.hidden_from(mine):
				continue   # a Smoke Screen / Stalk fade hides him from the radar too
			var p := _to_radar(pl.global_position)
			var ally: bool = mine != null and mine.team >= 0 and pl.team == mine.team
			draw_circle(p, 4.5, T.INK)
			draw_circle(p, 3.0, T.ALLY if ally else T.HP)
			if id == arena._crown:
				draw_texture_rect(ArenaUi.CROWN, Rect2(p + Vector2(-5, -13), Vector2(10, 10)), false)
		if mine != null and not mine.down:   # you, last so nobody hides you
			var p := _to_radar(mine.global_position)
			var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.006)
			draw_arc(p, 6.5 + pulse * 2.0, 0.0, TAU, 24, Color(1, 1, 1, 0.5 * (1.0 - pulse)), 1.5)
			draw_circle(p, 5.0, T.INK)
			draw_circle(p, 3.5, T.CREAM)
			if mine.player_index >= 0 and arena._crown == me_id:
				draw_texture_rect(ArenaUi.CROWN, Rect2(p + Vector2(-5, -14), Vector2(10, 10)), false)
		for pg in _pings:
			_draw_ping(pg)
		draw_rect(_map, T.INK, false, 3.0)   # the inset frame over the edge markers
		for corner in [_map.position, Vector2(_map.end.x, _map.position.y), Vector2(_map.position.x, _map.end.y), _map.end]:   # gold corner pegs
			draw_rect(Rect2(corner - Vector2(2, 2), Vector2(4, 4)), T.GOLD)

	func _plus(c: Vector2, r: float, col: Color) -> void:
		draw_rect(Rect2(c - Vector2(r + 1.0, r / 2.0 + 1.0), Vector2(r * 2.0 + 2.0, r + 2.0)), T.INK)
		draw_rect(Rect2(c - Vector2(r / 2.0 + 1.0, r + 1.0), Vector2(r + 2.0, r * 2.0 + 2.0)), T.INK)
		draw_rect(Rect2(c - Vector2(r, r / 2.0), Vector2(r * 2.0, r)), col)
		draw_rect(Rect2(c - Vector2(r / 2.0, r), Vector2(r, r * 2.0)), col)

	func _swords(c: Vector2, r: float, col: Color) -> void:
		for sgn in [-1.0, 1.0]:
			draw_line(c + Vector2(-r, -r * sgn), c + Vector2(r, r * sgn), T.INK, 4.0)
		for sgn in [-1.0, 1.0]:
			draw_line(c + Vector2(-r, -r * sgn), c + Vector2(r, r * sgn), col, 2.0)

	func _star(c: Vector2, r: float, col: Color) -> void:
		var pts := PackedVector2Array()
		for i in 8:
			var a := -PI / 2.0 + i * TAU / 8.0
			pts.append(c + Vector2.from_angle(a) * (r if i % 2 == 0 else r * 0.45))
		draw_colored_polygon(pts, col)
		pts.append(pts[0])
		draw_polyline(pts, T.INK, 1.0)

	## Foes close to each other are mid-fight: crossed swords at the midpoint, pulsing.
	func _draw_fights(mine: Player) -> void:
		var ids: Array = arena._players.keys()
		for i in ids.size():
			var a: Player = arena._players[ids[i]]
			if a.down:
				continue
			for j in range(i + 1, ids.size()):
				var b: Player = arena._players[ids[j]]
				if b.down or (a.team >= 0 and a.team == b.team) or a.hidden_from(mine) or b.hidden_from(mine):
					continue
				if a.global_position.distance_to(b.global_position) < FIGHT_RANGE:
					var c := _to_radar((a.global_position + b.global_position) / 2.0)
					var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012)
					draw_arc(c, 7.0 + pulse * 3.0, 0.0, TAU, 20, Color(T.HP, 0.6 * (1.0 - pulse)), 1.5)
					_badge(c, "combat", 0.8, 1.0, Time.get_ticks_msec() / 1000.0)

	## A popup: a map pin that pops in with a bounce, a burst of sparks, two rings and then fades.
	func _draw_ping(pg: Dictionary) -> void:
		var age: float = pg.age
		var kind: String = pg.kind
		var k := age / PING_LIFE
		var c := _to_radar(pg.pos)
		var col := _kind_color(kind)
		var a := clampf((1.0 - k) / 0.2, 0.0, 1.0)
		for i in 2:   # two rings, one after the other
			var rk := fposmod(age * 1.1 - i * 0.35, 1.0)
			if age * 1.1 - i * 0.35 > 0.0:
				draw_arc(c, 3.0 + 16.0 * rk, 0.0, TAU, 28, Color(col, 0.85 * (1.0 - rk) * a), 2.0)
		if age < 0.55:   # sparks fly off the spot
			for i in 8:
				var ang := i * TAU / 8.0 + 0.3
				var d := 4.0 + 16.0 * (age / 0.55)
				draw_rect(Rect2(c + Vector2.from_angle(ang) * d - Vector2(1.5, 1.5), Vector2(3, 3)), Color(T.CREAM if i % 2 == 0 else col, 1.0 - age / 0.55))
		var t := clampf(age / 0.28, 0.0, 1.0)
		var pop := 1.0 + 2.2 * pow(t - 1.0, 3.0) + 1.2 * pow(t - 1.0, 2.0)   # overshoots, then settles at 1
		_badge(c, kind, pop, a, age)

	func _kind_color(kind: String) -> Color:
		if kind == "heal":
			return Color("#59f08a")
		if kind == "item":
			return T.GOLD_HI
		return T.HP

	func _badge_centre(c: Vector2, t: float) -> Vector2:
		var b := c + Vector2(0, -17.0 + 1.6 * sin(t * 7.0))   # a gentle bob
		return Vector2(b.x, maxf(b.y, _map.position.y + 11.0))

	## The pin: a pointed tail to the spot, a notched ink-edged badge in the kind's colour with a lit top edge and its icon.
	func _badge(c: Vector2, kind: String, s: float, a: float, t: float) -> void:
		if s <= 1.0 / 3.0:
			return # The three-pixel corners overlap while the pin is still popping in.
		var col := _kind_color(kind)
		var b := _badge_centre(c, t)
		var r := 9.0 * s
		draw_colored_polygon(PackedVector2Array([b + Vector2(-4.0 * s, r - 2.0), b + Vector2(4.0 * s, r - 2.0), c + Vector2(0, -1.0)]), Color(T.INK, a))
		draw_colored_polygon(PackedVector2Array([b + Vector2(-2.5 * s, r - 2.0), b + Vector2(2.5 * s, r - 2.0), c + Vector2(0, -3.0)]), Color(col, a))
		var outer := PackedVector2Array([b + Vector2(-r + 3, -r - 2), b + Vector2(r - 3, -r - 2), b + Vector2(r + 2, -r + 3), b + Vector2(r + 2, r - 3), b + Vector2(r - 3, r + 2), b + Vector2(-r + 3, r + 2), b + Vector2(-r - 2, r - 3), b + Vector2(-r - 2, -r + 3)])
		draw_colored_polygon(outer, Color(T.INK, a))
		draw_rect(Rect2(b - Vector2(r, r), Vector2(r * 2.0, r * 2.0)).grow(-0.5), Color(col, a))
		draw_rect(Rect2(b - Vector2(r, r), Vector2(r * 2.0, r * 0.45)), Color(1, 1, 1, 0.35 * a))   # the lit top edge
		draw_rect(Rect2(b + Vector2(-r, r * 0.55), Vector2(r * 2.0, r * 0.45)), Color(0, 0, 0, 0.22 * a))
		var ink := Color(T.INK, a)
		match kind:
			"heal":   # a bold plus
				draw_rect(Rect2(b - Vector2(r * 0.18, r * 0.62), Vector2(r * 0.36, r * 1.24)), Color.WHITE * Color(1, 1, 1, a))
				draw_rect(Rect2(b - Vector2(r * 0.62, r * 0.18), Vector2(r * 1.24, r * 0.36)), Color.WHITE * Color(1, 1, 1, a))
			"item":   # a four-point sparkle
				var q := r * 0.7
				draw_colored_polygon(PackedVector2Array([b + Vector2(0, -q), b + Vector2(q * 0.3, -q * 0.3), b + Vector2(q, 0), b + Vector2(q * 0.3, q * 0.3), b + Vector2(0, q), b + Vector2(-q * 0.3, q * 0.3), b + Vector2(-q, 0), b + Vector2(-q * 0.3, -q * 0.3)]), ink)
			_:   # crossed swords
				var q := r * 0.58
				for sgn in [-1.0, 1.0]:
					draw_line(b + Vector2(-q, -q * sgn), b + Vector2(q, q * sgn), Color(1, 1, 1, a), 2.0)
				draw_rect(Rect2(b - Vector2(1.2, 1.2), Vector2(2.4, 2.4)), ink)
