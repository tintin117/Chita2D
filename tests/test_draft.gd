@tool
extends McpTestSuite
## Draft Rounds rules (catalogue, build, gold, placings), the HUD cooldown sweep and the sound files. No networking.

func suite_name() -> String:
	return "draft"

func test_every_item_has_a_name_text_and_price() -> void:
	var ids := Draft.all_ids()
	assert_gt(ids.size(), 30)
	for id: String in ids:
		assert_true(Draft.title(id) != "", id)
		assert_true(Draft.describe(id) != "", id)
		if Draft.kind(id) == "r":
			assert_eq(Draft.cost(id), 0, id)
		else:
			assert_gt(Draft.cost(id), 0, id)
		assert_gt(Draft.max_level(id), 0, id)
	for k: String in Draft.SKILLS:
		assert_true(Hero.owner_of(k) != null, k + " belongs to a hero (its text and icon come from there)")
	for k: String in Draft.WEAPONS:
		assert_true(FsWeapon.DEFS.has(k), k)

func test_buying_levels_up_and_swaps() -> void:
	var b := Draft.bought({}, Draft.BONK)
	assert_eq(b, {Draft.BONK: 2}, "everyone starts with rank 1 Bonk")
	b = Draft.bought(b, Draft.BONK)
	assert_eq(b[Draft.BONK], 3)
	assert_eq(Draft.replaces(b, "w:rocket"), Draft.BONK)
	b = Draft.bought(b, "w:rocket")
	assert_eq(b, {"w:rocket": 1}, "one weapon: the new one throws the old away, level and all")
	assert_eq(Draft.level_of({}, Draft.HOOK), 1, "everyone starts with the Hook")
	assert_false(Draft.can_take({}, Draft.HOOK), "Hook scales with the character instead of repeat purchases")
	assert_eq(Draft.replaces({}, "s:ember_field"), Draft.HOOK)

func test_level_and_passive_caps() -> void:
	assert_false(Draft.can_take({Draft.BONK: 3}, Draft.BONK))
	var equipped := {"p:vampire": 1}
	assert_eq(Draft.bought(equipped, "p:stalk"), {"p:stalk": 1}, "a new passive replaces the equipped passive")
	assert_false(Draft.can_take(equipped, "p:vampire"), "passives have one level")

func test_sanitize_drops_what_a_shop_never_sells() -> void:
	var dirty := {"w:hammer": 99, "w:rocket": 1, "x:hp": 2, "x:nope": 1, "p:vampire": "lots", 7: 1}
	assert_eq(Draft.sanitize(dirty), {Draft.BONK: 3, "x:hp": 2})

func test_shop_spends_and_pays_interest() -> void:
	var s := Draft.Shop.new()
	s.rng.seed = 7
	s.payday(14)
	assert_eq(s.gold, 14)
	assert_eq(s.offers.size(), Draft.OFFERS)
	var first: String = s.offers[0]
	var price := Draft.cost(first)
	assert_eq(s.buy(0), price <= 14)
	if price <= 14:
		assert_eq(s.gold, 14 - price)
		assert_true(s.build.has(first))
		assert_false(s.buy(0), "sold")
	s.gold = 100
	s.payday(10)
	assert_eq(s.gold, 100 + Draft.INTEREST_MAX + 10)
	s.gold = 1
	assert_false(s.reroll(), "too poor to reroll")

func test_locked_offers_stay_until_bought() -> void:
	var s := Draft.Shop.new()
	s.rng.seed = 3
	s.roll()
	var kept: String = s.offers[2]
	s.toggle_lock(2)
	s.gold = 100
	for i in 5:
		assert_true(s.reroll())
		assert_eq(s.offers[2], kept)
		assert_eq(s.offers.count(kept), 1)
	s.payday(0)
	assert_eq(s.offers[2], kept, "kept into the next shop")
	assert_true(s.buy(2))
	assert_false(kept in s.locked, "buying drops the lock")
	for i in s.offers.size():
		s.toggle_lock(i)
	assert_true(s.can_reroll(), "the sold slot can still be refilled")
	s.reroll()
	s.toggle_lock(2)
	assert_false(s.can_reroll(), "nothing left to reroll")

func test_bots_shop_within_the_rules() -> void:
	for run in 20:
		var s := Draft.Shop.new()
		s.rng.seed = run
		for round_no in 5:
			s.payday(Draft.income(2, false, 2))
			s.auto_buy()
			assert_true(s.gold >= 0)
			assert_eq(Draft.sanitize(s.build), s.build)
		assert_gt(s.build.size(), 0, "a bot spends its gold")

