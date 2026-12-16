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
		assert_gt(Draft.cost(id), 0, id)
		assert_gt(Draft.max_level(id), 0, id)
	for k: String in Draft.SKILLS:
		assert_true(Hero.owner_of(k) != null, k + " belongs to a hero (its text and icon come from there)")
	for k: String in Draft.WEAPONS:
		assert_true(FsWeapon.DEFS.has(k), k)

## A build from an empty bag of `rows` rows, each id bought once in order.
static func _bag(ids: Array, rows := Draft.BAG_ROWS) -> Dictionary:
	var b := {Draft.BAG: {"rows": rows, "at": {}}}
	for id: String in ids:
		b = Draft.bought(b, id)
	return b

func test_buying_places_and_levels() -> void:
	var start := Draft.start_build()
	assert_eq(Draft.in_hand(start, 1), Draft.HOOK, "everyone starts with the Hook on RMB")
	assert_eq(Draft.in_hand(start, 0), "", "and a bare Bonk on LMB")
	var b := Draft.bought(start, "w:hammer")
	assert_eq(Draft.in_hand(b, 0), "w:hammer", "a first weapon goes in the empty LMB hand")
	b = Draft.bought(b, "w:hammer")
	assert_eq(b["w:hammer"], 2, "buying it again levels it, no second copy")
	assert_eq(Draft.replaces(b, "w:rocket"), "", "weapons no longer swap: the bag is the limit")
	b = Draft.bought(b, "u:meteor")
	var spot := Draft.at_of(b, "u:meteor")
	assert_eq(Draft.replaces(b, "u:storm"), "u:meteor", "one ult at a time")
	b = Draft.bought(b, "u:storm")
	assert_false(b.has("u:meteor"))
	assert_eq(Draft.at_of(b, "u:storm"), spot, "the new ult takes the old one's spot")
	var full := _bag(["w:hammer", "w:rocket", "w:slingshot", "w:firecracker", "w:frost_gun", "w:boomerang", "w:bomb_launcher",
		"w:gatling", "p:vampire"])
	assert_eq(Draft.in_hand(full, 0), "w:hammer")
	assert_eq(Draft.in_hand(full, 1), "w:rocket", "a weapon takes RMB too when LMB is full")
	assert_eq(Draft.grid(full).size(), 20, "six bars and a passive fill the 5 x 4 grid")
	assert_false(Draft.has_room(full, "x:hp"))
	assert_eq(Draft.bought(full, "x:hp"), full, "no room: nothing changes")
	assert_true(Draft.has_room(full, "w:hammer"), "a level always fits")

func test_shapes_turn_and_stay_in_the_bag() -> void:
	assert_eq(Draft.cells("w:hammer", Vector3i(0, 0, 0)), [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)] as Array[Vector2i])
	assert_eq(Draft.cells("w:hammer", Vector3i(1, 0, 1)), [Vector2i(1, 0), Vector2i(1, 1), Vector2i(1, 2)] as Array[Vector2i], "a quarter turn stands it up")
	for k: String in Draft.SHAPES:
		for r in 4:
			var cs := Draft.cells(k + ":x", Vector3i(2, 2, r))
			assert_eq(cs.size(), Draft.SHAPES[k].size())
			assert_true(cs.has(Vector2i(2, 2)) or cs.all(func(c: Vector2i) -> bool: return c.x >= 2 and c.y >= 2), "(x, y) is the top-left corner")
	var b := Draft.start_build()
	assert_false(Draft.fits(b, "w:hammer", Vector3i(3, 0, 0)), "out of the bag")
	assert_true(Draft.fits(b, "w:hammer", Vector3i(0, 2, 0)))
	assert_true(Draft.fits(b, "w:hammer", Draft.hand_spot(0)), "any weapon fits a hand, whatever its shape")
	assert_false(Draft.fits(b, "w:hammer", Draft.hand_spot(1)), "the Hook holds RMB")
	assert_false(Draft.fits(b, "x:hp", Draft.hand_spot(0)), "only weapons and skills go in a hand")
	assert_eq(Draft.grid(b), {}, "hands are not grid cells")

