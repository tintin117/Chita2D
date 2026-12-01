@tool
extends McpTestSuite
## Extraction mode: team and winner rules, the raid layout and bot grid on generated maps, the truce, and who ends up
## with the loot. No networking: the RPC bodies are called directly on a stand-in match.

const SEEDS := [1, 2, 3, 5, 7, 42, 99, 2024, 31337, 1916583358, 2359989449]   ## the last two and 5 have one-cell necks

class FakeMatch extends Node:
	var _players := {}
	var _score := {}
	var _over := false
	var _time_left := 0.0
	func _say(_text: String, _seconds: float) -> void:
		pass

func suite_name() -> String:
	return "extraction"

func _player(team: int, id: int) -> Player:
	var p := Player.new()
	track(p)
	p.team = team
	p.peer_id = id
	p.friendly_fire = false
	return p

func _raid(players: Array) -> Extraction:
	var arena := FakeMatch.new()
	track(arena)
	var raid := Extraction.new()
	track(raid)
	raid.arena = arena
	for p: Player in players:
		arena._players[p.peer_id] = p
		raid.team_of[p.peer_id] = p.team
	return raid

func test_team_count_follows_the_lobby() -> void:
	for pair in [[1, 2], [2, 2], [4, 2], [5, 3], [6, 3], [7, 4], [8, 4]]:
		assert_eq(Extraction.team_count(pair[0]), pair[1], "%d players" % pair[0])

func test_only_extracted_loot_wins() -> void:
	var teams := {1: 0, 2: 1, 3: 2}
	assert_eq(Extraction.winner_team({1: 10, 2: 90}, {}, teams, 3), 1)
	assert_eq(Extraction.winner_team({1: 50, 2: 50}, {1: 3, 2: 1}, teams, 3), 1, "a tie goes to fewer deaths")
	assert_eq(Extraction.winner_team({1: 50, 2: 50}, {}, teams, 3), -1, "a full tie")
	assert_eq(Extraction.winner_team({}, {1: 4}, teams, 3), -1, "nobody extracted, nobody wins")

func test_a_shrine_counts_for_a_lone_team() -> void:
	assert_eq(Extraction.holding_team([]), -1)
	assert_eq(Extraction.holding_team([2, 2]), 2)
	assert_eq(Extraction.holding_team([0, 2]), -1, "contested")

func test_layout_is_the_same_on_every_peer_and_walkable() -> void:
	for s in SEEDS:
		var m := WorldMap.new()
		track(m)
		m.generate(s, false)
		m.build_grid_nav()
		var plan := Extraction.layout(m, 4, s)
		assert_eq(plan, Extraction.layout(m, 4, s), "same plan, seed %d" % s)
		assert_eq(plan.bases.size(), 4)
		assert_eq(plan.zones.size(), Extraction.ZONE_CHAMBERS.size())
		assert_true(plan.lair != Vector2.ZERO and plan.lair not in plan.zones and plan.lair not in plan.bases, "a lair of its own, seed %d" % s)
		assert_true(plan.camps.all(func(c: Dictionary) -> bool: return c.pos != plan.lair), "no camp in the lair, seed %d" % s)
		assert_eq(plan.shrines.size(), Extraction.SHRINES, "seed %d" % s)
		assert_eq(plan.relics.size(), Extraction.RELICS, "seed %d" % s)
		assert_eq(plan.camps.filter(func(c: Dictionary) -> bool: return c.bounty).size(), Extraction.BOUNTY_CAMPS)
		assert_gt(plan.bases[0].distance_to(plan.bases[1]), 5000.0, "two teams start in opposite corners, seed %d" % s)
		for i in 4:
			for j in range(i + 1, 4):
				assert_gt(plan.bases[i].distance_to(plan.bases[j]), 2000.0, "bases apart, seed %d" % s)
		var targets: Array = plan.zones + plan.shrines + plan.relics + plan.camps.map(func(c: Dictionary) -> Vector2: return c.pos) + [plan.lair]
		for base: Vector2 in plan.bases:
			assert_true(m.is_reachable(base), "base, seed %d" % s)
			for t: Vector2 in targets:
				var path := m.nav_path(base, t, false)
				assert_true(not path.is_empty() and path[path.size() - 1].distance_to(t) < 64.0, "a bot can walk there, seed %d %s" % [s, t])
		for i in 200:   # crates fall anywhere open
			assert_true(not m.nav_path(plan.bases[0], m.random_open_point(), false).is_empty(), "crate spot, seed %d" % s)