func test_income_rewards_kills_winning_and_comebacks() -> void:
	assert_gt(Draft.income(2, false, 0), Draft.income(0, false, 0))
	assert_gt(Draft.income(0, true, 0), Draft.income(0, false, 0))
	assert_gt(Draft.income(0, false, 3), Draft.income(0, false, 0))

func test_camps_and_personal_boss_rounds() -> void:
	for n in range(1, 36):
		assert_eq(Draft.is_fight(n), n not in [1, 2, 3, 10, 15, 20, 25, 30, 35], "round %d" % n)
	assert_eq(Draft.cycle_of(10), 1)
	assert_eq(Draft.cycle_of(11), 2)
	assert_gt(Draft.creep_hp_mult(20), Draft.creep_hp_mult(10), "bosses get stronger each cycle")
	assert_gt(Draft.creep_damage_mult(20), Draft.creep_damage_mult(10))
	for n in [1, 2, 3, 10, 15, 20, 25]:
		for kind: String in Draft.creep_wave(n):
			assert_true(Draft.CREEP_GOLD.has(kind), kind)

func test_fight_losses_grow_with_placing_and_cycle() -> void:
	assert_eq(Draft.fight_loss(1, 4, 3), 0, "the winner keeps everything")
	assert_gt(Draft.fight_loss(2, 4, 1), 0)
	assert_gt(Draft.fight_loss(4, 4, 1), Draft.fight_loss(2, 4, 1))
	assert_gt(Draft.fight_loss(2, 4, 2), Draft.fight_loss(2, 4, 1))
	assert_eq(Draft.fight_loss(2, 2, 1), Draft.fight_loss(8, 8, 1), "last place pays the same in any lobby")
	assert_eq(Draft.reward_tier(1, 4), 2)
	assert_eq(Draft.reward_tier(2, 4), 1)
	assert_eq(Draft.reward_tier(4, 4), 0)
	assert_eq(Draft.reward_tier(2, 2), 0)

func test_match_hp_eliminates_but_never_everyone() -> void:
	var before := {1: 40, 2: 12, 3: 5}
	var after := Draft.settle(before, {2: 20, 3: 20})
	assert_eq(after, {1: 40, 2: -8, 3: -15})
	assert_eq(Draft.placings(before, after), {2: 2, 3: 3}, "the one less far under places higher")
	var all_gone := Draft.settle({2: 3, 3: 5}, {2: 5, 3: 5})
	assert_gt(all_gone[3], 0, "somebody has to win")
	assert_eq(Draft.placings({2: 3, 3: 5}, all_gone), {2: 2})

func test_big_rewards() -> void:
	for run in 30:
		var s := Draft.Shop.new()
		s.rng.seed = run
		s.build = {Draft.BONK: 3, "x:hp": 4, "p:vampire": 1}
		s.offer_rewards(run % 3)
		assert_eq(s.rewards.size(), Draft.REWARD_CHOICES)
		for r: Dictionary in s.rewards:
			if r.id == "":
				assert_eq(r.gold, Draft.REWARD_GOLD[run % 3])
			else:
				assert_gt(r.levels, 0, r.id)
		var gold := s.gold
		var picked: Dictionary = s.rewards[run % 3].duplicate()
		assert_true(s.take_reward(run % 3))
		assert_eq(s.rewards.size(), 0, "one pick")
		assert_false(s.take_reward(0))
		assert_eq(Draft.sanitize(s.build), s.build)
		if picked.id == "":
			assert_eq(s.gold, gold + picked.gold)
		else:
			assert_true(s.build.has(picked.id), picked.id)
	var late := Draft.Shop.new()
	late.offer_rewards(2)
	late.auto_reward()
	assert_eq(late.rewards.size(), 0, "a reward left on the table is picked")
	assert_gt(late.build.size() + late.gold, 0)

## Creep rounds: players are no targets and take no damage from each other; creeps are targets for them.
func test_creep_round_turns_player_damage_off() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var a := Player.new()
	var b := Player.new()
	var creep := Enemy.new()
	for node: Node2D in [a, b, creep]:
		tree.root.add_child(node)
	a.pvp_off = true
	b.pvp_off = true
	var foes := Spell.foes(a)
	assert_true(creep in foes)
	assert_false(b in foes)
	assert_false(b.take_damage(20, Vector2.ZERO, false, a))
	assert_eq(b.hp, b.max_hp)
	b._iframes = 0.0
	assert_true(b.take_damage(10, Vector2.ZERO, false, creep), "creeps still hurt")
	assert_true(b.hp < b.max_hp)
	a.pvp_off = false
	assert_true(b in Spell.foes(a))
	for node: Node2D in [a, b, creep]:
		node.free()

