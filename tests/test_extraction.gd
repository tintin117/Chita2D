@tool
extends McpTestSuite
## Extraction: the camp's rules (farm, meals, buildings, gear, skills, dusk and dawn), the day camp and night layouts on
## real maps, packs, the gate, reviving and the threat bar. No networking: RPC bodies are called directly on a stand-in
## match.

const SEEDS := [1, 2, 3, 5, 7, 42, 99, 2024, 31337, 1916583358, 2359989449]   ## the last two and 5 have one-cell necks

class FakeMatch extends Node:
	var _players := {}
	var _over := false
	var _time_left := 0.0
	func _say(_text: String, _seconds: float) -> void:
		pass

func suite_name() -> String:
	return "extraction"

func _player(id: int) -> Player:
	var p := Player.new()
	track(p)
	p.team = 1
	p.peer_id = id
	p.friendly_fire = false
	return p

## A night on day 1 with the gate at the origin, already unsealed.
func _raid(players: Array) -> Extraction:
	var arena := FakeMatch.new()
	track(arena)
	var raid := Extraction.new()
	track(raid)
	raid.arena = arena
	raid.horde.raid = raid
	raid.camp = ExtractionRules.fresh(players.size())
	raid.camp.phase = "night"
	raid.phase = Extraction.Phase.RAID
	arena._time_left = Extraction.NIGHT_TIME - Extraction.GATE_SEALED
	for p: Player in players:
		arena._players[p.peer_id] = p
	return raid

func _rich(mouths := 2) -> Dictionary:
	var camp := ExtractionRules.fresh(mouths)
	for kind: String in ExtractionRules.KINDS:
		camp.stock[kind] = 500
	return camp

# --- the camp's rules ----------------------------------------------------------------------------------------------

func test_a_new_camp_can_feed_its_first_night_and_plant() -> void:
	for mouths in [1, 2, 4, 8]:
		var camp := ExtractionRules.fresh(mouths)
		assert_eq(ExtractionRules.total(camp.pantry), mouths, "a stew each")
		assert_eq(camp.plots.size(), mini(mouths + 2, ExtractionRules.MAX_PLOTS))
		assert_gt(camp.stock.seed, camp.plots.size() - 1, "seed for every plot")
		assert_eq(ExtractionRules.refusal(camp, ["build", "farm"]), "", "something to build on day 1, %d mouths" % mouths)

func test_a_crop_grows_only_when_watered() -> void:
	var camp := ExtractionRules.fresh(2)
	var seeds: int = camp.stock.seed
	assert_true(ExtractionRules.apply(camp, ["plant", 0, "pumpkin"]))
	assert_eq(camp.stock.seed, seeds - 1)
	assert_false(ExtractionRules.apply(camp, ["plant", 0, "carrot"]), "taken")
	var night := ExtractionRules.dawn(camp, {})
	assert_eq(night.plots[0].age, 0, "dry: no growth")
	assert_eq(night.report.dry, 1)
	for day in 2:
		assert_false(ExtractionRules.ripe(night.plots[0]))
		assert_true(ExtractionRules.apply(night, ["water", 0]))
		assert_false(ExtractionRules.apply(night, ["water", 0]), "once a day")
		night = ExtractionRules.dawn(night, {})
	assert_true(ExtractionRules.ripe(night.plots[0]))
	assert_eq(night.report.ripe, 1)
	assert_ne(ExtractionRules.refusal(night, ["water", 0]), "", "a ripe crop is harvested, not watered")
	var veg: int = night.stock.veg
	assert_true(ExtractionRules.apply(night, ["harvest", 0]))
	assert_eq(night.stock.veg, veg + ExtractionRules.CROPS.pumpkin.amount)
	assert_eq(night.stock.seed, seeds, "the seed comes back")
	assert_eq(night.plots[0].crop, "")