func test_hands_auto_and_boosts() -> void:
	var b := _bag(["w:hammer", "s:ember_field"], 4)
	assert_eq(Draft.auto_items(b), [] as Array[String], "both in a hand")
	var s := Draft.Shop.new()
	s.build = b
	assert_true(s.move("w:hammer", Vector3i(0, 3, 0)), "to the bottom row")
	assert_eq(Draft.in_hand(s.build, 0), "", "LMB is bare again")
	assert_eq(Draft.auto_items(s.build), ["w:hammer"] as Array[String], "off the hands: it fires by itself")
	assert_false(s.move("w:hammer", Vector3i(3, 3, 0)), "would hang out of the bag")
	s.build = Draft.bought(s.build, "x:power")
	assert_true(s.move("x:power", Vector3i(0, 2, 0)), "a Whetstone right above the hammer")
	assert_true("x:power" in Draft.neighbours(s.build, "w:hammer"))
	assert_true(absf(Draft.boosts(s.build, "w:hammer")[1] - 1.2) < 0.001, "+20% damage from the touching Whetstone")
	s.build = Draft.bought(s.build, "x:banner")
	assert_true(s.move("x:banner", Vector3i(3, 3, 0)), "a Banner in the hammer's row")
	assert_eq(Draft.boosts(s.build, "w:hammer")[0], 2, "counts as one level more")
	assert_eq(Draft.boosts(s.build, "s:ember_field")[0], 1, "a hand is in no banner row")
	s.build = Draft.bought(s.build, "x:haste")
	assert_true(s.move("x:haste", Vector3i(4, 0, 0)), "a Battery right under the RMB hand")
	assert_true("x:haste" in Draft.neighbours(s.build, "s:ember_field"), "a hand touches the cells under it")
	assert_true("s:ember_field" in Draft.neighbours(s.build, "x:haste"))
	assert_true(absf(Draft.boosts(s.build, "s:ember_field")[2] - 0.88) < 0.001, "-12% cooldown")
	s.build = Draft.bought(s.build, "w:rocket")
	assert_eq(Draft.in_hand(s.build, 0), "w:rocket", "the empty LMB hand")
	var spot := Draft.at_of(s.build, "w:hammer")
	assert_true(s.swap("w:hammer", "w:rocket"), "dropped on a full hand: they trade places")
	assert_eq(Draft.in_hand(s.build, 0), "w:hammer")
	assert_eq(Draft.at_of(s.build, "w:rocket"), spot)
	assert_false(s.swap("w:rocket", "s:ember_field"), "an L does not fit a bar's spot on the bottom row")
	var gold := s.gold
	assert_true(s.sell("x:banner"))
	assert_eq(s.gold, gold + Draft.cost("x:banner") / 2, "selling pays half back")
	assert_false(Draft.bag_of(s.build).at.has("x:banner"))
	assert_eq(Draft.sanitize(s.build), s.build)

## A build placed by hand: id -> [level, Vector3i spot].
static func _placed(spots: Dictionary, rows := Draft.BAG_ROWS) -> Dictionary:
	var b := {Draft.BAG: {"rows": rows, "at": {}}}
	for id: String in spots:
		b[id] = spots[id][0]
		b[Draft.BAG].at[id] = spots[id][1]
	var clean := Draft.sanitize(b)
	assert(clean == b, "every spot is legal")
	return b

func test_stars_turn_with_the_item() -> void:
	assert_eq(Draft.stars("s:x", Vector3i(0, 0, 0)), [Vector2i(1, 0), Vector2i(2, 1)] as Array[Vector2i], "an L: its notch and its tip")
	assert_eq(Draft.stars("w:x", Vector3i(1, 0, 0)), [Vector2i(0, 0), Vector2i(4, 0)] as Array[Vector2i], "a bar: both ends")
	assert_eq(Draft.stars("w:x", Vector3i(0, 0, 1)), [Vector2i(0, -1), Vector2i(0, 3)] as Array[Vector2i], "stood up: above and below")
	assert_eq(Draft.stars("x:power", Vector3i(0, 0, 0)), [] as Array[Vector2i], "supports have no stars")
	assert_eq(Draft.stars("s:x", Draft.hand_spot(0)), [] as Array[Vector2i], "nor anything in a hand")
	for id in Draft.SKILLS:
		assert_true(Draft.GIFTS.has("s:" + id), id + " gives something")
	for id in Draft.WEAPONS:
		assert_true(Draft.GIFTS.has("w:" + id), id + " gives something")
	for gift: String in Draft.GIFTS.values():
		assert_true(Draft.GIFT_TEXT.has(gift), gift)

