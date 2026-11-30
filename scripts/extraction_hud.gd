class_name ExtractionHud extends Control
## What an Extraction night shows: the clock, the threat bar and tomorrow's supper, your pack, the gate / gathering /
## revive bar, arrows to the gate, the Demon and fallen teammates, the ground markers (Marks) and the minimap overlay.

const GATE := Color(0.35, 1.0, 0.55)
const MONSTER := Color(1.0, 0.35, 0.3)
const STIR := Color(1.0, 0.7, 0.25)
const CALM := Color(0.55, 0.75, 0.55)
const PLATE := Vector2(380, 56)

var raid: Extraction

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE

func _process(_delta: float) -> void:
	queue_redraw()

func _me() -> Player:
	return raid.arena._players.get(Net.local_id()) if raid else null

func _text(at: Vector2, text: String, color: Color, px := 16, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string_outline(ArenaUi.BODY, at, text, align, width, px, 4, Color(0, 0, 0, 0.8))
	draw_string(ArenaUi.BODY, at, text, align, width, px, color)

func _draw() -> void:
	var me := _me()
	if me == null or raid.phase == Extraction.Phase.WAIT:
		return
	var view := get_viewport_rect().size
	var left: float = raid.arena._time_left
	var t := ceili(left) if left != INF else 0
	var box := Rect2(Vector2(roundf((view.x - PLATE.x) / 2.0), 12), PLATE)
	ArenaUi.plate(self, box)
	_text(box.position + Vector2(18, 34), "NIGHT %d" % raid.camp.day, ArenaUi.INK, 20)
	draw_string(ArenaUi.DISPLAY, box.position + Vector2(0, 37), "%d:%02d" % [t / 60, t % 60], HORIZONTAL_ALIGNMENT_CENTER, PLATE.x, 32, ArenaUi.INK)
	_text(box.position + Vector2(PLATE.x - 128, 34), "until dawn", ArenaUi.MUTED, 16, 110, HORIZONTAL_ALIGNMENT_RIGHT)
	_draw_threat(Rect2(box.position.x, box.end.y + 6, PLATE.x, 18))
	var need: int = raid.arena._players.size()
	var secured := raid.suppers()
	_text(Vector2(box.position.x - 160, box.end.y + 46), "Tomorrow's supper: the camp can feed %d of %d   |   raw food in packs %d" % [
		mini(secured, need), need, raid.team_carrying("veg") + raid.team_carrying("meat")],
		GATE if secured >= need else STIR, 18, PLATE.x + 320, HORIZONTAL_ALIGNMENT_CENTER)
	_draw_pack(view, me)
	_draw_bar(view, me)
	if raid.out.has(me.peer_id):
		return
	_arrow(view, me, raid.gate, "Gate", GATE)
	var boss := raid.horde.monster
	if boss and not boss.down:
		_arrow(view, me, boss.position, "Demon", MONSTER)
	for p: Player in raid.arena._players.values():
		if p != me and p.down and not raid.out.has(p.peer_id):
			_arrow(view, me, p.global_position, "Help %s" % p.display_name, STIR)

func _draw_threat(bar: Rect2) -> void:
	var share := raid.threat / Extraction.THREAT_MAX
	var color := MONSTER if raid.horde.awake else (STIR if raid.threat >= Extraction.THREAT_STIR else CALM)
	var label := "THE DEMON IS AWAKE" if raid.horde.awake else ("Something stirs" if raid.threat >= Extraction.THREAT_STIR else "The Demon sleeps")
	if raid.horde.monster and raid.horde.monster.down:
		label = "The Demon is slain, its horde is not"
	draw_rect(bar, ArenaUi.NIGHT)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * share, bar.size.y)), Color(color, 0.75))
	var mark := bar.position.x + bar.size.x * Extraction.THREAT_STIR / Extraction.THREAT_MAX
	draw_line(Vector2(mark, bar.position.y), Vector2(mark, bar.end.y), ArenaUi.INK, 2.0)
	draw_rect(bar, Color.BLACK, false, 2.0)
	_text(Vector2(bar.position.x, bar.end.y - 4), label, ArenaUi.INK, 14, bar.size.x, HORIZONTAL_ALIGNMENT_CENTER)

## An arrow round the screen centre toward something far away.
func _arrow(view: Vector2, me: Player, at: Vector2, label: String, color: Color) -> void:
	var to := at - me.global_position
	if to.length() <= 600.0:
		return
	var dir := to.normalized()
	var tip := view / 2.0 + dir * minf(view.y * 0.36, 300.0)
	draw_colored_polygon(PackedVector2Array([tip, tip - dir * 24.0 + dir.orthogonal() * 12.0, tip - dir * 24.0 - dir.orthogonal() * 12.0]), color)
	_text(tip - dir * 44.0 - Vector2(80, -6), "%s %dm" % [label, int(to.length() / WorldMap.TILE)], color, 16, 160, HORIZONTAL_ALIGNMENT_CENTER)