func test_cooking_and_eating() -> void:
	var camp := ExtractionRules.fresh(2)
	assert_ne(ExtractionRules.refusal(camp, ["cook", "stew"]), "", "no vegetables yet")
	camp.stock.veg = 3
	assert_true(ExtractionRules.apply(camp, ["cook", "stew"]))
	assert_eq(camp.pantry.stew, 3)
	assert_eq(camp.stock.veg, 0)
	camp = _rich()
	assert_eq(ExtractionRules.refusal(camp, ["cook", "feast"]), "Needs Kitchen 3")
	assert_true(ExtractionRules.apply(camp, ["cook", "roast"]))
	assert_true(ExtractionRules.apply(camp, ["eat", 1, "roast"]))
	assert_eq(camp.pantry.roast, 0)
	assert_eq(ExtractionRules.refusal(camp, ["eat", 1, "stew"]), "Already ate today")
	assert_eq(ExtractionRules.bonus_mods(camp, 1, 100).damage, 0.15)
	assert_false(ExtractionRules.bonus_mods(camp, 2, 100).has("damage"), "only who ate it")

func test_dusk_feeds_everyone_it_can() -> void:
	var camp := ExtractionRules.fresh(3)
	camp.pantry = {"roast": 1, "stew": 1}
	camp.stock.veg = 2
	camp.stock.meat = 1
	var night := ExtractionRules.dusk(camp, [1, 2, 3])
	assert_eq(night.members[1].meal, "stew", "plainest first")
	assert_eq(night.members[2].meal, "roast")
	assert_eq(night.members[3].meal, "raw")
	assert_eq(night.stock.veg + night.stock.meat, 0)
	assert_eq(night.hungry, 0)
	assert_eq(night.phase, "night")
	assert_eq(camp.pantry.stew, 1, "the day's camp is untouched")

func test_two_hungry_nights_end_the_run() -> void:
	var camp := ExtractionRules.fresh(2)
	camp.pantry = {}
	var night := ExtractionRules.dusk(camp, [1, 2])
	assert_eq(night.report.hungry, [1, 2])
	assert_eq(ExtractionRules.bonus_mods(night, 1, 100).max_hp, -int(100 * ExtractionRules.HUNGRY_HP), "weaker tonight")
	var morning := ExtractionRules.dawn(night, {})
	assert_false(morning.over, "one bad night is survived")
	assert_eq(morning.day, 2)
	assert_eq(ExtractionRules.bonus_mods(morning, 1, 100).max_hp, 0, "the penalty ends with the night")
	var fed: Dictionary = morning.duplicate(true)
	fed.pantry = {"stew": 2}
	assert_eq(ExtractionRules.dusk(fed, [1, 2]).hungry, 0, "a meal resets the count")
	var last := ExtractionRules.dawn(ExtractionRules.dusk(morning, [1, 2]), {"veg": 99})
	assert_true(last.over)
	assert_eq(last.day, 2, "the day it ended on")
	assert_ne(ExtractionRules.refusal(last, ["build", "farm"]), "", "nothing more to do")

func test_dawn_banks_the_haul_and_clears_meals() -> void:
	var camp := ExtractionRules.fresh(2)
	var night := ExtractionRules.dusk(camp, [1, 2])
	var wood: int = night.stock.wood
	var morning := ExtractionRules.dawn(night, {"wood": 7, "iron": 2})
	assert_eq(morning.stock.wood, wood + 7)
	assert_eq(morning.stock.iron, 2)
	assert_eq(morning.phase, "day")
	assert_eq(morning.members[1].meal, "")

func test_buildings_cost_stock_and_pay_off() -> void:
	var camp := ExtractionRules.fresh(2)
	assert_eq(ExtractionRules.refusal(camp, ["build", "forge"]), "Need 2 more stone")
	camp = _rich()
	var plots: int = camp.plots.size()
	assert_true(ExtractionRules.apply(camp, ["build", "farm"]))
	assert_eq(camp.plots.size(), plots + 2)
	var price := ExtractionRules.build_cost(camp, "store")
	assert_true(ExtractionRules.apply(camp, ["build", "store"]))
	assert_eq(camp.stock.wood, 500 - 6 - price.wood)
	assert_eq(ExtractionRules.capacity(camp), ExtractionRules.CARRY + ExtractionRules.PACK_BONUS)
	assert_gt(ExtractionRules.build_cost(camp, "store").wood, price.wood, "each level costs more")
	while ExtractionRules.apply(camp, ["build", "store"]):
		pass
	assert_eq(ExtractionRules.level(camp, "store"), ExtractionRules.MAX_LEVEL)
	assert_true(Extraction.threat_rate(1, 1) < Extraction.threat_rate(1, 0), "ward stones slow the Demon")
	assert_gt(Extraction.gate_rate(1, 2), Extraction.gate_rate(1), "the watchtower speeds the gate")
	assert_gt(Extraction.threat_rate(5, 0), Extraction.threat_rate(1, 0), "it wakes sooner on later days")

