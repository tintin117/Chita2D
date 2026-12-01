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

const Pool = preload("res://scripts/draft_pool.gd")

func test_moves_are_single_rank_and_swap() -> void:
	assert_false(Draft.can_take({}, Draft.BONK))
	assert_false(Draft.can_take({}, Draft.HOOK))
	assert_eq(Draft.bought({"w:slingshot": 1}, "w:rocket"), {"w:rocket": 1})
	assert_eq(Draft.replaces({}, "s:ember_field"), Draft.HOOK)

func test_sanitize_caps_existing_legacy_ranks() -> void:
	var dirty := {"w:hammer": 99, "w:rocket": 1, "x:hp": 2, "x:nope": 1, "p:vampire": "lots", 7: 1}
	assert_eq(Draft.sanitize(dirty), {Draft.BONK: 1, "x:hp": 2})
	assert_eq(Draft.sanitize(dirty, false), {Draft.BONK: 1})

func test_shared_pool_reserves_buys_returns_and_releases_copies() -> void:
	var pool := Pool.new()
	pool.setup([1, 2])
	pool.stock = {"w:rocket": 1, "w:slingshot": 1}
	pool.deal_shop([1, 2])
	var one: Draft.Shop = pool.shops[1]
	var two: Draft.Shop = pool.shops[2]
	var first := one.offers[0]
	var second := two.offers[0]
	assert_true(first != second and first != "" and second != "")
	assert_eq(pool.counts()[first], [0, 1, 0])
	assert_true(one.buy(0))
	assert_eq(one.gold, 0)
	assert_eq(pool.counts()[first], [0, 0, 1])
	pool.close_shop(2)
	assert_eq(pool.counts()[second], [1, 0, 0])
	pool.deal_shop([1])
	assert_eq(one.offers[0], second)
	one.gold = 10
	assert_true(one.buy(0), "replacement LMBs can be purchased after one is equipped")
	assert_eq(pool.counts()[first], [1, 0, 0])
	pool.remove_departed([2])
	assert_eq(pool.counts()[second], [1, 0, 0])

func test_shared_roll_ignores_ownership_and_uses_same_rune_stock() -> void:
	var pool := Pool.new()
	pool.setup([1, 2])
	pool.stock = {"n:heart": 3}
	var one: Draft.Shop = pool.shops[1]
	var two: Draft.Shop = pool.shops[2]
	two.build = {"n:heart": 2}
	pool.deal_shop([2])
	assert_eq(two.offers[3], "n:heart")
	assert_false(two.can_buy(3))
	pool.deal_shop([1])
	assert_eq(one.offers[3], "", "other shops reserve physical copies")
	pool.close_shop(2)
	assert_true(pool.reroll(1, false))
	assert_eq(one.offers[3], "n:heart")
	assert_eq(pool.counts()["n:heart"], [0, 1, 2])

func test_one_lock_expires_after_next_shop_and_keeps_its_category() -> void:
	var pool := Pool.new()
	pool.setup([1, 2])
	pool.rng.seed = 3
	pool.deal_shop([1], true)
	var shop: Draft.Shop = pool.shops[1]
	var equipped := shop.offers[1]
	pool.lock_offer(1, 1)
	assert_true(pool.reroll(1, true))
	assert_eq(shop.offers[1], equipped)
	pool.close_shop(1)
	pool.deal_shop([1])
	assert_eq(shop.offers[1], equipped)
	pool.close_shop(1)
	assert_eq(pool.counts()[equipped][1], 0)
	assert_true(shop.locked.is_empty())

func test_boss_relic_choices_reserve_stock_and_a_claim_returns_old_relic() -> void:
	var pool := Pool.new()
	pool.setup([1, 2])
	var one: Draft.Shop = pool.shops[1]
	one.build = {"r:second_wind": 1}
	pool.deal_relics([1, 2])
	assert_eq(one.rewards.size(), 2)
	assert_true(one.rewards[0].id != one.rewards[1].id)
	var claimed: String = one.rewards[0].id
	assert_true(pool.claim(1, 0))
	assert_true(one.rewards.is_empty())
	assert_eq(one.build, {claimed: 1})
	assert_eq(pool.counts()["r:second_wind"], [1, 0, 0])