## Bottom left: what is in your pack.
func _draw_pack(view: Vector2, me: Player) -> void:
	var box := Rect2(12, view.y - 138, 260, 126)
	ArenaUi.plate(self, box)
	var pack: Dictionary = raid.carried.get(me.peer_id, {})
	var full := raid.room(me.peer_id) <= 0
	_text(box.position + Vector2(16, 28), "Pack %d / %d%s" % [ExtractionRules.total(pack), raid.capacity(), "  FULL" if full else ""],
		STIR if full else ArenaUi.INK, 20)
	for i in ExtractionRules.KINDS.size():
		var kind: String = ExtractionRules.KINDS[i]
		var have: int = pack.get(kind, 0)
		_text(box.position + Vector2(16 + (i / 4) * 124, 52 + (i % 4) * 21),
			"%s %d" % [ExtractionRules.NAMES[kind] if kind != "veg" else "Veg", have],
			ExtractionRules.COLORS[kind] if have else ArenaUi.MUTED, 16)

func _draw_bar(view: Vector2, me: Player) -> void:
	var id := me.peer_id
	var label := ""
	var fill := -1.0
	var color := GATE
	if raid.out.has(id):
		label = "Home safe. Watching the others."
	elif me.down:
		label = "Down. A teammate can pull you up."
		if raid.reviving.has(id):
			label = "Hold on..."
			fill = raid.reviving[id] / Extraction.REVIVE_TIME
	else:
		for other: int in raid.reviving:
			var body: Player = raid.arena._players.get(other)
			if body and raid.rescue_spot(body.global_position).distance_to(me.global_position) <= Extraction.REVIVE_RADIUS:
				label = "Pulling %s up" % body.display_name
				fill = raid.reviving[other] / Extraction.REVIVE_TIME
		if label == "" and raid.in_gate(me.global_position):
			if raid.sealed_for() > 0.0:
				label = "The gate is sealed for %d s" % ceili(raid.sealed_for())
			else:
				label = "Holding the way home (%d inside)" % raid.gate_users().size()
				fill = raid.charge / Extraction.GATE_HOLD
		elif label == "" and raid.gathering.has(id):
			var kind: String = raid.nodes[raid.gathering[id].node].kind
			label = "Gathering %s" % ExtractionRules.NAMES[kind].to_lower()
			fill = raid.gathering[id].t / Extraction.GATHER_TIME
			color = ExtractionRules.COLORS[kind]
		elif label == "" and raid.room(id) <= 0 and raid.node_for(id) >= 0:
			label = "Your pack is full: take it home"
	if label == "":
		return
	var at := Vector2(view.x / 2.0 - 160, view.y * 0.7)
	_text(at - Vector2(40, 8), label, ArenaUi.INK, 20, 400, HORIZONTAL_ALIGNMENT_CENTER)
	if fill >= 0.0:
		draw_rect(Rect2(at, Vector2(320, 12)), ArenaUi.NIGHT)
		draw_rect(Rect2(at, Vector2(320 * clampf(fill, 0.0, 1.0), 12)), color)

## The minimap overlay (Minimap.overlay): the gate, what is left to gather, creeps and the team.
func draw_minimap(canvas: Control, mm: Minimap) -> void:
	var me := _me()
	if me == null:
		return
	for camp in raid.camps:
		canvas.draw_arc(mm._to_mini(camp.pos), 5.0, 0.0, TAU, 16, Color(0.9, 0.2, 0.15, 0.7), 1.5)
	for node in raid.nodes:
		if node.left > 0:
			canvas.draw_circle(mm._to_mini(node.pos), 2.5, ExtractionRules.COLORS[node.kind])
	for entry: Dictionary in raid.loot.values():
		canvas.draw_circle(mm._to_mini(entry.pos), 1.5, ExtractionRules.COLORS[entry.kind])
	var p := mm._to_mini(raid.gate)
	canvas.draw_arc(p, 9.0 + (2.0 * sin(Time.get_ticks_msec() * 0.006) if raid.charge > 0.0 else 0.0), 0.0, TAU, 24, GATE, 3.0)
	for c: ExtractionCreep in raid.creeps.values():
		if c.kind == "chaser" and not c.down:
			canvas.draw_circle(mm._to_mini(c.position), 1.8, MONSTER)
	var boss := raid.horde.monster
	if boss == null:
		canvas.draw_arc(mm._to_mini(raid.lair), 7.0, 0.0, TAU, 20, Color(MONSTER, 0.5), 2.0)
	elif not boss.down:
		var at := mm._to_mini(boss.position)
		canvas.draw_circle(at, 7.0, MONSTER)
		canvas.draw_arc(at, 11.0 + 2.0 * sin(Time.get_ticks_msec() * 0.008), 0.0, TAU, 24, MONSTER, 2.0)
	for pl: Player in raid.arena._players.values():
		if raid.out.has(pl.peer_id):
			continue
		var at := mm._to_mini(pl.global_position)
		canvas.draw_circle(at, 3.0, STIR if pl.down else (Color.WHITE if pl == me else Player.TEAM_COLORS[pl.team]))
		canvas.draw_arc(at, 5.0, 0.0, TAU, 16, Color.BLACK, 1.5)

