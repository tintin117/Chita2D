class_name ExtractionDayView extends RefCounted
## What the day camp looks like: the buildings (or their staked-out sites), the crop field, the campfire, the portal and
## the sky that turns to evening. Visuals only; ExtractionDay owns the state. Nodes go under the map so they y-sort.

const SKY: Array[Color] = [Color(1.0, 0.93, 0.86), Color.WHITE, Color.WHITE, Color(1.0, 0.8, 0.62), Color(0.62, 0.55, 0.78)]
const SKY_AT: Array[float] = [0.0, 0.18, 0.62, 0.84, 1.0]   ## share of the day gone

var day: ExtractionDay
var stations := {}   ## id -> Station
var plots: Array[Plot] = []

func build() -> void:
	var map := day.map
	for id: String in ExtractionDay.STATIONS:
		var node := Station.new()
		node.day = day
		node.id = id
		node.position = day.station_at(id)
		map.add_child(node)
		stations[id] = node
	var portal := Portal.new()
	portal.day = day
	portal.position = day.portal_at()
	map.add_child(portal)
	var fire := Campfire.new()
	fire.position = day.origin
	map.add_child(fire)
	for prop: Array in [["stock.png", Vector2(-590, -50), 1.8], ["planter.png", Vector2(-150, -250), 1.7],
			["well.png", Vector2(250, -60), 1.8], ["stall.png", Vector2(-480, -150), 1.4], ["stock.png", Vector2(260, -300), 1.5]]:
		var s := grounded(load(ExtractionDay.ART + "market_square/" + prop[0]), prop[2])
		s.position = day.origin + prop[1]
		map.add_child(s)
	var sky := Daylight.new()
	sky.day = day
	map.add_child(sky)
	refresh()

## Plots appear as the field grows.
func refresh() -> void:
	while plots.size() < day.camp.plots.size():
		var node := Plot.new()
		node.day = day
		node.index = plots.size()
		node.position = day.plot_at(node.index)
		day.map.add_child(node)
		plots.append(node)
	for node in plots:
		node.queue_redraw()
	for node: Station in stations.values():
		node.refresh()

## An isometric picture standing on its node's position: the ground sits a quarter of the picture up from its bottom.
static func grounded(texture: Texture2D, scale: float) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = texture
	s.scale = Vector2.ONE * scale
	s.offset = Vector2(0, -texture.get_height() * 0.28)
	return s

static func text(canvas: CanvasItem, at: Vector2, line: String, color: Color, px := 18) -> void:
	canvas.draw_string_outline(ArenaUi.BODY, at - Vector2(150, 0), line, HORIZONTAL_ALIGNMENT_CENTER, 300, px, 5, Color(0, 0, 0, 0.85))
	canvas.draw_string(ArenaUi.BODY, at - Vector2(150, 0), line, HORIZONTAL_ALIGNMENT_CENTER, 300, px, color)

## One building: staked ground until it is built, then its picture, name and level.
class Station extends Node2D:
	var day: ExtractionDay
	var id := ""
	var _art: Node2D
	var _sign := Sign.new()

	func _ready() -> void:
		var info: Dictionary = ExtractionDay.STATIONS[id]
		var body := StaticBody2D.new()
		body.collision_layer = 1 | Player.WALL_MASK
		body.collision_mask = 0
		var shape := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = info.solid
		shape.shape = circle
		shape.position = Vector2(0, -8)
		body.add_child(shape)
		add_child(body)
		if info.art != "":
			_art = ExtractionDayView.grounded(load(ExtractionDay.ART + info.art), info.scale)
		else:   # the ward: a ring of standing stones
			_art = Node2D.new()
			for k in 5:
				var stone := WorldMap._iso_sprite([64, 65, 68][k % 3], info.scale * 0.8)
				stone.position = Vector2.from_angle(k * TAU / 5.0) * Vector2(52, 30)
				_art.add_child(stone)
			_art.y_sort_enabled = true
		add_child(_art)
		_sign.station = self
		_sign.z_index = 40
		add_child(_sign)
		refresh()

	func refresh() -> void:
		var built := ExtractionRules.level(day.camp, id) > 0
		if _art:
			_art.visible = built
		queue_redraw()
		_sign.queue_redraw()

	func _draw() -> void:
		if ExtractionRules.level(day.camp, id) > 0:
			return
		var r: float = ExtractionDay.STATIONS[id].solid
		var pts := PackedVector2Array([Vector2(0, -r * 0.6), Vector2(r, 0), Vector2(0, r * 0.6), Vector2(-r, 0)])
		draw_colored_polygon(pts, Color(0.45, 0.3, 0.2, 0.55))
		for i in 4:
			draw_dashed_line(pts[i], pts[(i + 1) % 4], Color(0.95, 0.85, 0.6, 0.8), 3.0, 10.0)
			draw_rect(Rect2(pts[i] + Vector2(-4, -22), Vector2(8, 26)), Color(0.4, 0.26, 0.15))

	class Sign extends Node2D:
		var station: Station

		func _draw() -> void:
			var info: Dictionary = ExtractionRules.BUILDINGS[station.id]
			var level := ExtractionRules.level(station.day.camp, station.id)
			var top: float = -ExtractionDay.STATIONS[station.id].solid - 20.0
			if level > 0 and station._art is Sprite2D:
				var s := station._art as Sprite2D
				top = (s.offset.y - s.texture.get_height() / 2.0) * s.scale.y - 6.0
			ExtractionDayView.text(self, Vector2(0, top), info.name, ArenaUi.SUN if level > 0 else ArenaUi.MUTED)
			for i in level:   # level pips; an unbuilt station shows a faint hammer instead
				draw_circle(Vector2((i - (level - 1) / 2.0) * 16.0, top + 12.0), 5.0, ArenaUi.GOLD)
			if level == 0:
				StatusIcons.glyph(self, "hammer", Vector2(0, top + 14.0), 7.0, Color(ArenaUi.MUTED, 0.8))
			if level < ExtractionRules.MAX_LEVEL and ExtractionRules.can_pay(station.day.camp, ExtractionRules.build_cost(station.day.camp, station.id)):
				StatusIcons.glyph(self, "up", Vector2(0, top - 26.0), 9.0, ArenaUi.MOSS)   # affordable: a green arrow over it

