extends Node
## Autoload "Net": the online session. Steam lobbies carry the connection (SteamMultiplayerPeer from GodotSteam);
## everything after that is plain Godot high-level multiplayer. The host (peer 1) owns the roster and starts matches.
## Dev shim (host also takes --mode=ffa|tdm, --time=SECONDS, --kills=N, --rounds=N): `-- --enet-host` / `-- --enet-join=127.0.0.1` (plus --name=, --hero=, --autostart=N) skip Steam so two local
## instances can test gameplay. Steam has to be running for the real path.

signal status(text: String)
signal lobby_list(lobbies: Array)     ## [{id, name, members}]
signal roster_changed
signal settings_changed
signal player_left(peer_id: int)
signal match_go                       ## every peer has finished loading the match scene
signal chat_received(line: Dictionary) ## {peer, name, text, team, slot, at}; the line is already in chat_log

const APP_ID := 480                   ## Spacewar (Valve's test app); replace with the real App ID before shipping
const GAME_TAG := "chita-pvp"
const MAX_PLAYERS := 8
const MIN_PLAYERS := 2
const LOBBY_PUBLIC := 2               ## Steam ELobbyType
const LOBBY_OK := 1                   ## EResult OK / chat-room-enter success
const PORT := 24567                   ## dev ENet only
const BOT_ID := 1000                  ## bots are local players with made-up peer ids BOT_ID + n (a solo match has no network, so they cannot clash)
const BOT_NAMES := ["Ann", "Bo", "Cy", "Dee", "Eli", "Fay", "Gus"]
const MENU_SCENE := "res://scenes/main_menu.tscn"
const HERO_SCENE := "res://scenes/hero_pick.tscn"
const MATCH_SCENE := "res://scenes/pvp_match.tscn"
const LOADING_SCENE := "res://scenes/loading.tscn"   ## shown on the way into MATCH_SCENE, which it then loads

const DEFAULT_SETTINGS := {"mode": "ffa", "time_limit": 300, "kill_limit": 15, "friendly_fire": false, "rounds": 5, "map_seed": 0}   ## time/kill limit 0 = off; rounds: Draft Rounds only; map_seed: Extraction's map, rolled per match
const TEAM_NAMES := ["Red", "Blue"]
const CHAT_MAX := 120                 ## chars per chat line
const CHAT_LOG := 50                  ## lines kept

var settings := DEFAULT_SETTINGS.duplicate()   ## host-owned, synced with the roster
var roster := {}                      ## peer_id -> {name: String, hero: String, slot: int, team: int}
var my_name := "Player"
var my_hero := "wizard"
var in_match := false
var lobby_id := 0
var last_status := ""
var dev_enet := false
var autostart := 0
var solo := false                     ## practice against bots: no network, the roster holds the player and the bots
var bot_skill := 0.6
var solo_rounds := 5                  ## Draft Rounds length chosen on the solo menu
var mode := GameMode.CLASSIC          ## the match mode: the host's lobby choice (synced to every peer), or the solo menu choice
var arena := 0:
	get:
		return GameMode.CROWN_ARENA if mode == GameMode.CROWN else arena
var solo_auto := false                ## dev: `-- --solo=N` skips the menu and the hero pick
var chat_log: Array[Dictionary] = []  ## the session's chat (see ChatBox); cleared on leaving
var ranking := Ranking.new()          ## the kill leaderboard, and my total on it

