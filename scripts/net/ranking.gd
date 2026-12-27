class_name Ranking extends RefCounted
## The leaderboard: who has the most kills in online matches, all time. The total is the player's score on a Steam
## leaderboard and Steam is the only place it is stored. Net owns the one instance (Net.ranking); practice against bots
## and co-op do not count.
## ponytail: each game posts its own player's kills, so a modified game can cheat. Closing that needs a server that
## writes the scores (a "trusted" Steam leaderboard).

signal updated   ## `top`, `kills` and `rank` were read from Steam (or there is no board yet)
signal named     ## Steam sent player names it was still loading

const BOARD := "chita_kills"
const TOP := 100             ## places shown
const SORT_DESCENDING := 2   ## Steam ELeaderboardSortMethod
const DISPLAY_NUMERIC := 1   ## Steam ELeaderboardDisplayType
const GLOBAL := 0            ## Steam ELeaderboardDataRequest

var kills := 0                    ## my total
var rank := 0                     ## my place, 0 = none yet
var top: Array[Dictionary] = []   ## best first: {id, name, me, rank, kills}
var loaded := false               ## `top` is what Steam has (empty: nobody is on the board yet)

var _steam: Object
var _me := 0
var _board := 0          ## the leaderboard's handle, 0 until Steam finds it
var _merged := false     ## my saved total has been read and added. Until then nothing is posted
var _unsent := false     ## `kills` is newer than Steam's entry
var _asking_top := false ## which of the two entry requests is running (Steam answers both with the same signal)

func setup(steam: Object) -> void:
	_steam = steam
	_me = steam.getSteamID()
	steam.leaderboard_find_result.connect(_on_found)
	steam.leaderboard_scores_downloaded.connect(_on_entries)
	steam.leaderboard_score_uploaded.connect(_on_uploaded)
	steam.persona_state_change.connect(_on_persona)
	refresh()

## My kills in one match.
func add_kills(n: int) -> void:
	if n <= 0:
		return
	kills += n
	_unsent = true
	refresh()

## One chain, each step started by the answer to the last: find the board, read my entry, post mine if it is newer, read
## the top. Only a kill creates the board; looking at it does not. A step that gets no answer ends the chain and the next
## refresh starts it again.
func refresh() -> void:
	if _steam == null:
		return
	if _board != 0:
		_ask_mine()
	elif _unsent:
		_steam.findOrCreateLeaderboard(BOARD, SORT_DESCENDING, DISPLAY_NUMERIC)
	else:
		_steam.findLeaderboard(BOARD)

func _ask_mine() -> void:
	_asking_top = false
	_steam.downloadLeaderboardEntriesForUsers([_me], _board)

func _ask_top() -> void:
	_asking_top = true
	_steam.downloadLeaderboardEntries(1, TOP, GLOBAL, _board)

func _on_found(handle: int, found: int) -> void:
	if found:
		_board = handle
		_ask_mine()
		return
	if _unsent:
		push_warning("Steam did not create the leaderboard '%s': the kills were not saved" % BOARD)
	loaded = true
	updated.emit()

func _on_entries(_message: String, _handle: int, entries: Array) -> void:
	if _asking_top:
		top.assign(entries.map(_row))
		loaded = true
		updated.emit()
		return
	if not entries.is_empty():
		rank = entries[0].global_rank
		if not _merged:   # added, not copied: a match may have ended before Steam answered
			kills += entries[0].score
	_merged = true
	if _unsent:
		_steam.uploadLeaderboardScore(kills, true, PackedInt32Array(), _board)   # true: Steam keeps the higher total
	else:
		_ask_top()

func _on_uploaded(success: bool, _handle: int, score: Dictionary) -> void:
	if success:
		_unsent = false
		rank = score.global_rank_new
	else:
		push_warning("Steam did not take the new total; it is sent again with the next refresh")
	_ask_top()

func _row(e: Dictionary) -> Dictionary:
	return {"id": e.steam_id, "name": _steam.getFriendPersonaName(e.steam_id), "me": e.steam_id == _me,
		"rank": e.global_rank, "kills": e.score}

## Names of strangers arrive later than the entries ("" until then).
func _on_persona(id: int, _flags: int) -> void:
	for r in top:
		if r.id == id and r.name == "":
			r.name = _steam.getFriendPersonaName(id)
			named.emit()
