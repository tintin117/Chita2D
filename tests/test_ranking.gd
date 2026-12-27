@tool
extends McpTestSuite
## The kill leaderboard on Steam and quick match, against a stand-in for Steam (no network).

const NetScript := preload("res://scripts/net/net.gd")

class FakeSteam extends RefCounted:
	signal leaderboard_find_result(handle: int, found: int)
	signal leaderboard_scores_downloaded(message: String, handle: int, entries: Array)
	signal leaderboard_score_uploaded(success: bool, handle: int, score: Dictionary)
	signal persona_state_change(id: int, flags: int)
	var exists := true
	var saved := {}            ## my entry on the board, empty: none
	var posted: Array = []     ## every total sent
	var accept := true
	var calls: Array = []
	var name_of := {}

	func getSteamID() -> int: return 7
	func getFriendPersonaName(id: int) -> String: return name_of.get(id, "")
	func findLeaderboard(_n: String) -> void:
		calls.append("find")
		leaderboard_find_result.emit(55 if exists else 0, int(exists))
	func findOrCreateLeaderboard(_n: String, _s: int, _d: int) -> void:
		calls.append("create")
		exists = true
		leaderboard_find_result.emit(55, 1)
	func downloadLeaderboardEntriesForUsers(_ids: Array, h: int) -> void:
		leaderboard_scores_downloaded.emit("", h, [saved] if not saved.is_empty() else [])
	func downloadLeaderboardEntries(_a: int, _b: int, _t: int, h: int) -> void:
		var list := [{"steam_id": 9, "global_rank": 1, "score": 300}]
		if not saved.is_empty():
			list.append(saved)
		leaderboard_scores_downloaded.emit("", h, list)
	func uploadLeaderboardScore(score: int, _keep_best: bool, _details: PackedInt32Array, h: int) -> void:
		if accept:
			posted.append(score)
			saved = {"steam_id": 7, "global_rank": 2, "score": score}
		leaderboard_score_uploaded.emit(accept, h, {"global_rank_new": 2 if accept else 0})
	func requestLobbyList() -> void: calls.append("list")
	func addRequestLobbyListStringFilter(_a: String, _b: String, _c: int) -> void: pass
	func addRequestLobbyListDistanceFilter(_a: int) -> void: pass
	func addRequestLobbyListResultCountFilter(_a: int) -> void: pass
	func getLobbyData(_id: int, _k: String) -> String: return "x"
	func getNumLobbyMembers(id: int) -> int: return id % 10
	func getLobbyOwner(_id: int) -> int: return 1
	func joinLobby(id: int) -> void: calls.append("join %d" % id)
	func createLobby(_t: int, _n: int) -> void: calls.append("host")

func suite_name() -> String:
	return "ranking"

func test_saved_total_is_kept() -> void:
	var s := FakeSteam.new()
	s.saved = {"steam_id": 7, "global_rank": 3, "score": 80}
	var r := Ranking.new()
	r.add_kills(4)   # the match ended before Steam answered
	assert_true(s.posted.is_empty())
	r.setup(s)
	assert_eq(s.posted, [84], "added to the saved total, not written over it")
	r.add_kills(2)
	assert_eq(s.posted, [84, 86])
	r.add_kills(0)
	assert_eq(s.posted.size(), 2, "no kills, nothing to send")
	assert_eq(r.kills, 86)
	assert_eq(r.rank, 2)

func test_only_a_kill_creates_the_board() -> void:
	var s := FakeSteam.new()
	s.exists = false
	var r := Ranking.new()
	r.setup(s)
	r.refresh()
	assert_eq(s.calls, ["find", "find"], "looking does not create it")
	assert_true(r.loaded and r.top.is_empty())
	r.add_kills(3)
	assert_eq(s.posted, [3])
	assert_eq(r.top.size(), 2)
	assert_true(r.top[1].me and not r.top[0].me)

func test_refused_upload_is_sent_again() -> void:
	var s := FakeSteam.new()
	var r := Ranking.new()
	r.setup(s)
	s.accept = false
	r.add_kills(3)
	assert_true(s.posted.is_empty())
	s.accept = true
	r.refresh()
	assert_eq(s.posted, [3], "once, with nothing lost or doubled")
	r.refresh()
	assert_eq(s.posted.size(), 1)

func test_late_names() -> void:
	var s := FakeSteam.new()
	var r := Ranking.new()
	r.setup(s)
	assert_eq(r.top[0].name, "")
	s.name_of[9] = "Mai"
	s.persona_state_change.emit(9, 1)
	assert_eq(r.top[0].name, "Mai")

func test_best_lobby() -> void:
	var list := [{"id": 1, "members": 2}, {"id": 2, "members": 5}, {"id": 3, "members": 5}, {"id": 4, "members": NetScript.MAX_PLAYERS}]
	assert_eq(NetScript.best_lobby(list), 2, "the fullest with a free seat; the first of equals")
	assert_eq(NetScript.best_lobby(list, {2: true}), 3)
	assert_eq(NetScript.best_lobby([]), 0)

func _searching() -> Array:
	var s := FakeSteam.new()
	var net: Node = NetScript.new()
	net._steam = s
	net._steam_ready = true
	net.quick_match()
	return [net, s]

func test_quick_match_tries_each_then_hosts() -> void:
	var made := _searching()
	var net: Node = made[0]
	var s: FakeSteam = made[1]
	net._on_lobby_match_list([12, 25])   # 2 and 5 players
	net._on_lobby_joined(25, 0, false, 4)   # full by now
	net._on_lobby_joined(12, 0, false, 2)
	assert_eq(s.calls, ["list", "join 25", "join 12", "host"])
	net.free()

func test_quick_match_can_be_cancelled() -> void:
	var made := _searching()
	var net: Node = made[0]
	net.cancel_quick()
	net._on_lobby_match_list([12])
	assert_eq(made[1].calls, ["list"], "Back stops the search")
	net.free()
