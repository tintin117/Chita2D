@tool
extends McpTestSuite
## Fighting terrain (scripts/world/terrain.gd): what each feature does to a hero standing in it.

func suite_name() -> String:
	return "terrain"

func _hero(at: Vector2) -> Player:
	var p := Player.new()
	track(p)
	p.position = at - Vector2(0, 14)   # feet on `at`
	return p

func after_each() -> void:
	Terrain.clear()

func test_areas_are_floor_ellipses() -> void:
	Terrain.clear()
	Terrain.add("sand", Vector2.ZERO, 100.0)
	assert_false(Terrain.at(Vector2(90, 0), "sand").is_empty(), "inside across")
	assert_true(Terrain.at(Vector2(0, 60), "sand").is_empty(), "half as deep as wide, like the tiles")
	assert_true(Terrain.at(Vector2(90, 0), "fire").is_empty(), "only its own kind")
	Terrain.clear()

func test_reeds_hide_from_far_foes_until_you_attack() -> void:
	Terrain.clear()
	Terrain.add("reeds", Vector2.ZERO, 80.0)
	var hider := _hero(Vector2.ZERO)
	var far := _hero(Vector2(400, 0))
	var near := _hero(Vector2(120, 0))
	assert_true(hider.in_reeds())
	assert_true(hider.hidden_from(far), "unseen from across the map")
	assert_false(hider.hidden_from(near), "seen up close")
	hider._shown_left = Terrain.REVEAL   # what a cast or a hit sets
	assert_false(hider.hidden_from(far), "attacking gives you away")
	hider._tick_status(Terrain.REVEAL + 0.01)
	assert_true(hider.hidden_from(far), "and you fade back in")
	Terrain.clear()

func test_quicksand_slows_and_springs_heal_and_fire_burns() -> void:
	Terrain.clear()
	Terrain.add("sand", Vector2.ZERO, 80.0)
	Terrain.add("spring", Vector2(1000, 0), 60.0)
	Terrain.add("fire", Vector2(2000, 0), 50.0)
	var p := _hero(Vector2.ZERO)
	var base := p._speed_mult()
	p._tick_terrain(0.016)
	p._tick_slows(0.0)
	assert_true(p._speed_mult() < base, "quicksand slows")
	var h := _hero(Vector2(1000, 0))
	h.hp = 50
	h.max_hp = 100
	h._tick_terrain(Terrain.FIRE_TICK + 0.01)
	assert_gt(h.hp, 50, "a spring heals")
	var f := _hero(Vector2(2000, 0))
	f._tick_terrain(Terrain.FIRE_TICK + 0.01)
	assert_gt(f.burn, 0, "fire lights you")
	Terrain.clear()

func test_geysers_launch_who_stands_on_them_when_they_blow() -> void:
	Terrain.clear()
	Terrain.add("geyser", Vector2.ZERO, 60.0)
	var g: Dictionary = Terrain.features[0]
	Terrain.clock = Terrain.GEYSER_PERIOD - 0.5
	assert_gt(Terrain.warning(g), 0.0, "it rumbles before it blows")
	var p := _hero(Vector2(20, 0))
	p._tick_terrain(0.016)
	assert_eq(p.knock, Vector2.ZERO, "nothing yet")
	Terrain.clock = Terrain.GEYSER_PERIOD + 0.01
	p._tick_terrain(0.016)
	assert_gt(p.knock.x, Terrain.GEYSER_KNOCK * 0.9, "launched away from the vent")
	Terrain.clear()