func test_cast_flat_bonus_is_shared_by_siblings_but_separate_per_target() -> void:
	var one := Node.new()
	var two := Node.new()
	var cast := {"slot": 1, "bonus": 2, "targets": {}}
	assert_eq(Spell.draft_bonus(cast, one), 2)
	assert_eq(Spell.draft_bonus(cast, one), 0)
	assert_eq(Spell.draft_bonus(cast, two), 2)
	assert_eq(Spell.draft_bonus({"slot": 2}, two), 0)
	one.free()
	two.free()

func test_armor_ward_and_fang_use_actual_hp_damage_for_charge() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var attacker := Player.new()
	var defender := Player.new()
	for player in [attacker, defender]:
		player.hero = Hero.bonker()
		tree.root.add_child(player)
	attacker.apply_build({"s:strike_bolt": 1, "u:meteor": 1, "n:ember": 1, "n:edge": 1}, 5)
	defender.apply_build({"u:meteor": 1, "n:iron": 2}, 5)
	attacker.begin_draft_combat()
	defender.begin_draft_combat()
	attacker.hp = 100
	defender.hp = defender.max_hp
	defender._iframes = 0.0
	var cast := {"slot": 1, "bonus": 2, "targets": {}}
	assert_true(defender.take_damage(40, Vector2.ZERO, false, attacker, "", 0.0, cast))
	assert_eq(defender.hp, defender.max_hp - 13)
	assert_eq(attacker.hp, 101)
	assert_eq(attacker.ult_charge, 13.0)
	assert_true(is_equal_approx(defender.ult_charge, 4.55))
	defender._iframes = 0.0
	assert_true(defender.take_damage(10, Vector2.ZERO, false, attacker, "", 0.0, {"slot": Player.ULT_SLOT}))
	assert_eq(attacker.ult_charge, 13.0, "F cannot charge itself")
	assert_eq(attacker.hp, 101, "F does not lifesteal")
	attacker.free()
	defender.free()

func test_camps_and_personal_boss_rounds() -> void:
	for n in range(1, 36):
		assert_eq(Draft.is_fight(n), n not in [1, 2, 3, 10, 15, 20, 25, 30, 35], "round %d" % n)
	assert_eq(Draft.cycle_of(10), 1)
	assert_eq(Draft.cycle_of(11), 2)
	assert_gt(Draft.creep_hp_mult(20), Draft.creep_hp_mult(10), "bosses get stronger each cycle")
	assert_gt(Draft.creep_damage_mult(20), Draft.creep_damage_mult(10))

func test_fight_losses_grow_with_placing_and_cycle() -> void:
	assert_eq(Draft.fight_loss(1, 4, 3), 0, "the winner keeps everything")
	assert_gt(Draft.fight_loss(2, 4, 1), 0)
	assert_gt(Draft.fight_loss(4, 4, 1), Draft.fight_loss(2, 4, 1))
	assert_gt(Draft.fight_loss(2, 4, 2), Draft.fight_loss(2, 4, 1))
	assert_eq(Draft.fight_loss(2, 2, 1), Draft.fight_loss(8, 8, 1), "last place pays the same in any lobby")

func test_match_hp_eliminates_but_never_everyone() -> void:
	var before := {1: 40, 2: 12, 3: 5}
	var after := Draft.settle(before, {2: 20, 3: 20})
	assert_eq(after, {1: 40, 2: -8, 3: -15})
	assert_eq(Draft.placings(before, after), {2: 2, 3: 3}, "the one less far under places higher")
	var all_gone := Draft.settle({2: 3, 3: 5}, {2: 5, 3: 5})
	assert_gt(all_gone[3], 0, "somebody has to win")
	assert_eq(Draft.placings({2: 3, 3: 5}, all_gone), {2: 2})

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
	var p := Player.new()
	p.hero = Hero.bonker()
	p.init_loadout()
	p.apply_build({"s:strike_bolt": 1, "u:meteor": 1, "n:heart": 1, "n:ember": 1}, 5)
	assert_eq(p.max_hp, 170)
	assert_eq(p.spells[1].damage, 40, "the flat rune bonus is added on the first damaging hit")
	assert_eq(p.hero.ult_cost, 100.0)
	assert_eq(p.ult_charge, 0.0)
	p.apply_build({"s:storm_bolt": 1}, 8)
	assert_eq(p.spells[1].hit_radius, 110.0)
	assert_eq(p.spells[1].damage, 22)
	p.apply_build({})
	assert_eq(p.max_hp, 110)
	assert_true(p.spells[1] is Hook and p.spells.size() == 2 and p.weapons[0] == null)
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