func test_the_forge_and_shrine_gate_gear_and_ranks() -> void:
	var camp := _rich()
	assert_eq(ExtractionRules.refusal(camp, ["forge", 1, "weapon"]), "Needs Forge 1")
	assert_eq(ExtractionRules.refusal(camp, ["train", 1, ExtractionRules.SKILL_BASIC]), "Needs Shrine 1")
	ExtractionRules.apply(camp, ["build", "forge"])
	ExtractionRules.apply(camp, ["build", "shrine"])
	assert_true(ExtractionRules.apply(camp, ["forge", 1, "weapon"]))
	assert_eq(camp.members[1].gear.weapon, 1)
	assert_eq(ExtractionRules.refusal(camp, ["forge", 1, "weapon"]), "Needs Forge 2")
	assert_true(ExtractionRules.apply(camp, ["train", 1, ExtractionRules.SKILL_BASIC]))
	assert_eq(camp.members[1].ranks, [2, 1])
	assert_eq(ExtractionRules.refusal(camp, ["train", 1, ExtractionRules.SKILL_BASIC]), "Needs Shrine 2")
	assert_true(ExtractionRules.apply(camp, ["train", 1, ExtractionRules.SKILL_FOCUS]))
	for i in 5:
		ExtractionRules.apply(camp, ["build", "forge"])
		ExtractionRules.apply(camp, ["forge", 1, "weapon"])
		ExtractionRules.apply(camp, ["build", "shrine"])
		ExtractionRules.apply(camp, ["train", 1, ExtractionRules.SKILL_RMB])
	assert_eq(camp.members[1].gear.weapon, ExtractionRules.MAX_LEVEL)
	assert_eq(camp.members[1].ranks[1], ExtractionRules.MAX_LEVEL + 1)
	for slot: String in Item.SLOTS:
		for tier in range(1, ExtractionRules.MAX_LEVEL + 1):
			assert_true(ExtractionRules.gear_item(slot, tier) != null, "%s %d" % [slot, tier])

func test_nonsense_from_another_peer_is_refused() -> void:
	var camp := _rich()
	var before: Dictionary = camp.duplicate(true)
	for action: Array in [[], [7], ["fly"], ["build"], ["build", 3], ["build", "castle"], ["plant", -1, "carrot"],
			["plant", 999, "carrot"], ["plant", 0, "gold"], ["water", "0"], ["harvest", 0], ["cook", "cake"],
			["eat", 1, "cake"], ["forge", 1, "boots"], ["train", 1, 9], ["train", 1, -1], ["build", "farm", "farm"]]:
		assert_false(ExtractionRules.apply(camp, action), str(action))
	assert_eq(camp.stock, before.stock)
	assert_eq(camp.plots, before.plots)

func test_upgrades_reach_the_player() -> void:
	var p := _player(1)
	var raid := _raid([p])
	p.init_loadout()
	var plain_hp := p.max_hp
	var plain_hit: int = p.spells[0].damage
	var record := ExtractionRules.member(raid.camp, 1)
	record.gear.armor = 1
	record.gear.weapon = 3
	record.ranks = [3, 2]
	record.meal = "pie"
	raid.camp.levels.house = 2
	raid.equip(p)
	var expected: int = plain_hp + 20 + ExtractionRules.HOUSE_HP * 2 + ExtractionRules.RECIPES.pie.mods.max_hp
	assert_eq(p.max_hp, expected)
	assert_eq(p.hp, expected)
	assert_eq(p.prog.ranks, [3, 2] as Array[int])
	assert_gt(p.spells[0].damage, plain_hit)
	raid.equip(p)
	assert_eq(p.max_hp, expected, "equipping twice does not stack")

# --- the day camp --------------------------------------------------------------------------------------------------

