@tool
extends McpTestSuite
## Friendslop: mode config, the Bonker, weapon pickups by tier, catch-up and weapon expiry (no networking).

const PvpMatch := preload("res://scenes/pvp_match.gd")

func suite_name() -> String:
	return "friendslop"

func test_mode_config() -> void:
	assert_true(GameMode.valid("classic") and GameMode.valid("friendslop"))
	assert_false(GameMode.valid("nope"))
	assert_eq(GameMode.cfg("nope").name, "Classic", "unknown modes fall back to Classic")
	assert_eq(GameMode.next("classic"), "crown")
	assert_eq(GameMode.next("crown"), "friendslop")
	assert_eq(GameMode.next("friendslop"), "fs_race")
	assert_eq(GameMode.next("fs_hill"), "rounds")
	assert_true(GameMode.is_friendslop("fs_gold") and GameMode.minigame("fs_gold") == "gold")
	assert_eq(GameMode.minigame("friendslop"), "")
	assert_eq(GameMode.next("rounds"), "extraction")
	assert_eq(GameMode.next("extraction"), "classic")
	assert_true(GameMode.is_crown("crown"))
	assert_false(GameMode.is_crown("classic") or GameMode.is_crown("friendslop"))
	var c := GameMode.cfg("classic")
	var f := GameMode.cfg("friendslop")
	assert_true(c.hero_pick and not f.hero_pick, "Friendslop skips the hero pick")
	assert_eq(f.hero, "bonker")
	assert_true(f.pickup_every < c.pickup_every, "drops come faster")
	assert_gt(f.max_pickups, c.max_pickups, "more drops at once")
	assert_true(f.spawn_clear < c.spawn_clear, "drops spread beyond the centre")
	assert_eq(c.pickup_every, PvpMatch.PICKUP_EVERY, "Classic's numbers match the match constants")
	assert_eq(c.max_pickups, PvpMatch.MAX_PICKUPS)
	assert_eq(f.drop_after_deaths, 0, "Friendslop drops from the first second")
	assert_true(f.channel.is_empty() and f.pickup_life == 0.0, "Friendslop: walk over it, it never despawns")
	assert_false(f.events, "Friendslop has its slot machine, no match event")
	assert_eq(c.kill_limit, Net.DEFAULT_SETTINGS.kill_limit, "Classic's limit matches the lobby default")

func test_bonker_is_modest_and_hidden_from_the_pick() -> void:
	var b := Hero.by_id("bonker")
	assert_eq(b.id, "bonker")
	assert_eq(b.attack_type, "melee")
	for h in Hero.all():
		assert_ne(h.id, "bonker", "never offered on the pick screen")
		assert_true(b.basic_damage <= Hero.by_id("knight").basic_damage, "bonker's basic is no stronger than the knight's")
		assert_true(b.max_hp <= Hero.by_id("knight").max_hp, "nor tankier")
	var kit := b.make_kit()
	assert_eq(kit.size(), 2)
	assert_true(kit[0] is HeroBasic and kit[1] is Hook)
	assert_true(kit[1].damage < 8, "the hook is for catching, not damage")

func test_weapon_tables_agree() -> void:
	var ids := FsWeapon.ids()
	assert_eq(ids.size(), PvpPickup.FS_WEAPONS.size())
	for id: String in ids:
		assert_true(id in PvpPickup.FS_WEAPONS, id)
		for dict in [PvpPickup.COLORS, PvpPickup.LABELS, PvpPickup.ICONS, PvpPickup.KIND_TIER, PvpPickup.FS_WEIGHTS]:
			assert_true(dict.has(id), "%s present in pickup tables" % id)
		var w := FsWeapon.make(id)
		assert_eq(w.slot, 0, "%s goes on LMB: RMB is always the Hook" % id)
		assert_gt(w.uses, 0)
		assert_true(w.time >= 10.0 and w.time <= 15.0, "%s lasts ~10-15 s" % id)
	assert_true(ids.size() >= 6 and ids.size() <= 9)

func test_tier_strength_ordering() -> void:
	var by_tier := [[], [], []]
	for id: String in FsWeapon.ids():
		by_tier[PvpPickup.tier_of(id)].append(id)
	for t in 3:
		assert_gt(by_tier[t].size(), 0, "tier %d has weapons" % t)
	for id: String in by_tier[0]:
		assert_true(FsWeapon.make(id).damage < 20, "common weapons are light")
	for id: String in by_tier[2]:
		assert_true(id in ["rocket", "meteor", "gatling"])
	assert_true(FsWeapon.make("rocket").damage > FsWeapon.make("hammer").damage, "epic hits harder than rare")