func test_a_star_links_both_ways() -> void:
	var b := _placed({"s:hook": [1, Draft.hand_spot(1)], "s:ember_field": [1, Vector3i(0, 1, 0)], "w:slingshot": [1, Vector3i(1, 1, 0)]})
	assert_eq(Draft.linked(b, "s:ember_field"), ["w:slingshot"] as Array[String], "the Ember Field's notch star is on the slingshot")
	assert_eq(Draft.linked(b, "w:slingshot"), ["s:ember_field"] as Array[String], "and the link goes both ways")
	assert_eq(Draft.gifts_to(b, "w:slingshot"), ["burn"] as Array[String])
	assert_eq(Draft.gifts_to(b, "s:ember_field"), ["cd"] as Array[String])
	assert_true(absf(Draft.boosts(b, "s:ember_field")[2] - (1.0 - Draft.GIFT_COOLDOWN)) < 0.001, "a number gift folds into boosts")
	var apart := _placed({"s:ember_field": [1, Vector3i(0, 1, 0)], "w:slingshot": [1, Vector3i(2, 0, 0)]})
	assert_eq(Draft.linked(apart, "w:slingshot"), [] as Array[String], "touching is not enough: a star has to land on it")
	var hand := _placed({"s:lightning_bolt": [1, Draft.hand_spot(0)], "w:hammer": [1, Vector3i(0, 0, 1)]})
	assert_eq(Draft.linked(hand, "w:hammer"), ["s:lightning_bolt"] as Array[String], "a star right under a hand links to it")
	assert_eq(Draft.gifts_to(hand, "s:lightning_bolt"), ["dmg"] as Array[String])
	assert_true(absf(Draft.boosts(hand, "s:lightning_bolt")[1] - (1.0 + Draft.GIFT_DAMAGE)) < 0.001)

func test_gifts_go_off_on_cast() -> void:
	var p := Player.new()
	p.hero = Hero.bonker()
	p.init_loadout()
	# Arrow Rain's notch star on the slingshot (Volley); the slingshot's end star on the turned Ember Field (Burn)
	p.apply_build(_placed({"s:arrow_rain": [1, Vector3i(0, 1, 0)], "w:slingshot": [1, Vector3i(1, 1, 0)],
		"s:ember_field": [1, Vector3i(3, 0, 2)]}))
	assert_eq(p._gifts["w:slingshot"].size(), 2, "volley and burn")
	assert_false(p.hero.kindling)
	p.auto_cd.fill(5.0)
	var rain := p._auto_ids.find("s:arrow_rain")
	var sling := p._auto_ids.find("w:slingshot")
	p._item_cast("s:arrow_rain", p.auto_spells[rain], Vector2.RIGHT, Vector2.ZERO, 1)
	assert_eq(p.auto_cd[sling], 0.0, "Volley: the slingshot fires with the Arrow Rain")
	p._item_cast("w:slingshot", p.auto_spells[sling], Vector2.RIGHT, Vector2.ZERO, 2)
	assert_eq(p.auto_cd[rain], 5.0, "a volleyed shot sets nothing else off (no loops)")
	assert_true(p.hero.kindling, "Burn: the slingshot's hits burn for a while")
	p.free()

func test_grunt_hits_show_what_a_level_buys() -> void:
	var hp := Draft.GRUNT_HP * Draft.CREEP_HP_BASE
	var dmg: float = Draft.WEAPONS["hammer"][0]
	assert_eq(Draft.grunt_hits("w:hammer", 0), "Grunt: %d hits" % ceili(hp / dmg), "a new item: its Lv 1 count")
	assert_eq(Draft.grunt_hits("w:hammer", 1), "Grunt: %d > %d hits" % [ceili(hp / dmg), ceili(hp / (dmg * Draft.LEVEL_DAMAGE[1]))])
	assert_eq(Draft.grunt_hits("p:vampire", 0), "", "no hits for a passive")
	assert_gt(Draft.creep_hp_mult(1), 1.0, "creeps take more hits than before")

func test_rows_are_bought() -> void:
	var s := Draft.Shop.new()
	s.gold = 100
	for n in Draft.ROW_COSTS.size():
		assert_true(s.buy_row())
	assert_eq(Draft.rows_of(s.build), Draft.BAG_ROWS + Draft.ROW_COSTS.size())
	assert_eq(s.row_cost(), -1, "as big as it gets")
	assert_false(s.buy_row())
	var spent := 0
	for c: int in Draft.ROW_COSTS:
		spent += c
	assert_eq(s.gold, 100 - spent)

func test_level_and_passive_caps() -> void:
	assert_false(Draft.can_take({"w:hammer": 3}, "w:hammer"))
	var full := {"p:vampire": 1, "p:glass": 1, "p:tide": 1}
	assert_false(Draft.can_take(full, "p:stalk"), "three passives at most")
	assert_false(Draft.can_take(full, "p:vampire"), "passives have one level")