var _steam: Object                    ## the GodotSteam singleton, null when the extension is missing
var _steam_ready := false
var _loaded := {}                     ## host only: peers whose match scene is built
var _entering := false                ## host only: the arena switch has been sent
var _open: Array = []                 ## the last lobby list, as in lobby_list
var _quick := false                   ## quick_match() is looking for a lobby, until one lets us in
var _quick_tried := {}                ## lobby ids it has already tried

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func() -> void: _join_failed("Could not connect to the host"))
	multiplayer.server_disconnected.connect(func() -> void: _join_failed("The host left"))
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--mode=") and GameMode.valid(a.get_slice("=", 1)):
			mode = a.get_slice("=", 1)   # dev: before --solo (start_solo is deferred, but --autostart / --enet need it too)
		if a.begins_with("--arena="):
			arena = clampi(int(a.get_slice("=", 1)), 0, Arenas.LIST.size() - 1)
	for a in args:
		if a.begins_with("--name="):
			my_name = a.get_slice("=", 1)
		elif a.begins_with("--hero="):
			my_hero = a.get_slice("=", 1)
		elif a.begins_with("--solo="):
			solo_auto = true
			start_solo.call_deferred(int(a.get_slice("=", 1)), bot_skill)
		elif a.begins_with("--mode="):
			settings.mode = a.get_slice("=", 1)
		elif a.begins_with("--rounds="):
			solo_rounds = maxi(int(a.get_slice("=", 1)), 1)
			settings.rounds = solo_rounds
		elif a.begins_with("--time="):
			settings.time_limit = int(a.get_slice("=", 1))
		elif a.begins_with("--kills="):
			settings.kill_limit = int(a.get_slice("=", 1))
		elif a.begins_with("--autostart="):
			autostart = int(a.get_slice("=", 1))
		elif a == "--enet-host":
			dev_enet = true
		elif a.begins_with("--enet-join="):
			dev_enet = true
	if dev_enet:
		_dev_connect.call_deferred(args)
		return
	if Engine.has_singleton("Steam"):
		_steam = Engine.get_singleton("Steam")
		var res: Dictionary = _steam.steamInitEx(APP_ID, true)   # true: GodotSteam pumps callbacks itself
		_steam_ready = res.get("status", 1) == 0
		if _steam_ready:
			my_name = _steam.getPersonaName()
			_steam.lobby_created.connect(_on_lobby_created)
			_steam.lobby_joined.connect(_on_lobby_joined)
			_steam.lobby_match_list.connect(_on_lobby_match_list)
			_steam.join_requested.connect(func(id: int, _friend: int) -> void: join(id))
			ranking.setup(_steam)
		else:
			push_warning("Steam init failed: %s" % res)

## True when hosting/joining can work (Steam is up, or the dev ENet shim is on).
func available() -> bool:
	return _steam_ready or dev_enet

func is_host() -> bool:
	return multiplayer.has_multiplayer_peer() and multiplayer.is_server() and not roster.is_empty()

func local_id() -> int:
	return multiplayer.get_unique_id()

# --- solo practice -----------------------------------------------------------------

## A match against `bots` bots (skill 0..1) on the same arena. The player is peer 1; the bots are local players with made-up ids.
func start_solo(bots: int, skill: float) -> void:
	if not roster.is_empty() and not solo:
		return   # a real lobby is open
	roster.clear()
	var pool_seed: int = settings.get("pool_seed", randi() | 1)
	settings = DEFAULT_SETTINGS.duplicate()
	settings["pool_seed"] = pool_seed
	settings.rounds = solo_rounds
	settings.map_seed = randi()
	_add(1, my_name, my_hero)
	var heroes := Hero.all()
	if mode == GameMode.CROWN:
		heroes = heroes.filter(func(h: Hero): return h.id in GameMode.CROWN_HEROES and h.id != my_hero)
		heroes.shuffle()
	for i in clampi(bots, 1, MAX_PLAYERS - 1):
		roster[BOT_ID + i] = {"name": "Bot " + BOT_NAMES[i % BOT_NAMES.size()], "hero": heroes[i % heroes.size()].id, "slot": i + 1, "ready": true, "bot": true, "skill": skill}
	solo = true
	bot_skill = skill
	in_match = true
	_entering = false
	_loaded.clear()
	_lock_heroes()
	get_tree().change_scene_to_file(_first_scene())

# --- match mode --------------------------------------------------------------------

## Friendslop: everyone plays the mode's hero, so the pick screen is skipped. Classic keeps the roster's own picks.
func _lock_heroes() -> void:
	if mode == GameMode.CROWN:
		for r: Dictionary in roster.values():
			if r.hero not in GameMode.CROWN_HEROES:
				r.hero = GameMode.CROWN_HEROES[0]
	var forced: String = GameMode.cfg(mode).hero
	if forced != "":
		for r: Dictionary in roster.values():
			r.hero = forced
			r.ready = true