## Only the creep's authority changes its health; another peer's copy shows the hit and waits for the host.
func test_a_puppet_creep_takes_no_damage() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var hero := Player.new()
	hero.peer_id = 7
	var mine := Enemy.new()
	var puppet := Enemy.new()
	puppet.set_multiplayer_authority(2)   # not this peer
	for node: Node2D in [hero, mine, puppet]:
		tree.root.add_child(node)
	var deaths: Array[Enemy] = []
	mine.died.connect(func(e: Enemy) -> void: deaths.append(e))
	assert_true(puppet.take_damage(500, Vector2.ZERO, false, hero))
	assert_eq(puppet.hp, puppet.max_hp)
	assert_false(puppet.down)
	puppet.sync_state(puppet.position, 3)
	assert_eq(puppet.hp, 3, "health comes from the host")
	mine.take_damage(5, Vector2.ZERO, false, hero)
	assert_eq(mine.hp, mine.max_hp - 5)
	mine.take_damage(500, Vector2.ZERO, false, hero)
	assert_true(mine.down)
	assert_eq(deaths.size(), 1, "one death")
	assert_false(mine.take_damage(1, Vector2.ZERO), "a dead creep is hit no more")
	for node: Node2D in [hero, mine, puppet]:
		node.free()

## A creep in one player's yard is nothing to anybody else: no target, no damage, and it hunts only its owner.
func test_a_yard_creep_fights_only_its_owner() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var owner_hero := Player.new()
	owner_hero.peer_id = 7
	var other := Player.new()
	other.peer_id = 8
	var creep := Enemy.new()
	creep.pen_of = 7
	for node: Node2D in [owner_hero, other, creep]:
		tree.root.add_child(node)
	assert_true(creep in Spell.foes(owner_hero))
	assert_false(creep in Spell.foes(other))
	assert_false(creep.take_damage(10, Vector2.ZERO, false, other))
	assert_eq(creep.hp, creep.max_hp)
	assert_true(creep.take_damage(10, Vector2.ZERO, false, owner_hero))
	assert_true(owner_hero in creep._prey())
	assert_false(other in creep._prey())
	for node: Node2D in [owner_hero, other, creep]:
		node.free()

func test_creep_yards_are_apart_and_take_world_positions() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var yards: Array[CreepPen] = []
	for seat in 2:
		var yard := CreepPen.new()
		tree.root.add_child(yard)
		yard.build_yard(seat, false)
		yards.append(yard)
	for yard in yards:
		for at: Vector2 in [DraftRounds.YARD_START, Vector2.ZERO, DraftRounds.YARD_CAMP + Vector2(DraftRounds.CAMP_SPREAD.y, 0)]:
			assert_false(yard.off_ground(yard.spawn_point + at), "dry ground at %s" % at)
	assert_true(yards[0].is_water(yards[1].spawn_point), "one yard's ground is not the other's")
	assert_gt(yards[1].spawn_point.x - yards[0].spawn_point.x, GameCamera.FELT + 1500.0)
	var rounds := DraftRounds.new()
	var arena := FakeArena.new()
	arena._players = {1: null, 2: null}
	rounds.arena = arena
	rounds.pens = {1: yards[0], 2: yards[1]}
	rounds.health = {1: 100, 2: 0}
	var wave := rounds._roll_creeps(1)
	assert_eq(wave.size(), Draft.creep_wave(1).size(), "nobody out gets creeps")
	for c: Array in wave:
		assert_eq(c[3], 1)
		assert_false(yards[0].off_ground(c[2]))
	for node: Node in [rounds, arena] + yards:
		node.free()

class FakeArena extends Node:
	var _players := {}

## Boids: crowding creeps push apart, and the pack as a whole still heads where it wants.
func test_creeps_spread_out_as_they_chase() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var pack: Array[Enemy] = []
	for i in 2:
		var e := Enemy.new()
		e.position = Vector2(0, 8.0 * i)
		tree.root.add_child(e)
		pack.append(e)
	assert_true(pack[0]._flock(Vector2.ZERO).y < -0.5, "pushed up, off the one below")
	assert_true(pack[1]._flock(Vector2.ZERO).y > 0.5)
	pack[1].position = Vector2(0, 900)
	assert_eq(pack[0]._flock(Vector2.RIGHT), Vector2.RIGHT, "alone: straight where it wants")
	for e in pack:
		e.free()