func test_sanitize_drops_what_a_shop_never_sells() -> void:
	var at := {"w:hammer": Vector3i(0, 0, 0), "w:rocket": Vector3i(1, 0, 1), "x:hp": Vector3i(3, 2, 0), "x:swift": Vector3i(9, 0, 0)}
	var dirty := {"w:hammer": 99, "w:rocket": 1, "x:hp": 2, "x:swift": 1, "x:armor": 1, "x:nope": 1, "p:vampire": "lots", 7: 1,
		Draft.BAG: {"rows": 99, "at": at}}
	var clean := Draft.sanitize(dirty)
	assert_eq(clean.get("w:hammer"), 3)
	assert_eq(clean.get("x:hp"), 2)
	assert_false(clean.has("w:rocket"), "overlaps the hammer")
	assert_false(clean.has("x:swift"), "outside the bag")
	assert_false(clean.has("x:armor"), "not in the bag at all")
	assert_eq(Draft.rows_of(clean), Draft.BAG_ROWS + Draft.ROW_COSTS.size())
	assert_eq(Draft.sanitize({Draft.BAG: "junk", "x:hp": 1}), {Draft.BAG: {"rows": Draft.BAG_ROWS, "at": {}}})
	var hands := Draft.sanitize({"s:hook": 1, "x:power": 1, "w:hammer": 1,
		Draft.BAG: {"rows": 4, "at": {"s:hook": Draft.hand_spot(1), "x:power": Draft.hand_spot(0), "w:hammer": Vector3i(7, -1, 0)}}})
	assert_true(hands.has("s:hook"), "a skill in a hand is fine")
	assert_false(hands.has("x:power"), "a stat in a hand is not")
	assert_false(hands.has("w:hammer"), "there is no third hand")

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

func test_a_cycle_is_four_creep_rounds_and_a_fight() -> void:
	for n in range(1, 11):
		assert_eq(Draft.is_fight(n), n % 5 == 0, "round %d" % n)
	assert_eq(Draft.cycle_of(5), 1)
	assert_eq(Draft.cycle_of(6), 2)
	assert_eq(Draft.step_of(6), 1)
	assert_gt(Draft.creep_hp_mult(6), Draft.creep_hp_mult(1), "creeps get stronger each cycle")
	assert_gt(Draft.creep_damage_mult(6), Draft.creep_damage_mult(1))
	for n in range(1, 5):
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
		s.build = _bag(["w:hammer", "w:hammer", "w:hammer", "x:hp", "p:vampire"])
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

func test_creep_waves_grow_each_cycle() -> void:
	assert_eq(Draft.creep_wave(6).size(), Draft.creep_wave(1).size() + Draft.CREEP_EXTRA_PER_CYCLE)
	assert_eq(Draft.creep_wave(101).size(), Draft.creep_wave(1).size() + Draft.CREEP_EXTRA_MAX)
	assert_eq(Draft.creep_wave(1).size(), Draft.CREEP_WAVES[0].size(), "the table is not grown in place")

func test_build_shapes_the_fighter() -> void:
	var plain := Player.new()
	plain.hero = Hero.bonker()
	plain.init_loadout()
	var p := Player.new()
	p.hero = Hero.bonker()
	p.init_loadout()
	var b := _bag(["w:hammer", "w:hammer", "s:ember_field", "u:meteor", "p:vampire", "x:hp", "x:hp", "s:lightning_bolt"], 5)
	assert_eq(Draft.auto_items(b), ["s:lightning_bolt"] as Array[String])
	p.apply_build(b)
	assert_eq(p.max_hp, plain.max_hp + 50)
	assert_true(p.spells[1] is EmberField)
	assert_true(p.spells[Player.ULT_SLOT] is Meteor)
	assert_eq(p.hero.lifesteal, 0.25)
	assert_true(p.weapons[0] != null and p.weapons[0].permanent() and p.weapon_active(0))
	assert_eq(p.weapons[0].damage, roundi(Draft.WEAPONS["hammer"][0] * Draft.boosts(b, "w:hammer")[1]))
	assert_eq(p.auto_spells.size(), 1)
	assert_true(p.auto_spells[0] is LightningBolt)
	assert_eq(Hero.bonker().lifesteal, 0.0, "the shared Bonker is untouched")
	var lmb := _bag([Draft.HOOK, "s:lightning_bolt", "w:hammer"], 4)   # the Hook takes RMB, the bolt LMB, the hammer neither
	assert_eq(Draft.in_hand(lmb, 0), "s:lightning_bolt", "a skill can take the LMB hand")
	p.apply_build(lmb)
	assert_true(p.spells[0] is LightningBolt, "and then it is the basic attack")
	assert_true(p.weapons[0] == null)
	assert_true(p.auto_spells[0] is FsWeapon, "the hammer fires by itself now")
	p.apply_build({})
	assert_eq(p.max_hp, plain.max_hp, "an empty build is the plain Bonker again")
	assert_true(p.spells[1] is Hook and p.spells.size() == 2 and p.weapons[0] == null and p.auto_spells.is_empty())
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