func _first_scene() -> String:
	return HERO_SCENE if GameMode.cfg(mode).hero_pick else LOADING_SCENE

## Host only: choose the mode in the lobby; every peer follows.
func set_mode(m: String) -> void:
	if not GameMode.valid(m):
		return
	mode = m
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		mode_sync.rpc(m)
	roster_changed.emit()

## Host only: choose the arena in the lobby; every peer follows.
func set_arena(index: int) -> void:
	arena = posmod(index, Arenas.LIST.size())
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		arena_sync.rpc(arena)
	roster_changed.emit()

@rpc("authority", "call_remote", "reliable")
func arena_sync(index: int) -> void:
	arena = clampi(index, 0, Arenas.LIST.size() - 1)
	roster_changed.emit()

@rpc("authority", "call_remote", "reliable")
func mode_sync(m: String) -> void:
	if GameMode.valid(m):
		mode = m
		roster_changed.emit()

# --- Steam lobby -----------------------------------------------------------------

func host() -> void:
	if not _steam_ready:
		_say("Steam is not running (start Steam, then restart the game)")
		return
	_quick = false
	_say("Creating lobby...")
	_steam.createLobby(LOBBY_PUBLIC, MAX_PLAYERS)

func refresh_lobbies() -> void:
	if not _steam_ready:
		return
	_steam.addRequestLobbyListStringFilter("game", GAME_TAG, 0)
	_steam.addRequestLobbyListDistanceFilter(3)   # worldwide
	_steam.addRequestLobbyListResultCountFilter(20)
	_steam.requestLobbyList()

func join(id: int) -> void:
	if _steam_ready and lobby_id == 0:
		_quick = false
		_say("Joining...")
		_steam.joinLobby(id)

## Join by typed/pasted lobby ID. Returns false if the text is not a number.
func join_by_id(text: String) -> bool:
	if not text.strip_edges().is_valid_int():
		_say("That is not a lobby ID")
		return false
	join(text.strip_edges().to_int())
	return true

## One press into a lobby: the fullest open one, or a new public one when there is none to join (the next player who
## presses it lands there). Pressing again starts the search over.
func quick_match() -> void:
	if not _steam_ready:
		_say("Steam is not running (start Steam, then restart the game)")
		return
	if lobby_id != 0:
		return
	_quick = true
	_quick_tried.clear()
	_say("Looking for a match...")
	refresh_lobbies()

func cancel_quick() -> void:
	_quick = false

## The lobby with the most players that has a free seat and is not in `skip`, or 0. Ties go to the first: Steam lists the
## nearest first, and already leaves out full lobbies and those in a match.
static func best_lobby(lobbies: Array, skip := {}) -> int:
	var best := 0
	var most := -1
	for l: Dictionary in lobbies:
		if l.members > most and l.members < MAX_PLAYERS and not skip.has(l.id):
			best = l.id
			most = l.members
	return best

func _quick_next() -> void:
	var id := best_lobby(_open, _quick_tried)
	if id == 0:
		host()
		return
	_quick_tried[id] = true
	_say("Joining...")
	_steam.joinLobby(id)

## The lobby did not let us in, or its host left. A quick match goes on to the next one.
func _join_failed(message: String) -> void:
	_reset(message)
	if _quick:
		_quick_next()

func invite_friends() -> void:
	if _steam_ready and lobby_id != 0:
		_steam.activateGameOverlayInviteDialog(lobby_id)

func _on_lobby_created(result: int, id: int) -> void:
	if result != LOBBY_OK:
		_say("Could not create the lobby (error %d)" % result)
		return
	lobby_id = id
	_steam.setLobbyData(id, "game", GAME_TAG)
	_steam.setLobbyData(id, "name", "%s's match" % my_name)
	var peer: MultiplayerPeer = ClassDB.instantiate("SteamMultiplayerPeer")
	var err: int = peer.host_with_lobby(id)
	if err != OK:
		_say("Could not host (error %d)" % err)
		return
	multiplayer.multiplayer_peer = peer
	_add(1, my_name, my_hero)
	_say("Lobby open. Invite friends or wait for players.")

