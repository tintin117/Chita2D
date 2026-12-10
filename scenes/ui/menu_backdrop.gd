class_name MenuBackdrop extends Node2D
## The live arena behind the main menu: the real level, with a few heroes standing at its spawns.
## show_arena() cross-fades to another one, so picking an arena previews it.

const FADE := 0.25
const HERO_SIZE := 2.0   ## bigger than in a match: here they are the poster, not a unit

var frame := Rect2(560, 70, 680, 560):   ## where the level is fitted, in screen px
	set(v):
		frame = v
		if _pic:
			_pic.position = v.position
			_pic.size = v.size
		if _view:
			_fit(_view)

var _view: WorldMap
var _pic: TextureRect   ## the arena as a baked picture (assets/ui/menu/arenas/home_N.jpg): no level to build, so no lag
var _arena := -1
var _cache := {}      ## arena index -> built level, so coming back to one costs nothing
var _order: Array[int] = []
const CACHE_MAX := 3

func show_arena(index: int) -> void:
	if index == _arena:
		return
	_arena = index
	var baked := "res://assets/ui/menu/arenas/home_%d.jpg" % index
	if ResourceLoader.exists(baked):
		if _view:
			_view.visible = false
			_view.process_mode = Node.PROCESS_MODE_DISABLED
		if _pic == null:
			_pic = TextureRect.new()
			_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			_pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_pic.position = frame.position
			_pic.size = frame.size
			add_child(_pic)
		_pic.texture = load(baked)
		_pic.visible = true
		return
	if _pic:
		_pic.visible = false
	var old := _view
	if _cache.has(index):
		_view = _cache[index]
		_view.visible = true
		_view.process_mode = Node.PROCESS_MODE_INHERIT
		_fit(_view)
		_swap(old)
		return
	_view = Arenas.create(index)
	_cache[index] = _view
	_order.append(index)
	add_child(_view)
	_view.generate_arena(Arenas.info(index).scene == "")   # the Colosseum draws itself only when built; painted levels already show
	if _view.get("skin") == "desert":
		DesertSkin.apply(_view)   # painted levels skip their visuals here, but the menu should show the dressed map
	var spots := _view.spawn_points
	var heroes := Hero.all()
	for i in 4:
		var at := spots[i * 2 + (i % 2)].lerp(_view.spawn_point, 0.25)
		var s := AnimatedSprite2D.new()
		var dirs: Array[SpriteFrames] = heroes[(i * 3 + index) % heroes.size()].dir_frames(Player.COLORS[i])
		s.sprite_frames = dirs[1]
		s.scale = Vector2.ONE * Player.SPRITE_SCALE * HERO_SIZE
		s.offset = Vector2(0, -16)
		s.position = at
		_view.add_child(s)
		s.play("idle")
		SheetFrames.face(s, dirs, _view.spawn_point - at)
	_fit(_view)
	_swap(old)
	while _order.size() > CACHE_MAX:   # keep only the few most recent levels in memory
		var gone: int = _order.pop_front()
		if _cache[gone] != _view and _cache[gone] != old:
			_cache[gone].queue_free()
			_cache.erase(gone)
		else:
			_order.append(gone)
			break

## Fades the new level in over `old`, then parks `old`: hidden and not processed.
func _swap(old: WorldMap) -> void:
	if old == null or old == _view:
		return
	_view.modulate.a = 0.0
	var t := create_tween()
	t.tween_property(_view, "modulate:a", 1.0, FADE)
	t.tween_callback(func() -> void:
		old.visible = false
		old.process_mode = Node.PROCESS_MODE_DISABLED)

## Scales and centres `view` so its ground fills `frame`.
func _fit(view: WorldMap) -> void:
	var area := Rect2(view.spawn_point, Vector2.ZERO)
	if view.colosseum:
		area = Rect2(view.colosseum.to_world(Colosseum.FLOOR.position), Colosseum.FLOOR.size * Colosseum.S)
	else:
		var ground: TileMapLayer = view.get_node("Ground")
		for c in ground.get_used_cells():
			area = area.expand(ground.transform * ground.map_to_local(c))
	var k := minf(frame.size.x / area.size.x, frame.size.y / area.size.y)
	view.scale = Vector2.ONE * k
	view.position = frame.get_center() - area.get_center() * k