func test_fewer_teams_leave_more_camps() -> void:
	var m := WorldMap.new()
	track(m)
	m.generate(5, false)
	assert_eq(Extraction.layout(m, 2, 5).camps.size(), 7, "12 chambers - 2 zones - lair - 2 bases")
	assert_eq(Extraction.layout(m, 4, 5).camps.size(), 5)

func test_truce_stops_player_damage_only_while_it_lasts() -> void:
	var a := _player(0, 1)
	var b := _player(1, 2)
	a.init_loadout()
	b.init_loadout()
	Player.truce = true
	var hit := b.take_damage(10, Vector2.ZERO, true, a)
	var hp := b.hp
	Player.truce = false
	assert_false(hit)
	assert_eq(hp, b.max_hp)

func test_extracting_banks_the_carried_loot_once() -> void:
	var a := _player(0, 1)
	var b := _player(0, 2)
	var raid := _raid([a, b])
	raid.loot = {1: {"pos": Vector2.ZERO, "value": 30, "team": -1, "relic": false},
		2: {"pos": Vector2.ZERO, "value": 0, "team": -1, "relic": true}}
	raid._net_take(1, 1)
	raid._net_take(1, 2)
	raid._net_take(2, 1)
	assert_eq(raid.carried, {1: 30}, "a pickup is taken once")
	assert_true(raid.relics.has(1))
	raid._net_deliver(1)
	assert_eq(raid.carried[1], 30 + Extraction.RELIC_REWARD)
	assert_eq(raid.banked.get(1, 0), 0, "carried loot does not count yet")
	raid._net_extracted(1, 0)
	assert_eq(raid.banked[1], 30 + Extraction.RELIC_REWARD)
	assert_eq(raid.arena._score[1], raid.banked[1])
	assert_eq(raid.team_value(raid.banked, 0), raid.banked[1])
	assert_eq(raid.carried.get(1, 0), 0)
	assert_true(a.down and not raid.active(1), "out of the raid")
	assert_true(raid.active(2))

func test_dropping_loses_the_load() -> void:
	var a := _player(0, 1)
	var raid := _raid([a])
	raid.carried = {1: 70}
	raid.relics = {1: true}
	raid._net_dropped(1, false)
	assert_true(raid.carried.is_empty() and raid.relics.is_empty() and raid.active(1), "a gather death respawns")
	assert_eq(raid.team_value(raid.banked, 0), 0)
	raid._net_dropped(1, true)
	assert_false(raid.active(1), "an extraction death is for good")

func test_extracted_loot_outlives_a_disconnect() -> void:
	var raid := _raid([_player(1, 1)])
	raid.banked = {1: 40}
	raid.arena._players.erase(1)
	assert_eq(raid.team_value(raid.banked, 1), 40)

func test_reserved_loot_and_one_relic_each() -> void:
	var a := _player(0, 1)
	var b := _player(1, 2)
	var raid := _raid([a, b])
	var cache := {"pos": Vector2.ZERO, "value": 80, "team": 1, "relic": false}
	assert_false(raid.can_take(cache, 1))
	assert_true(raid.can_take(cache, 2))
	var relic := {"pos": Vector2.ZERO, "value": 0, "team": -1, "relic": true}
	assert_true(raid.can_take(relic, 1))
	raid.relics = {1: true}
	assert_false(raid.can_take(relic, 1))

func test_bots_leave_a_shrine_to_the_team_ahead() -> void:
	assert_true(Extraction._ahead({}, 2))
	assert_true(Extraction._ahead({1: 2.0, 2: 5.0}, 2))
	assert_false(Extraction._ahead({1: 2.0}, 2))
	assert_true(Extraction._ahead({1: 3.0, 2: 3.0}, 1) and not Extraction._ahead({1: 3.0, 2: 3.0}, 2), "a tie has one winner")

func test_the_horde_comes_when_players_gather_hit_or_stall() -> void:
	assert_false(ExtractionHorde.due(0, 4, false, 0.0))
	assert_false(ExtractionHorde.due(1, 4, false, 0.0), "one visitor is not a crowd")
	assert_true(ExtractionHorde.due(2, 4, false, 0.0))
	assert_true(ExtractionHorde.due(1, 1, false, 0.0), "the last player left is crowd enough")
	assert_false(ExtractionHorde.due(0, 0, false, 0.0))
	assert_true(ExtractionHorde.due(0, 4, true, 0.0), "poking the Behemoth calls it")
	assert_true(ExtractionHorde.due(0, 4, false, ExtractionHorde.FALLBACK))