func _on_lobby_joined(id: int, _permissions: int, _locked: bool, response: int) -> void:
	if _steam.getLobbyOwner(id) == _steam.getSteamID():
		return   # the lobby's creator also gets this signal
	if response != LOBBY_OK:
		_say("Could not join the lobby (error %d)" % response)
		if _quick:
			_quick_next()
		return
	lobby_id = id
	var peer: MultiplayerPeer = ClassDB.instantiate("SteamMultiplayerPeer")
	var err: int = peer.connect_to_lobby(id)
	if err != OK:
		_join_failed("Could not connect (error %d)" % err)
		return
	multiplayer.multiplayer_peer = peer
	_say("Connecting...")

func _on_lobby_match_list(ids: Array) -> void:
	var out := []
	for id: int in ids:
		out.append({"id": id, "name": _steam.getLobbyData(id, "name"), "members": _steam.getNumLobbyMembers(id)})
	_open = out
	lobby_list.emit(out)
	if _quick and lobby_id == 0:
		_quick_next()

# --- dev ENet shim ---------------------------------------------------------------

func _dev_connect(args: PackedStringArray) -> void:
	var peer := ENetMultiplayerPeer.new()
	for a in args:
		if a == "--enet-host":
			peer.create_server(PORT, MAX_PLAYERS - 1)
			multiplayer.multiplayer_peer = peer
			_add(1, my_name, my_hero)
			_say("Dev host on port %d" % PORT)
		elif a.begins_with("--enet-join="):
			peer.create_client(a.get_slice("=", 1), PORT)
			multiplayer.multiplayer_peer = peer
			_say("Dev connecting...")

# --- roster ----------------------------------------------------------------------

func _on_peer_connected(_id: int) -> void:
	pass   # clients announce themselves with register() once connected

func _on_connected() -> void:
	register.rpc_id(1, my_name, my_hero)

func _on_peer_disconnected(id: int) -> void:
	player_left.emit(id)
	if multiplayer.is_server():
		_loaded.erase(id)
		if roster.erase(id):
			if in_match:
				_check_go()
			else:
				_broadcast()

func _add(id: int, pname: String, hero: String) -> void:
	var taken := roster.values().map(func(r: Dictionary) -> int: return r.slot)
	var slot := 0
	while slot in taken:
		slot += 1
	roster[id] = {"name": pname, "hero": hero, "slot": slot, "ready": false, "team": smaller_team()}
	roster_changed.emit()
	if multiplayer.is_server() and autostart > 0 and roster.size() >= autostart and not in_match:
		start_match.call_deferred()

func _broadcast() -> void:
	ensure_pool_seed()
	roster_changed.emit()
	settings_changed.emit()
	roster_sync.rpc(roster, settings)
	mode_sync.rpc(mode)
	arena_sync.rpc(arena)

## The team (0/1) with fewer players, for auto-balancing new joiners.
func smaller_team() -> int:
	var n := [0, 0]
	for r: Dictionary in roster.values():
		n[int(r.get("team", 0))] += 1
	return 0 if n[0] <= n[1] else 1

func is_team_mode() -> bool:
	return mode != GameMode.CROWN and settings.mode == "tdm" and not GameMode.is_friendslop(mode)

## Host only: change a lobby setting (mode, time_limit, kill_limit, friendly_fire, rounds).
func set_setting(key: String, value: Variant) -> void:
	if not multiplayer.is_server() or in_match or not settings.has(key):
		return
	settings[key] = value
	if key == "mode":
		_rebalance()
	_broadcast()

func _rebalance() -> void:
	var ids := roster.keys()
	ids.sort_custom(func(a: int, b: int) -> bool: return roster[a].slot < roster[b].slot)
	for i in ids.size():
		roster[ids[i]].team = i % 2