func test_the_camp_is_walkable_and_every_spot_is_reachable() -> void:
	var day := ExtractionDay.new()
	track(day)
	var m := WorldMap.new()
	track(m)
	day.camp = ExtractionRules.fresh(8)
	day.lay_out(m, false)
	var spots: Array[Vector2] = [day.portal_at()]
	for i in ExtractionRules.MAX_PLOTS:
		spots.append(day.plot_at(i))
		assert_eq(day.plot_near(day.plot_at(i)), i if i < day.camp.plots.size() else -1, "plot %d" % i)
		assert_eq(day.station_near(day.plot_at(i)) if i < 4 else "", "", "plot %d is not inside a building's reach" % i)
	for id: String in ExtractionDay.STATIONS:
		var door := day.station_at(id) + Vector2(0, ExtractionDay.STATIONS[id].solid + 40.0)
		assert_eq(day.station_near(door), id, "standing at the %s" % id)
		spots.append(door)
		assert_true(ExtractionRules.BUILDINGS.has(id), id)
	for id: String in ExtractionRules.BUILDINGS:
		assert_true(ExtractionDay.STATIONS.has(id), "%s has a place" % id)
	for spot in spots:
		assert_true(m.is_reachable(spot), "reachable %s" % (spot - day.origin))
		var path := m.nav_path(day.origin + Vector2(0, 110), spot, false)
		assert_true(not path.is_empty() and path[path.size() - 1].distance_to(spot) < 50.0, "a bot can walk to %s" % (spot - day.origin))

func test_the_work_on_a_plot_follows_its_state() -> void:
	var day := ExtractionDay.new()
	track(day)
	day.camp = ExtractionRules.fresh(2)
	assert_eq(day.plot_job(0, "carrot"), ["plant", 0, "carrot"])
	ExtractionRules.apply(day.camp, ["plant", 0, "carrot"])
	assert_eq(day.plot_job(0, "carrot"), ["water", 0])
	ExtractionRules.apply(day.camp, ["water", 0])
	assert_eq(day.plot_job(0, "carrot"), [])
	day.camp = ExtractionRules.dawn(day.camp, {})
	assert_eq(day.plot_job(0, "carrot"), ["harvest", 0])

# --- the night ------------------------------------------------------------------------------------------------------

func test_layout_is_the_same_on_every_peer_and_walkable() -> void:
	for s in SEEDS:
		var m := WorldMap.new()
		track(m)
		m.generate(s, false)
		m.build_grid_nav()
		var plan := Extraction.layout(m, s)
		assert_eq(plan, Extraction.layout(m, s), "same plan, seed %d" % s)
		assert_gt(plan.gate.distance_to(plan.lair), 5000.0, "the Demon sleeps far from the gate, seed %d" % s)
		for kind: String in ExtractionRules.KINDS:
			if kind != "meat":
				assert_true(plan.nodes.any(func(n: Dictionary) -> bool: return n.kind == kind), "%s somewhere, seed %d" % [kind, s])
		for kind: String in ["wood", "stone", "veg", "seed"]:
			assert_true(plan.nodes.any(func(n: Dictionary) -> bool: return n.kind == kind and n.left == Extraction.NEAR_AMOUNT), "%s near, seed %d" % [kind, s])
		for kind: String in ["iron", "herb"]:
			assert_false(plan.nodes.any(func(n: Dictionary) -> bool: return n.kind == kind and n.left == Extraction.NEAR_AMOUNT), "%s only far, seed %d" % [kind, s])
		assert_true(m.is_reachable(plan.gate), "gate, seed %d" % s)
		var targets: Array = [plan.lair] + plan.nodes.map(func(n: Dictionary) -> Vector2: return n.pos) \
			+ plan.camps.map(func(c: Dictionary) -> Vector2: return c.pos)
		for t: Vector2 in targets:
			var path := m.nav_path(plan.gate, t, false)
			assert_true(not path.is_empty() and path[path.size() - 1].distance_to(t) < Extraction.GATHER_RADIUS, "a bot can walk there, seed %d %s" % [s, t])

func test_standing_by_a_node_gathers_until_the_pack_is_full() -> void:
	var raid := _raid([_player(1)])
	raid.nodes = [{"pos": Vector2(2000, 0), "kind": "wood", "left": 20}] as Array[Dictionary]
	raid._count_bars(1.0)
	assert_true(raid.gathering.is_empty(), "too far")
	raid.arena._players[1].position = Vector2(2000, 0)
	raid._count_bars(1.0)
	assert_eq(raid.gathering[1], {"node": 0, "t": 1.0})
	for i in 20:
		raid._net_gather(0, 1)
		if raid.room(1) <= 0:
			break
	assert_eq(raid.carried[1], {"wood": ExtractionRules.CARRY})
	assert_eq(raid.nodes[0].left, 20 - ExtractionRules.CARRY)
	raid._count_bars(1.0)
	assert_true(raid.gathering.is_empty(), "no room left")