## One square of the field.
class Plot extends Node2D:
	static var _textures := {}   ## kept: a texture only drawn, never held, is freed before it reaches the screen
	var day: ExtractionDay
	var index := 0

	func _ready() -> void:
		z_index = -4   # on the ground (-10), under everybody
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func _process(_delta: float) -> void:
		if ExtractionRules.ripe(day.camp.plots[index]):
			queue_redraw()   # the ripe marker bobs

	func _tile(tile: int, at: Vector2, scale: float, tint := Color.WHITE) -> void:
		if not _textures.has(tile):
			_textures[tile] = load(WorldMap.ISO % tile)
		var tex: Texture2D = _textures[tile]
		draw_texture_rect(tex, Rect2(at - Vector2(16, 20) * scale, Vector2(32, 32) * scale), false, tint)

	func _draw() -> void:
		var plot: Dictionary = day.camp.plots[index]
		_tile(25, Vector2(0, 8), 3.0, Color(0.62, 0.66, 0.95) if plot.watered else Color.WHITE)
		if plot.crop == "":
			return
		var info: Dictionary = ExtractionRules.CROPS[plot.crop]
		if not ExtractionRules.ripe(plot):
			var grown: float = (plot.age + 1.0) / (info.nights + 1.0)
			for at: Vector2 in [Vector2(-20, 0), Vector2(20, 0), Vector2(0, 11)]:
				_tile(45, at, 0.8 + grown, Color(1.0, 1.1, 1.0))
			return
		for at: Vector2 in [Vector2(-22, -2), Vector2(22, -2), Vector2(0, 12)]:
			match plot.crop:
				"pumpkin":
					draw_circle(at + Vector2(0, -6), 13.0, Color(0.15, 0.08, 0.05))
					draw_circle(at + Vector2(0, -6), 11.0, Color(0.95, 0.52, 0.12))
					draw_arc(at + Vector2(0, -6), 6.0, -PI / 2.0, PI / 2.0, 10, Color(0.75, 0.35, 0.08), 2.0)
					draw_rect(Rect2(at + Vector2(-2, -22), Vector2(4, 7)), Color(0.3, 0.55, 0.2))
				"moonherb":
					_tile(44, at, 1.7, Color(0.9, 1.0, 1.35))
				_:
					_tile(41, at, 1.6)
		var bob := sin(Time.get_ticks_msec() * 0.006 + index) * 4.0
		draw_circle(Vector2(0, -50 + bob), 9.0, Color(0, 0, 0, 0.7))
		draw_circle(Vector2(0, -50 + bob), 6.0, ExtractionRules.COLORS[info.kind])

class Campfire extends Node2D:
	var _flame := Sprite2D.new()
	var _t := 0.0

	func _ready() -> void:
		var logs := WorldMap._iso_sprite(49, 2.4)
		add_child(logs)
		_flame.texture = preload("res://assets/tiny_swords/fx/Fire_01.png")
		_flame.hframes = 8
		_flame.scale = Vector2.ONE * 1.6
		_flame.position = Vector2(0, -34)
		_flame.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(_flame)

	func _process(delta: float) -> void:
		_t += delta
		_flame.frame = int(_t * 10.0) % 8

## The way to the wilds, east of the camp.
class Portal extends Node2D:
	var day: ExtractionDay

	func _ready() -> void:
		var art := ExtractionDayView.grounded(preload("res://assets/isometric_tileset/forest_shrine/portal.png"), 1.8)
		art.show_behind_parent = true
		add_child(art)
		var mark := Node2D.new()
		mark.z_index = 40
		mark.draw.connect(func() -> void:
			ExtractionDayView.text(mark, Vector2(0, -210), "TO THE WILDS", Color(0.6, 0.85, 1.0), 20))
		add_child(mark)

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.004)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.55))
		draw_circle(Vector2.ZERO, ExtractionDay.PORTAL_RADIUS, Color(0.35, 0.6, 1.0, 0.1 + 0.08 * pulse))
		draw_arc(Vector2.ZERO, ExtractionDay.PORTAL_RADIUS, 0.0, TAU, 48, Color(0.5, 0.75, 1.0, 0.8), 4.0)
		draw_arc(Vector2.ZERO, ExtractionDay.PORTAL_RADIUS - 12.0, -PI / 2.0,
			-PI / 2.0 + TAU * clampf(day.portal_time / ExtractionDay.PORTAL_HOLD, 0.0, 1.0), 48, Color.WHITE, 8.0)

## Morning light to evening, over the length of the day.
class Daylight extends CanvasModulate:
	var day: ExtractionDay

	func _process(_delta: float) -> void:
		if day.phase == ExtractionDay.Phase.DUSK:
			color = color.lerp(Color(0.2, 0.22, 0.4), 0.04)
			return
		var left: float = day.arena._time_left
		var gone := 0.0 if left == INF else clampf(1.0 - left / ExtractionRules.DAY_SECONDS, 0.0, 1.0)
		for i in range(1, SKY_AT.size()):
			if gone <= SKY_AT[i]:
				color = SKY[i - 1].lerp(SKY[i], inverse_lerp(SKY_AT[i - 1], SKY_AT[i], gone))
				return