func test_roll_fs_hits_every_kind_and_respects_tiers() -> void:
	var seen := {}
	var tiers := [0, 0, 0]
	var n := 4000
	for i in n:
		var k := PvpPickup.roll_fs((i + 0.5) / n)
		seen[k] = seen.get(k, 0) + 1
		tiers[PvpPickup.tier_of(k)] += 1
	for k: String in PvpPickup.FS_WEIGHTS:
		assert_true(seen.has(k), "%s can drop" % k)
	assert_true(seen.has("giant") and seen.has("chicken") and seen.has("bomb") and seen.has("mystery"), "chaos pickups stay in rotation")
	assert_gt(tiers[0], tiers[2] * 2, "commons far outnumber epics")
	assert_true(float(tiers[2]) / n > 0.08 and float(tiers[2]) / n < 0.2, "epics are rare, not absent")

func test_catchup_boost_shifts_tiers_up() -> void:
	var base := 0
	var boosted := 0
	var n := 4000
	for i in n:
		if PvpPickup.tier_of(PvpPickup.roll_fs((i + 0.5) / n)) == PvpPickup.Tier.EPIC:
			base += 1
		if PvpPickup.tier_of(PvpPickup.roll_fs((i + 0.5) / n, 1.0)) == PvpPickup.Tier.EPIC:
			boosted += 1
	assert_gt(boosted, base, "a trailing player sees more epics")
	assert_true(float(boosted) / base < 2.6, "but it is a nudge, not a guarantee")

func test_catchup_picks_the_trailer() -> void:
	assert_eq(PvpMatch.catchup({1: 5}).peer, 0, "alone: nobody trails")
	assert_eq(PvpMatch.catchup({1: 3, 2: 3}).boost, 0.0, "tied: no bias")
	var c := PvpMatch.catchup({1: 8, 2: 2, 3: 5})
	assert_eq(c.peer, 2)
	assert_eq(c.boost, 1.0)
	c = PvpMatch.catchup({1: 4, 2: 3})
	assert_eq(c.peer, 2)
	assert_true(c.boost > 0.0 and c.boost < 0.5, "one kill behind = tiny bias")

func test_mystery_box_can_hold_a_weapon_only_in_friendslop() -> void:
	var classic := {}
	var fs := {}
	for i in 200:
		classic[PvpPickup.mystery_outcome(i / 200.0)] = true
		fs[PvpPickup.mystery_outcome(i / 200.0, true)] = true
	for id in PvpPickup.FS_WEAPONS:
		assert_false(classic.has(id))
		assert_true(fs.has(id))

func test_drop_positions_spread_with_friendslop_clearances() -> void:
	var m := WorldMap.new()
	track(m)
	m.generate_arena(false)
	var f := GameMode.cfg("friendslop")
	var taken: Array[Vector2] = []
	var far := 0.0
	for i in 40:
		var p := PvpMatch.pick_pickup_pos(m, taken, f.spawn_clear, f.apart)
		assert_true(m.is_reachable(p))
		for s in m.spawn_points:
			assert_gt(p.distance_to(s), f.spawn_clear - 1.0)
		far = maxf(far, p.distance_to(m.spawn_point))
		taken = [p]
	var near_pos := PvpMatch.pick_pickup_pos_near(m, [], Vector2.ZERO, f.spawn_clear, f.apart)
	assert_true(m.is_reachable(near_pos))

func _player(hero := "bonker") -> Player:
	var p := Player.new()
	track(p)
	p.hero = Hero.by_id(hero)
	p.init_loadout()
	return p

func test_weapon_equip_slot_and_replace() -> void:
	var p := _player()
	assert_false(p.weapon_active(0))
	assert_true(p.spell_in(0) is HeroBasic, "no weapon: the hero's own basic")
	p.apply_pickup("hammer")
	assert_true(p.weapon_active(0) and not p.weapon_active(1))
	assert_eq(p.spell_in(0).id, "hammer")
	p.apply_pickup("rocket")   # every weapon is LMB: replaces the hammer, the Hook stays
	assert_eq(p.spell_in(0).id, "rocket")
	assert_false(p.weapon_active(1))
	assert_true(p.spell_in(1) is Hook, "RMB is always the Hook")