func test_a_pile_is_taken_only_as_far_as_the_pack_holds() -> void:
	var raid := _raid([_player(1)])
	raid.carried = {1: {"veg": ExtractionRules.CARRY - 3}}
	raid._net_loot(1, Vector2.ZERO, "stone", 5)
	raid._net_take(1, 1)
	assert_eq(raid.carried[1].stone, 3)
	assert_eq(raid.loot[1].amount, 2, "the rest stays on the ground")
	raid._net_take(1, 1)
	assert_eq(raid.loot[1].amount, 2)
	raid._net_dropped(1)
	assert_eq(raid.room(1), raid.capacity(), "a fall empties the pack")

func test_the_gate_charges_faster_together_and_banks_the_packs() -> void:
	assert_eq(Extraction.gate_rate(0), 0.0)
	assert_gt(Extraction.gate_rate(2), Extraction.gate_rate(1))
	var a := _player(1)
	var b := _player(2)
	var c := _player(3)
	c.position = Vector2(3000, 0)
	var raid := _raid([a, b, c])
	raid.arena._time_left = Extraction.NIGHT_TIME
	raid._count_bars(1.0)
	assert_eq(raid.charge, 0.0, "sealed on arrival")
	raid.arena._time_left = Extraction.NIGHT_TIME - Extraction.GATE_SEALED
	raid._count_bars(1.0)
	assert_eq(raid.charge, Extraction.gate_rate(2))
	raid.carried = {1: {"veg": 4}, 2: {"veg": 1, "wood": 2}, 3: {"stone": 6}}
	raid._net_extracted(PackedInt32Array([1, 2]))
	assert_eq(raid.haul, {"veg": 5, "wood": 2})
	assert_eq(raid.charge, 0.0)
	assert_true(raid.out.has(1) and raid.out.has(2) and raid.active(3), "the one outside is still out there")
	assert_eq(raid.carried, {3: {"stone": 6}})

func test_a_teammate_standing_by_pulls_the_fallen_up() -> void:
	var a := _player(1)
	var b := _player(2)
	b.down = true
	b.position = Vector2(2000, 0)
	var raid := _raid([a, b])
	raid._count_bars(1.0)
	assert_true(raid.reviving.is_empty(), "nobody near")
	a.position = Vector2(2000, 50)
	raid._count_bars(1.0)
	assert_eq(raid.reviving, {2: 1.0})
	a.down = true
	raid._count_bars(1.0)
	assert_true(raid.reviving.is_empty(), "the fallen cannot help each other")

func test_the_threat_bar_wakes_the_demon_and_waves_grow() -> void:
	var raid := _raid([_player(1)])
	raid.add_threat(Extraction.THREAT_MAX * 2.0)
	assert_eq(raid.threat, Extraction.THREAT_MAX)
	assert_gt(ExtractionHorde.wave_size(4, 1), ExtractionHorde.wave_size(1, 1))
	assert_gt(ExtractionHorde.wave_size(2, 9), ExtractionHorde.wave_size(2, 1))
	assert_eq(ExtractionHorde.wave_size(8, 99), ExtractionHorde.MAX_ALIVE)

func test_truce_stops_player_damage() -> void:
	var a := _player(1)
	var b := _player(2)
	a.init_loadout()
	b.init_loadout()
	Player.truce = true
	var hit := b.take_damage(10, Vector2.ZERO, true, a)
	var hp := b.hp
	Player.truce = false
	assert_false(hit)
	assert_eq(hp, b.max_hp)

func test_creep_kills_have_their_own_line() -> void:
	var line: String = load("res://scenes/pvp_match.gd").kill_line("creep", "", "Bo", 0)
	assert_true("Bo" in line and line.begins_with("Bo"))

func test_mode_row_is_complete() -> void:
	assert_true(GameMode.is_extraction(GameMode.EXTRACTION))
	var base := GameMode.cfg(GameMode.CLASSIC)
	for key in ["name", "blurb", "hero_pick", "hero", "max_pickups", "events"]:
		assert_true(GameMode.cfg(GameMode.EXTRACTION).has(key) and base.has(key), key)
