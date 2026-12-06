@tool
extends McpTestSuite
## The modifier store's stacking rules (scripts/modifiers.gd).

func suite_name() -> String:
	return "modifiers"

func test_refresh_keeps_the_longer_timer() -> void:
	var m := Modifiers.new()
	m.add("weak", 2.0)
	m.add("weak", 0.5)
	assert_eq(m.left("weak"), 2.0, "a shorter one never cuts a longer one")
	m.add("weak", 3.0)
	assert_eq(m.left("weak"), 3.0)

func test_replace_takes_the_new_timer() -> void:
	var m := Modifiers.new()
	m.add("parry", 2.0)
	m.add("parry", 0.5)
	assert_eq(m.left("parry"), 0.5)

func test_count_stacks_up_to_the_cap() -> void:
	var m := Modifiers.new()
	for i in 5:
		m.add("stagger", 0.0)
	assert_eq(m.stacks("stagger"), 3, "Stagger caps at 3")
	m.tick(Modifiers.def("stagger").secs + 0.01)
	assert_false(m.has("stagger"), "falls off after its time without a fresh hit")

func test_one_hold_at_a_time_then_immunity() -> void:
	var m := Modifiers.new()
	assert_true(m.add("stun", 1.0))
	assert_false(m.add("frozen", 1.0), "no freeze on top of a stun")
	assert_false(m.add("stun", 2.0), "no stun extends a stun")
	m.tick(1.01)
	assert_false(m.has("stun"))
	assert_true(m.has("hold_immune"), "the immunity follows")
	assert_false(m.add("stun", 1.0))
	assert_true(m.add("chrono", 1.0, 1, true), "a forced hold (time stop) ignores it")

func test_blocks_and_hidden() -> void:
	var m := Modifiers.new()
	m.add("spin", 2.0)
	assert_false(m.add("stun", 1.0), "Blade Fury blocks holds")
	assert_false(m.add("hex", 1.0), "and hexes")
	m.add("lives_guard", 1.0)
	assert_false(m.shown().any(func(e: Dictionary) -> bool: return e.id == "lives_guard"), "hidden ones are not drawn")

func test_player_timers_are_views_of_the_store() -> void:
	var p := Player.new()
	track(p)
	p._rooted_left = 2.0
	assert_true(p.rooted() and p.mods.has("rooted"))
	p._rooted_left = 0.0
	assert_false(p.mods.has("rooted"))
	p.burn = 4
	assert_eq(p.mods.stacks("burn"), 4)