func test_an_archer_keeps_its_distance() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var e := Enemy.new()
	e.kind = "archer"
	tree.root.add_child(e)
	e._cd = 0.0
	e._chase(Vector2.RIGHT, 100.0)
	assert_true(e.velocity.x < 0.0, "backs off")
	assert_false(e.threatening(), "runs before it shoots")
	e._cd = -Enemy.PATIENCE - 0.1
	e._chase(Vector2.RIGHT, 100.0)
	assert_true(e.threatening(), "chased for long enough, it shoots anyway")
	e._state = "chase"
	e._cd = 9.0
	e._chase(Vector2.RIGHT, 320.0)
	assert_true(absf(e.velocity.x) < 1.0 and absf(e.velocity.y) > 20.0, "circles")
	e._chase(Vector2.RIGHT, 500.0)
	assert_true(e.velocity.x > 0.0, "closes in")
	e._cd = 0.0
	e._chase(Vector2.RIGHT, 320.0)
	assert_true(e.threatening(), "shoots from range")
	e.free()

func test_the_boss_round_only_spawns_the_boss() -> void:
	assert_eq(Draft.creep_wave(10), ["boss"])
	assert_eq(Draft.creep_wave(20), ["boss"])
	assert_eq(Draft.creep_wave(1).size(), Draft.OPENING_WAVE.size())

func test_build_shapes_the_fighter() -> void:
	var plain := Player.new()
	plain.hero = Hero.bonker()
	plain.init_loadout()
	var p := Player.new()
	p.hero = Hero.bonker()
	p.init_loadout()
	p.apply_build({Draft.BONK: 2, "s:ember_field": 1, "u:meteor": 1, "p:vampire": 1, "x:hp": 2, "x:power": 1})
	assert_eq(p.max_hp, plain.max_hp + 50)
	assert_true(p.spells[1] is EmberField)
	assert_true(p.spells[Player.ULT_SLOT] is Meteor)
	assert_eq(p.hero.lifesteal, 0.25)
	assert_true(p.weapons[0] == null, "Bonk upgrades the basic attack directly")
	assert_eq(p.spells[0].damage, roundi(Draft.BONK_RANKS[1][0] * 1.12))
	assert_eq(p.hero.attack_range, float(Draft.BONK_RANKS[1][2]))
	assert_eq(Hero.bonker().lifesteal, 0.0, "the shared Bonker is untouched")
	p.apply_build({})
	assert_eq(p.max_hp, plain.max_hp, "an empty build is the plain Bonker again")
	assert_true(p.spells[1] is Hook and p.spells.size() == 2 and p.weapons[0] == null)
	plain.free()
	p.free()

func test_cooldown_sweep_covers_what_is_left() -> void:
	var r := Rect2(0, 0, 40, 40)
	var half := HeroPanel.sweep_points(r, 0.5)
	assert_eq(half[0], r.get_center())
	for point in half:
		assert_true(r.grow(0.01).has_point(point))
		assert_true(point.x <= 20.01, "half the turn left: the left half is still shaded")
	assert_gt(HeroPanel.sweep_points(r, 0.9).size(), half.size())

## Every sound the code asks for has a file (Sfx skips a missing one silently).
func test_every_sound_has_a_file() -> void:
	var have := {}
	for file in DirAccess.get_files_at("res://assets/audio/"):
		if file.get_extension() == "ogg":
			var key := file.get_basename()
			var tail := key.rfind("_")
			have[key.substr(0, tail) if tail > 0 and key.substr(tail + 1).is_valid_int() else key] = true
	var asked := {"swing": "default"}
	var pattern := RegEx.create_from_string("(?:Sfx\\.play\\(|\\bsfx = |\"sfx\": )\"(\\w+)\"")
	for folder in ["res://spells/", "res://scripts/", "res://scenes/", "res://scenes/player/", "res://scenes/ui/"]:
		for file in DirAccess.get_files_at(folder):
			if file.ends_with(".gd"):
				for m in pattern.search_all(FileAccess.get_file_as_string(folder + file)):
					asked[m.get_string(1)] = folder + file
	assert_gt(asked.size(), 20)
	for sound: String in asked:
		assert_true(have.has(sound), "%s (asked for in %s)" % [sound, asked[sound]])