## World-space markers under the units: the gate, the lair, resource nodes, piles on the ground and the fallen.
class Marks extends Node2D:
	var raid: Extraction

	func _ready() -> void:
		z_index = -5   # over the ground (-10), under everything that y-sorts

	func _process(_delta: float) -> void:
		queue_redraw()

	func _label(at: Vector2, text: String, color: Color, px := 18) -> void:
		draw_string_outline(ArenaUi.BODY, at - Vector2(100, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 200, px, 4, Color(0, 0, 0, 0.8))
		draw_string(ArenaUi.BODY, at - Vector2(100, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 200, px, color)

	func _ring(at: Vector2, radius: float, color: Color, fill: float, width := 4.0) -> void:
		draw_circle(at, radius, Color(color, fill))
		draw_arc(at, radius, 0.0, TAU, 48, color, width)

	func _arc(at: Vector2, radius: float, share: float, color: Color) -> void:
		draw_arc(at, radius, -PI / 2.0, -PI / 2.0 + TAU * clampf(share, 0.0, 1.0), 48, color, 7.0)

	func _draw() -> void:
		var open := raid.sealed_for() <= 0.0
		_ring(raid.gate, Extraction.GATE_RADIUS, Color(ExtractionHud.GATE, 1.0 if open else 0.35), 0.15 if open else 0.05, 6.0)
		_label(raid.gate + Vector2(0, -Extraction.GATE_RADIUS - 8), "THE WAY HOME" if open else "The way home (sealed)", ExtractionHud.GATE)
		_arc(raid.gate, Extraction.GATE_RADIUS - 14.0, raid.charge / Extraction.GATE_HOLD, ExtractionHud.GATE)
		if not raid.horde.awake:
			_ring(raid.lair, 260.0, Color(ExtractionHud.MONSTER, 0.4), 0.04)
			_label(raid.lair + Vector2(0, -268), "Something sleeps here", ExtractionHud.MONSTER)
		for node in raid.nodes:
			if node.left <= 0:
				continue
			var at: Vector2 = node.pos + Vector2(0, 14)
			var color: Color = ExtractionRules.COLORS[node.kind]
			_ring(at, Extraction.GATHER_RADIUS, Color(color, 0.45), 0.07, 2.0)
			_label(at + Vector2(0, 44), "%s %d" % [ExtractionRules.NAMES[node.kind], node.left], color, 16)
		for entry: Dictionary in raid.loot.values():
			var at: Vector2 = entry.pos + Vector2(0, 14)
			var color: Color = ExtractionRules.COLORS[entry.kind]
			var pts := PackedVector2Array([at + Vector2(0, -12), at + Vector2(12, 0), at + Vector2(0, 8), at + Vector2(-12, 0)])
			draw_colored_polygon(pts, color)
			pts.append(pts[0])
			draw_polyline(pts, Color.BLACK, 2.0)
			_label(at + Vector2(0, 28), str(entry.amount), color, 14)
		for id: int in raid.arena._players:
			var p: Player = raid.arena._players[id]
			if raid.out.has(id):
				continue
			if p.down:
				var at := raid.rescue_spot(p.position) + Vector2(0, 14)
				_ring(at, Extraction.REVIVE_RADIUS, Color(ExtractionHud.STIR, 0.8), 0.08)
				_arc(at, Extraction.REVIVE_RADIUS - 10.0, raid.reviving.get(id, 0.0) / Extraction.REVIVE_TIME, ExtractionHud.STIR)
			elif raid.gathering.has(id):
				var g: Dictionary = raid.gathering[id]
				_arc(p.position + Vector2(0, 14), 34.0, g.t / Extraction.GATHER_TIME, ExtractionRules.COLORS[raid.nodes[g.node].kind])