func test_weapon_expires_by_uses_and_time_and_death() -> void:
	var p := _player()
	p.apply_pickup("rocket")
	var w: FsWeapon = p.weapons[0]
	w.uses = 1
	w.uses -= 1
	assert_false(p.weapon_active(0), "no uses left")
	assert_true(p.spell_in(0) is HeroBasic, "back to the Bonk")
	p.apply_pickup("slingshot")
	assert_true(p.weapon_active(0))
	p.weapons[0].until = Time.get_ticks_msec() / 1000.0 - 0.1
	assert_false(p.weapon_active(0), "time ran out")
	p.apply_pickup("hammer")
	p.clear_weapons()   # what dying does
	assert_false(p.weapon_active(0) or p.weapon_active(1), "weapons are lost on death")

func test_loot_tables_agree() -> void:
	for k: String in FsLoot.passive_kinds() + FsLoot.ult_kinds():
		for dict in [PvpPickup.COLORS, PvpPickup.LABELS, PvpPickup.ICONS, PvpPickup.KIND_TIER, PvpPickup.FS_WEIGHTS]:
			assert_true(dict.has(k), "%s present in pickup tables" % k)
	for k: String in PvpPickup.FS_WEIGHTS:
		if k.begins_with("pas_"):
			assert_true(FsLoot.is_passive(k), k)
		if k.begins_with("ult_"):
			assert_true(FsLoot.is_ult(k), k)
			assert_eq(PvpPickup.tier_of(k), PvpPickup.Tier.EPIC)
	for uid: String in FsLoot.ULTS:
		assert_ne(FsLoot.ult_text(FsLoot.ULTS[uid]), "", uid + " has a text from its hero")
	assert_false(FsLoot.is_ult("ult"), "the classic Ult spark is not an ult drop")

func test_bonker_starts_with_empty_passive_and_ult() -> void:
	var p := _player()
	assert_ne(p.hero, Hero.bonker(), "each Bonker writes drops onto its own Hero copy")
	assert_eq(p.hero.passive_name, "")
	assert_eq(p.spells.size(), 2)
	assert_false(p.ult_ready())
	p.charge_ult(999.0)
	assert_false(p.ult_ready(), "no ult to charge")

func test_passive_drop_applies_swaps_and_clears() -> void:
	var p := _player()
	var other := _player()
	p.apply_pickup("pas_vampire")
	assert_eq(p.hero.passive_name, "Vampire")
	assert_eq(p.hero.lifesteal, 0.25)
	assert_eq(other.hero.lifesteal, 0.0, "only the taker gets it")
	assert_eq(Hero.bonker().lifesteal, 0.0, "the shared Bonker is untouched")
	var dmg := p.spells[0].damage
	p.apply_pickup("pas_glass")   # a new passive swaps the old one out
	assert_eq(p.hero.passive_name, "Glass Cannon")
	assert_eq(p.hero.lifesteal, 0.0)
	assert_gt(p.spells[0].damage, dmg, "Glass Cannon hits harder")
	p.clear_passive()   # what dying does
	assert_eq(p.hero.passive_name, "")
	assert_eq(p.hero.damage_dealt, 1.0)
	assert_eq(p.spells[0].damage, dmg)

func test_stalk_drop_gives_the_bonk_a_backstab() -> void:
	var p := _player()
	assert_eq(p.spells[0].back_mult, 1.0)
	p.apply_pickup("pas_stalk")
	assert_true(p.hero.stalk)
	assert_eq(p.spells[0].back_mult, 1.8, "the Bonk backstabs now")
	p.clear_passive()
	assert_false(p.hero.stalk)
	assert_eq(p.spells[0].back_mult, 1.0, "and stops on death")

func test_passive_clear_never_touches_a_picked_hero() -> void:
	var p := _player("knight")
	p.clear_passive()
	assert_eq(p.hero.passive_name, "Bulwark")

