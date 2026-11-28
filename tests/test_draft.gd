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

func test_buying_levels_up_and_swaps() -> void:
	var b := Draft.bought({}, "w:hammer")
	assert_eq(b, {"w:hammer": 1})
	b = Draft.bought(b, "w:hammer")
	assert_eq(b["w:hammer"], 2)
	assert_eq(Draft.replaces(b, "w:rocket"), "w:hammer")
	b = Draft.bought(b, "w:rocket")
	assert_eq(b, {"w:rocket": 1}, "one weapon: the new one throws the old away, level and all")
	assert_eq(Draft.level_of({}, Draft.HOOK), 1, "everyone starts with the Hook")
	assert_eq(Draft.bought({}, Draft.HOOK), {Draft.HOOK: 2}, "so buying it levels it")
	assert_eq(Draft.replaces({}, "s:ember_field"), Draft.HOOK)

func test_level_and_passive_caps() -> void:
	assert_false(Draft.can_take({"w:hammer": 3}, "w:hammer"))
	var full := {"p:vampire": 1, "p:glass": 1, "p:tide": 1}
	assert_false(Draft.can_take(full, "p:stalk"), "three passives at most")
	assert_false(Draft.can_take(full, "p:vampire"), "passives have one level")

func test_sanitize_drops_what_a_shop_never_sells() -> void:
	var dirty := {"w:hammer": 99, "w:rocket": 1, "x:hp": 2, "x:nope": 1, "p:vampire": "lots", 7: 1}
	assert_eq(Draft.sanitize(dirty), {"w:hammer": 3, "x:hp": 2})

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

func test_locked_offers_survive_the_next_roll() -> void:
	var s := Draft.Shop.new()
	s.rng.seed = 3
	s.roll()
	var kept := s.offers.duplicate()
	s.locked = true
	s.roll()
	assert_eq(s.offers, kept)
	assert_false(s.locked, "a lock lasts one roll")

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
	assert_eq(DraftRounds.placement_points(0, 4), 0, "first out scores nothing")
	assert_eq(DraftRounds.placement_points(3, 4), 4, "winner: three outlasted and the bonus")

func test_build_shapes_the_fighter() -> void:
	var plain := Player.new()
	plain.hero = Hero.bonker()
	plain.init_loadout()
	var p := Player.new()
	p.hero = Hero.bonker()
	p.init_loadout()
	p.apply_build({"w:hammer": 2, "s:ember_field": 1, "u:meteor": 1, "p:vampire": 1, "x:hp": 2, "x:power": 1})
	assert_eq(p.max_hp, plain.max_hp + 50)
	assert_true(p.spells[1] is EmberField)
	assert_true(p.spells[Player.ULT_SLOT] is Meteor)
	assert_eq(p.hero.lifesteal, 0.25)
	assert_true(p.weapons[0] != null and p.weapons[0].permanent() and p.weapon_active(0))
	assert_eq(p.weapons[0].damage, roundi(Draft.WEAPONS["hammer"][0] * Draft.LEVEL_DAMAGE[1] * 1.12))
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