## Move `id` to the other team. A client may only move itself; the host may move anyone.
func switch_team(id: int) -> void:
	if multiplayer.is_server():
		_switch_team(id)
	else:
		_request_team.rpc_id(1, id)

@rpc("any_peer", "reliable")
func _request_team(id: int) -> void:
	if multiplayer.is_server() and multiplayer.get_remote_sender_id() == id:
		_switch_team(id)

func _switch_team(id: int) -> void:
	if in_match or not roster.has(id) or roster[id].get("bot", false):
		return
	roster[id].team = 1 - int(roster[id].get("team", 0))
	_broadcast()

@rpc("any_peer", "reliable")
func register(pname: String, hero: String) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if roster.size() >= MAX_PLAYERS or in_match:
		multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	_add(id, pname.substr(0, 20), hero)
	_broadcast()

func set_hero(hero: String) -> void:
	if in_match and mode == GameMode.CROWN and hero not in GameMode.CROWN_HEROES:
		return
	my_hero = hero
	if multiplayer.has_multiplayer_peer() and not roster.is_empty():
		if multiplayer.is_server():
			roster[1].hero = hero
			_broadcast()
		else:
			_set_hero.rpc_id(1, hero)

@rpc("any_peer", "reliable")
func _set_hero(hero: String) -> void:
	if mode == GameMode.CROWN and hero not in GameMode.CROWN_HEROES:
		return
	var id := multiplayer.get_remote_sender_id()
	if multiplayer.is_server() and roster.has(id):
		roster[id].hero = hero
		_broadcast()

@rpc("authority", "reliable")
func roster_sync(r: Dictionary, s: Dictionary) -> void:
	_quick = false   # the host has let us in
	roster = r
	settings = s
	roster_changed.emit()
	settings_changed.emit()

# --- match flow ------------------------------------------------------------------

## Friendslop: one item set per lobby session, rolled once and kept until the lobby is left.
func ensure_pool_seed() -> void:
	if not settings.has("pool_seed"):
		settings["pool_seed"] = randi() | 1

## Host only: straight into another match with the same lobby, mode and arena.
func rematch() -> void:
	if not multiplayer.is_server() or not in_match or roster.size() < MIN_PLAYERS:
		return
	_lock_heroes()
	settings.map_seed = randi()
	_begin_match.rpc(roster, settings, mode, arena)

func start_match() -> void:
	if not multiplayer.is_server() or roster.size() < MIN_PLAYERS or in_match:
		return
	if _steam_ready and lobby_id != 0:
		_steam.setLobbyJoinable(lobby_id, false)
	for r: Dictionary in roster.values():
		r.ready = false
	_lock_heroes()
	ensure_pool_seed()
	settings.map_seed = randi()
	settings.erase("camp")   # Extraction: a new match from the lobby is a new run
	_begin_match.rpc(roster, settings, mode, arena)

@rpc("authority", "call_local", "reliable")
func _begin_match(r: Dictionary, s: Dictionary, match_mode: String, match_arena: int) -> void:
	arena = clampi(match_arena, 0, Arenas.LIST.size() - 1)
	roster = r
	settings = s
	mode = match_mode if GameMode.valid(match_mode) else GameMode.CLASSIC
	in_match = true
	_loaded.clear()
	_entering = false
	get_tree().change_scene_to_file(_first_scene())

## Host only (a solo match too): Extraction's next level (day camp or night), straight into a new match scene.
## settings.camp says which and carries the run over; heroes stay as picked.
func next_level() -> void:
	if not multiplayer.is_server() or not in_match:
		return
	settings.map_seed = randi()
	_next_level.rpc(roster, settings)

@rpc("authority", "call_local", "reliable")
func _next_level(r: Dictionary, s: Dictionary) -> void:
	roster = r
	settings = s
	_loaded.clear()
	get_tree().change_scene_to_file(MATCH_SCENE)