func test_ult_drop_is_ready_one_use_and_never_charges() -> void:
	var p := _player()
	p.apply_pickup("ult_meteor")
	assert_eq(p.spells.size(), 3)
	assert_true(p.spells[Player.ULT_SLOT] is Meteor)
	assert_true(p.ult_ready(), "ready right away")
	assert_false(p.ult_slot_empty())
	p.ult_charge = 0.0   # what the cast does
	p.charge_ult(999.0)
	assert_false(p.ult_ready(), "a drop ult never charges back")
	assert_true(p.ult_slot_empty())
	p.apply_pickup("ult_angel")   # the next ult drop fills it again
	assert_true(p.spells[Player.ULT_SLOT] is GuardianAngel and p.ult_ready())
	assert_eq(p.spells.size(), 3)
	p.clear_drop_ult()   # what dying does
	assert_true(p.ult_slot_empty())

func test_weapon_time_left_matches_def() -> void:
	var p := _player()
	p.apply_pickup("frost_gun")
	var w: FsWeapon = p.weapons[0]
	assert_true(w.seconds_left() > w.time - 1.0 and w.seconds_left() <= w.time)

func test_race_course_is_reachable_and_spaced() -> void:
	var m := WorldMap.new()
	track(m)
	m.generate_arena(false)
	var course := Minigame.build_course(m, 8)
	assert_eq(course.size(), 8)
	assert_true(course[0].distance_to(m.spawn_point) < 261.0, "the first gate is near the centre")
	for i in course.size():
		assert_true(m.is_reachable(course[i]) and not m.is_water(course[i]))
		if i > 0:
			assert_gt(course[i].distance_to(course[i - 1]), Minigame.GATE_MIN * 0.5 - 1.0, "gates are spread out")

func _gauntlet() -> WorldMap:
	for i in Arenas.LIST.size():
		if Arenas.LIST[i].name == "Gauntlet":
			var m := Arenas.create(i)
			track(m)
			m.generate_arena(false)
			return m
	return null

func test_gauntlet_checkpoints_are_an_ordered_reachable_track() -> void:
	var m := _gauntlet()
	assert_true(m != null, "the Gauntlet is in Arenas.LIST")
	assert_gt(m.checkpoints.size(), 2)
	assert_true(m.race_start != Vector2.INF and not m.is_water(m.race_start), "the start grid is on ground")
	var length := 0.0
	var prev := m.race_start
	for cp: Dictionary in m.checkpoints:
		assert_false(m.is_water(cp.pos), "checkpoint on ground")
		assert_gt(m.nav_path(m.race_start, cp.pos, false).size(), 1, "bots can walk from the start to every checkpoint")
		length += prev.distance_to(cp.pos)
		prev = cp.pos
	assert_gt(length, 6000.0, "a long track, not an arena")

class FakeArena extends Node:
	var _cfg := {"score_limit": 8}
	var _map: WorldMap
	var _score := {}
	var _players := {}
	var _running := true
	var _over := false
	var _overlay = null
	func _set_players_active(_on: bool) -> void:
		pass
	func _say(_text: String, _secs: float) -> void:
		pass
	func _name_of(id: int) -> String:
		return str(id)
	func _color_of(_id: int) -> Color:
		return Color.WHITE

func test_racer_respawns_at_the_last_cleared_checkpoint() -> void:
	var fake := FakeArena.new()
	track(fake)
	fake._map = _gauntlet()
	var mg := Minigame.new()
	mg.arena = fake
	mg.game = "race"
	fake.add_child(mg)
	if not mg.is_inside_tree():
		mg._ready()   # the fake arena is not in the tree
	assert_eq(mg.limit, fake._map.checkpoints.size(), "a track's checkpoints set the length")
	var pts := PackedVector2Array()
	for cp: Dictionary in fake._map.checkpoints:
		pts.append(cp.pos)
	mg._net_course(pts)
	for slot in 8:   # every place on the start grid has dry feet, with room to stand
		var at := mg.start_spot(slot) + Vector2(0, 14)
		for d: Vector2 in [Vector2.ZERO, Vector2(30, 0), Vector2(-30, 0), Vector2(0, 15), Vector2(0, -15)]:
			assert_false(fake._map.is_water(at + d), "start slot %d is on dry ground" % slot)
	mg.gates[7] = 0
	assert_true(mg.respawn_for(7).distance_to(fake._map.race_start) < 400.0, "before the first gate: the start grid")
	mg.gates[7] = 2
	assert_true(mg.respawn_for(7).distance_to(pts[1]) <= 61.0, "after gate 2: back at gate 2")
	mg.game = "gold"
	assert_eq(mg.respawn_for(7), Vector2.INF, "other games keep the usual spawn")