func test_only_a_rival_earns_an_escort_bonus() -> void:
	assert_false(ExtractionHorde.escorted(0, [], {}, 100.0))
	assert_false(ExtractionHorde.escorted(0, [0], {0: 100.0}, 100.0), "a teammate is no escort")
	assert_true(ExtractionHorde.escorted(0, [0, 1], {}, 100.0))
	assert_true(ExtractionHorde.escorted(0, [], {1: 100.0 + ExtractionHorde.ESCORT_WINDOW}, 100.0), "left a moment ago")
	assert_false(ExtractionHorde.escorted(0, [], {1: 101.0 + ExtractionHorde.ESCORT_WINDOW}, 100.0), "left long ago")

func test_the_bonus_pays_both_rivals_but_only_for_loot() -> void:
	var a := _player(0, 1)
	var b := _player(1, 2)
	var raid := _raid([a, b])
	raid.zones = [Vector2.ZERO] as Array[Vector2]
	var horde := raid.horde
	horde.raid = raid
	raid.arena._time_left = 100.0
	assert_eq(horde.leave(a, 40), ExtractionHorde.ESCORT_BONUS, "a rival stands in the zone")
	raid._net_extracted(1, ExtractionHorde.ESCORT_BONUS)
	assert_eq(raid.banked[1], ExtractionHorde.ESCORT_BONUS, "the bonus is banked")
	assert_eq(horde.leave(b, 40), ExtractionHorde.ESCORT_BONUS, "the rival who just left counts too")
	assert_eq(horde.leave(b, 0), 0, "nothing carried, nothing paid")

func test_the_behemoth_hoard_is_worth_more_than_any_quest() -> void:
	var hoard := ExtractionHorde.DROP_PIECES * ExtractionHorde.DROP_VALUE
	assert_gt(hoard, 3 * maxi(Extraction.CAMP_REWARD, maxi(Extraction.HOLD_REWARD, Extraction.RELIC_REWARD)))

func test_bots_leave_when_rich_hurt_or_late() -> void:
	assert_true(Extraction.wants_hoard(0, 1.0, Extraction.EXTRACT_TIME))
	assert_false(Extraction.wants_hoard(Extraction.BOT_GREED, 1.0, Extraction.EXTRACT_TIME))
	assert_false(Extraction.wants_hoard(0, Extraction.BOT_LOW_HP - 0.05, Extraction.EXTRACT_TIME))
	assert_false(Extraction.wants_hoard(0, 1.0, Extraction.BOT_LEAVE_BY))
	assert_false(Extraction.wants_hoard(0, 1.0, Extraction.EXTRACT_TIME, true), "nobody takes on the horde alone")

func test_bots_work_the_behemoth_together_then_fight_for_it() -> void:
	assert_eq(ExtractionBot.rival_reach(false, 1.0, false), 0.0, "a healthy Behemoth: leave rivals be")
	assert_eq(ExtractionBot.rival_reach(false, 1.0, true), ExtractionBot.FIGHT_RANGE, "unless they hit first")
	assert_eq(ExtractionBot.rival_reach(false, ExtractionBot.GRAB_AT - 0.05, false), ExtractionBot.FIGHT_RANGE)
	assert_eq(ExtractionBot.rival_reach(false, 0.0, false), ExtractionBot.FIGHT_RANGE, "the hoard is up for grabs")
	assert_eq(ExtractionBot.rival_reach(true, 1.0, true), ExtractionBot.SELF_DEFENCE, "leaving: only self-defence")

func test_zones_stay_shut_until_the_horde_is_on_its_way() -> void:
	var raid := _raid([_player(0, 1)])
	raid.horde.raid = raid
	raid.phase = Extraction.Phase.EXTRACT
	raid.zones = [Vector2.ZERO] as Array[Vector2]
	raid.horde.loose = true
	raid._count_bars(1.0)
	assert_true(raid.progress.is_empty() and not raid.zones_open())
	raid.horde._net_open()
	raid._count_bars(1.0)
	assert_eq(raid.progress.get(1, 0.0), 1.0)

func test_creep_kills_have_their_own_line() -> void:
	var line: String = load("res://scenes/pvp_match.gd").kill_line("creep", "", "Bo", 0)
	assert_true("Bo" in line and line.begins_with("Bo"))

func test_mode_row_is_complete() -> void:
	assert_true(GameMode.is_extraction(GameMode.EXTRACTION))
	var base := GameMode.cfg(GameMode.CLASSIC)
	for key in ["name", "blurb", "hero_pick", "hero", "max_pickups", "events"]:
		assert_true(GameMode.cfg(GameMode.EXTRACTION).has(key) and base.has(key), key)