## Hero-pick phase: everyone picks a hero (set_hero) and presses ready; the host then sends everyone into the arena.
func set_ready(value: bool) -> void:
	if multiplayer.is_server():
		roster[1].ready = value
		_broadcast()
	else:
		_set_ready.rpc_id(1, value)

@rpc("any_peer", "reliable")
func _set_ready(value: bool) -> void:
	var id := multiplayer.get_remote_sender_id()
	if multiplayer.is_server() and roster.has(id):
		roster[id].ready = value
		_broadcast()

func all_ready() -> bool:
	return not roster.is_empty() and roster.values().all(func(r: Dictionary) -> bool: return r.ready)

func enter_arena() -> void:
	if multiplayer.is_server() and in_match and not _entering:
		_entering = true
		_enter_arena.rpc()

@rpc("authority", "call_local", "reliable")
func _enter_arena() -> void:
	get_tree().change_scene_to_file(LOADING_SCENE)

## The match scene calls this once its players exist. RPCs sent before every peer has them would hit missing nodes,
## so the host releases everyone together with match_go.
func report_loaded() -> void:
	if multiplayer.is_server():
		_loaded[1] = true
		_check_go()
	else:
		_peer_loaded.rpc_id(1)

@rpc("any_peer", "reliable")
func _peer_loaded() -> void:
	if multiplayer.is_server():
		_loaded[multiplayer.get_remote_sender_id()] = true
		_check_go()

func _check_go() -> void:
	if roster.keys().all(func(id: int) -> bool: return _loaded.has(id) or roster[id].get("bot", false)):
		_loaded.clear()
		_go.rpc()

@rpc("authority", "call_local", "reliable")
func _go() -> void:
	match_go.emit()

func back_to_lobby() -> void:
	if multiplayer.is_server():
		if _steam_ready and lobby_id != 0:
			_steam.setLobbyJoinable(lobby_id, true)
		_back.rpc()

@rpc("authority", "call_local", "reliable")
func _back() -> void:
	in_match = false
	get_tree().change_scene_to_file(MENU_SCENE)

# --- chat --------------------------------------------------------------------------

## Sends a chat line to everyone (offline / solo: just shows it here).
func send_chat(text: String) -> void:
	text = text.strip_edges().left(CHAT_MAX)
	if text.is_empty():
		return
	var peer := multiplayer.multiplayer_peer
	if solo or roster.is_empty() or peer == null or peer is OfflineMultiplayerPeer:
		_push_chat(local_id() if peer != null else 1, text)
	else:
		_chat.rpc(text)

@rpc("any_peer", "call_local", "reliable")
func _chat(text: String) -> void:
	var from := multiplayer.get_remote_sender_id()
	if from == 0:
		from = local_id()
	_push_chat(from, text.strip_edges().left(CHAT_MAX))   # trimmed again: never trust the sender

func _push_chat(from: int, text: String) -> void:
	if text.is_empty():
		return
	var info: Dictionary = roster.get(from, {})
	var line := {"peer": from, "name": info.get("name", my_name), "text": text, "team": int(info.get("team", -1)),
		"slot": int(info.get("slot", 0)), "at": Time.get_ticks_msec()}
	chat_log.append(line)
	if chat_log.size() > CHAT_LOG:
		chat_log.pop_front()
	chat_received.emit(line)

## Drop the connection and return to the lobby screen (also used when the host disappears).
func leave() -> void:
	_quick = false
	_reset("")

func _reset(message: String) -> void:
	chat_log.clear()
	if _steam_ready and lobby_id != 0:
		_steam.leaveLobby(lobby_id)
	lobby_id = 0
	roster.clear()
	settings = DEFAULT_SETTINGS.duplicate()
	solo = false
	in_match = false
	roster_changed.emit()
	if multiplayer.has_multiplayer_peer():
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()   # the engine's startup default: with null, every RPC (gym attacks) fails
	if get_tree().current_scene == null or get_tree().current_scene.scene_file_path != MENU_SCENE:
		get_tree().change_scene_to_file(MENU_SCENE)
	if message != "":
		_say(message)

func _say(text: String) -> void:
	last_status = text
	status.emit(text)