func test_placement_points_double_in_the_final_and_zero_for_no_finish() -> void:
	assert_eq(Minigame.points(0, false), 10)
	assert_eq(Minigame.points(1, false), 8)
	assert_eq(Minigame.points(7, false), 1)
	assert_eq(Minigame.points(0, true), 20, "the final heat is worth double")
	assert_eq(Minigame.points(3, true), 10)
	assert_eq(Minigame.points(-1, false), 0, "did not finish")
	assert_eq(Minigame.points(-1, true), 0)

func _race_on(fake: FakeArena) -> Minigame:
	fake._map = _gauntlet()
	for id in [1, 1000, 1001]:
		fake._players[id] = null
	var mg := Minigame.new()
	mg.arena = fake
	mg.game = "race"
	fake.add_child(mg)
	if not mg.is_inside_tree():
		mg._ready()
	return mg

func test_heat_ends_15_s_after_the_first_finish_or_when_all_are_in() -> void:
	var fake := FakeArena.new()
	track(fake)
	var mg := _race_on(fake)
	mg.finished.append(1)
	mg.grace_left = Minigame.FINISH_GRACE
	assert_false(mg.heat_due(Minigame.FINISH_GRACE - 0.5), "the rest still have time")
	assert_true(mg.heat_due(0.6), "15 s after the first finish the heat is over")
	mg.grace_left = Minigame.FINISH_GRACE
	mg.finished.append(1000)
	assert_false(mg.heat_due(0.1), "one still running")
	mg.finished.append(1001)
	assert_true(mg.heat_due(0.1), "everyone is in: no need to wait")
	mg.finished = [1, 1000, 9999]   # 9999 finished, then left the match
	fake._players.erase(1001)
	fake._players[1002] = null
	mg.grace_left = Minigame.FINISH_GRACE
	assert_false(mg.heat_due(0.1), "a finisher who left does not stand in for a racer still running")

func test_race_catchup_follows_race_position_not_kills() -> void:
	var fake := FakeArena.new()
	track(fake)
	var mg := _race_on(fake)
	var pts := PackedVector2Array()
	for cp: Dictionary in fake._map.checkpoints:
		pts.append(cp.pos)
	mg._net_course(pts)
	var at := {1: pts[2], 1000: pts[0].lerp(pts[1], 0.5), 1001: fake._map.race_start}
	for id: int in at:
		var p := Player.new()
		track(p)
		p.peer_id = id
		p.position = at[id]
		fake._players[id] = p
	mg.gates = {1: 2, 1000: 1, 1001: 0}
	var cu := mg.race_catchup()
	assert_eq(cu.peer, 1001, "the racer at the start is furthest behind, whatever the kills")
	assert_gt(cu.boost, 0.5, "and far behind")
	mg.gates[1001] = 1
	fake._players[1001].position = pts[1] - (pts[1] - pts[0]) * 0.1   # nearly at gate 2: now ahead of 1000
	assert_eq(mg.race_catchup().peer, 1000, "same gates: the one further from its next gate is behind")
	assert_true(mg.back_half(1000) and not mg.back_half(1))

func test_swap_hook_swaps_only_with_a_racer_ahead() -> void:
	var fake := FakeArena.new()
	track(fake)
	var mg := _race_on(fake)
	var pts := PackedVector2Array()
	for cp: Dictionary in fake._map.checkpoints:
		pts.append(cp.pos)
	mg._net_course(pts)
	var back := Player.new()
	var front := Player.new()
	track(back)
	track(front)
	back.peer_id = 1000
	front.peer_id = 1001
	back.position = fake._map.race_start
	front.position = pts[1]
	fake._players = {1000: back, 1001: front}
	mg.gates = {1000: 0, 1001: 1}
	assert_false(mg.swap_hit(back, front), "no Swap Hook held: an ordinary hook")
	back.apply_pickup("swap_hook")
	assert_true(back.swap_hook)
	assert_false(mg.swap_hit(front, back), "hooking someone behind you does not swap")
	assert_true(mg.swap_hit(back, front), "hooking the racer ahead swaps")
	assert_eq(back.position, pts[1])
	assert_eq(front.position, fake._map.race_start)
	assert_false(back.swap_hook, "one swap per pickup")
	back.swap_hook = true
	front.position = Vector2(-500, -500)   # in the sea (knocked, dashing over a gap)
	mg.gates = {1000: 0, 1001: 1}
	assert_false(mg.swap_hit(back, front), "never a swap that puts someone over water")

func test_race_table_holds_no_epic_weapon() -> void:
	var seen := {}
	for boost in [0.0, 1.0]:
		for i in 2000:
			seen[PvpPickup.roll_race((i + 0.5) / 2000.0, boost, true)] = true
	for k: String in seen:
		assert_false(PvpPickup.tier_of(k) == PvpPickup.Tier.EPIC and (PvpPickup.is_weapon(k) or k.begins_with("ult_")), "%s is an epic that wins from range" % k)
	assert_true(seen.has("swap_hook"), "the Swap Hook drops for the back half")
	assert_true(seen.has("hammer") and seen.has("giant"), "the rest of the Friendslop chaos stays")
	for i in 2000:
		assert_ne(PvpPickup.roll_race((i + 0.5) / 2000.0, 1.0, false), "swap_hook", "not for the front half")

func _racer(fake: FakeArena, id: int, at: Vector2) -> Player:
	var p := Player.new()
	track(p)
	p.peer_id = id
	p.position = at
	p.max_hp = 100
	p.hp = 100
	p._sprite = AnimatedSprite2D.new()
	track(p._sprite)
	p._sprite.sprite_frames = SpriteFrames.new()
	p._sprite.sprite_frames.add_animation("idle")
	fake._players[id] = p
	return p

func test_a_finished_racer_is_a_spirit_that_nothing_touches() -> void:
	var fake := FakeArena.new()
	track(fake)
	var mg := _race_on(fake)
	fake._players.clear()
	var p := _racer(fake, 1000, fake._map.checkpoints[0].pos)
	mg._net_finish(1000)
	assert_true(mg.is_spirit(p), "finishing makes a spirit")
	assert_true(p.down, "down: no gate claims (Minigame._touch), no pickups (PvpPickup offers to the living), no foes' attacks (Spell.foes)")
	assert_false(p.take_damage(30, p.global_position + Vector2(10, 0)), "it cannot be hurt")
	assert_eq(p.hp, 100)
	p.online = true   # seen from another peer: a puppet spirit still follows the position its owner sends
	var from := p.position
	var to := from + Vector2(300, 0)
	p.net_pos = to
	for i in 60:
		mg._tick_spirits(1.0 / 60.0)
	assert_true(p.position.distance_to(to) < 5.0 and p.position.distance_to(from) > 290.0, "other screens see the spirit move")
	p.online = false
	mg._net_heat(2)
	assert_false(mg.is_spirit(p), "the next heat it races again")

func test_spirit_bomb_waits_then_pushes_out_with_a_cooldown() -> void:
	var fake := FakeArena.new()
	track(fake)
	var mg := _race_on(fake)
	fake._players.clear()
	var c: Vector2 = fake._map.checkpoints[0].pos
	var east := _racer(fake, 1001, c + Vector2(80, -14))   # feet 80 px east of the bomb
	var west := _racer(fake, 1002, c + Vector2(-60, -14))
	var far := _racer(fake, 1003, c + Vector2(400, -14))
	mg.finished.append(1000)
	assert_true(mg.bomb_ok(1000, 10000), "a spirit may drop one")
	assert_false(mg.bomb_ok(1000, 11000), "not again a second later")
	assert_false(mg.bomb_ok(1000, 12000), "nor two seconds later")
	assert_true(mg.bomb_ok(1000, 10000 + int(Minigame.SLIME_CD * 1000.0)), "after the cooldown it may")
	assert_false(mg.bomb_ok(1001, 10000), "a racer still running drops nothing")
	mg._net_bomb(1000, c)
	mg._tick_bombs(Minigame.SLIME_DELAY * 0.5)
	assert_eq(east.knock, Vector2.ZERO, "the ring first, the blast after")
	mg._tick_bombs(Minigame.SLIME_DELAY * 0.6)
	assert_gt(east.knock.x, Minigame.SLIME_KNOCK * 0.9, "pushed out east")
	assert_true(west.knock.x < -Minigame.SLIME_KNOCK * 0.9, "pushed out west")
	assert_eq(far.knock, Vector2.ZERO, "out of reach")
	assert_eq(east.last_hit_peer, 1000, "a ring-out after it is the spirit's")
	assert_eq(east.hp, east.max_hp, "no damage")
