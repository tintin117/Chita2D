class_name ExtractionHud extends Control
## What the Extraction mode shows: the phase clock and team totals, your loot and the quests, the extraction / shrine
## bar, an arrow to the nearest zone, the ground markers (Marks) and the minimap overlay. Rivals are on none of them.

const GOLD := Color(1.0, 0.82, 0.3)
const RELIC := Color(0.8, 0.5, 1.0)
const ZONE := Color(0.35, 1.0, 0.55)
const MONSTER := Color(1.0, 0.35, 0.3)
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
	var gathering := raid.phase == Extraction.Phase.GATHER
	var left: float = raid.arena._time_left
	var t := ceili(left) if left != INF else 0
	var box := Rect2(Vector2(roundf((view.x - PLATE.x) / 2.0), 12), PLATE)
	ArenaUi.plate(self, box)
	_text(box.position + Vector2(18, 34), "GATHER" if gathering else "EXTRACT", ZONE if raid.zones_open() else ArenaUi.INK, 20)
	draw_string(ArenaUi.DISPLAY, box.position + Vector2(0, 37), "%d:%02d" % [t / 60, t % 60], HORIZONTAL_ALIGNMENT_CENTER, PLATE.x, 32, ArenaUi.INK)
	_text(box.position + Vector2(PLATE.x - 128, 34), "Truce" if gathering else "No respawns", ArenaUi.MUTED, 16, 110, HORIZONTAL_ALIGNMENT_RIGHT)
	var each := PLATE.x / raid.team_total
	for team in raid.team_total:
		_text(Vector2(box.position.x + team * each, box.end.y + 20), "%s %d%s" % [Extraction.TEAM_NAMES[team],
			raid.team_value(raid.banked, team), " (you)" if team == me.team else ""],
			Player.TEAM_COLORS[team], 16, each, HORIZONTAL_ALIGNMENT_CENTER)
	var event := _event_line()
	if event != "":
		_text(Vector2(box.position.x - 100, box.end.y + 44), event, MONSTER, 18, PLATE.x + 200, HORIZONTAL_ALIGNMENT_CENTER)
	_draw_status(view, me)
	_draw_bar(view, me)
	if not gathering and not raid.out.has(me.peer_id):
		_arrow(view, me, Extraction._nearest(me.global_position, raid.zones), "Extract" if raid.zones_open() else "Zone (closed)", ZONE)
	if _monster_up() and not raid.out.has(me.peer_id):
		_arrow(view, me, _monster_at(), "Behemoth", MONSTER)

## An arrow round the screen centre toward something far away.
func _arrow(view: Vector2, me: Player, at: Vector2, label: String, color: Color) -> void:
	var to := at - me.global_position
	if to.length() <= 600.0:
		return
	var dir := to.normalized()
	var tip := view / 2.0 + dir * minf(view.y * 0.36, 300.0)
	draw_colored_polygon(PackedVector2Array([tip, tip - dir * 24.0 + dir.orthogonal() * 12.0, tip - dir * 24.0 - dir.orthogonal() * 12.0]), color)
	_text(tip - dir * 44.0 - Vector2(60, -6), "%s %dm" % [label, int(to.length() / WorldMap.TILE)], color, 16, 120, HORIZONTAL_ALIGNMENT_CENTER)

## The Behemoth is announced (the last seconds of gathering) or alive.
func _monster_up() -> bool:
	if raid.phase == Extraction.Phase.GATHER:
		return raid.arena._time_left <= Extraction.PHASE_WARNING
	return raid.phase == Extraction.Phase.EXTRACT and (raid.horde.monster == null or not raid.horde.monster.down)

func _monster_at() -> Vector2:
	return raid.horde.monster.position if raid.horde.monster else raid.lair

func _event_line() -> String:
	var pile := ExtractionHorde.DROP_PIECES * ExtractionHorde.DROP_VALUE
	if raid.phase == Extraction.Phase.GATHER:
		return "A Behemoth wakes when the truce ends (hoard %d)" % pile if _monster_up() else ""
	var boss := raid.horde.monster
	if boss == null:
		return ""
	var line := "Behemoth slain: grab its hoard" if boss.down else "BEHEMOTH %d / %d   hoard %d" % [boss.hp, boss.max_hp, pile]
	if raid.horde.loose and not raid.horde.open:
		line += "   |   Extraction opening"
	if raid.horde.loose:
		line += "   |   Horde: %d chasing" % raid.horde.chasing()
	return line + "   |   Extract with a rival: +%d each" % ExtractionHorde.ESCORT_BONUS

## Bottom left: your loot and what is left to do.
func _draw_status(view: Vector2, me: Player) -> void:
	var box := Rect2(12, view.y - 142, 250, 130)
	ArenaUi.plate(self, box)
	var id := me.peer_id
	_text(box.position + Vector2(16, 28), "Carrying %d" % raid.carried.get(id, 0), GOLD, 20)
	_text(box.position + Vector2(16, 52), "Team carrying %d" % raid.team_value(raid.carried, me.team), ArenaUi.INK)
	var shrines := raid.shrines.filter(func(s: Dictionary) -> bool: return s.owner < 0).size()
	var bounties := raid.camps.filter(func(c: Dictionary) -> bool: return c.bounty and c.left > 0).size()
	var loose := raid.loot.values().filter(func(e: Dictionary) -> bool: return e.relic).size()
	_text(box.position + Vector2(16, 76), "Bounty camps left %d  (+%d)" % [bounties, Extraction.CAMP_REWARD], ArenaUi.MUTED)
	_text(box.position + Vector2(16, 96), "Open shrines %d  (+%d)" % [shrines, Extraction.HOLD_REWARD], ArenaUi.MUTED)
	if raid.relics.has(id):
		_text(box.position + Vector2(16, 118), "RELIC: take it to your base", RELIC)
	else:
		_text(box.position + Vector2(16, 118), "Loose relics %d  (+%d)" % [loose, Extraction.RELIC_REWARD], ArenaUi.MUTED)

func _draw_bar(view: Vector2, me: Player) -> void:
	var id := me.peer_id
	var label := ""
	var fill := -1.0
	var color := ZONE
	if raid.out.has(id):
		label = "Extracted with your loot. Watching." if raid.out[id] == "extracted" else "Down for good: your loot is on the ground."
	elif raid.progress.has(id):
		label = "Extracting..."
		fill = raid.progress[id] / Extraction.EXTRACT_STAY
	elif not me.down:
		for site in raid.shrines:
			if site.owner < 0 and site.pos.distance_to(me.global_position) <= Extraction.SITE_RADIUS:
				label = "Holding the shrine"
				fill = site.progress.get(me.team, 0.0) / Extraction.HOLD_STAY
				color = Player.TEAM_COLORS[me.team]
	if label == "":
		return
	var at := Vector2(view.x / 2.0 - 160, view.y * 0.7)
	_text(at - Vector2(40, 8), label, ArenaUi.INK, 20, 400, HORIZONTAL_ALIGNMENT_CENTER)
	if fill >= 0.0:
		draw_rect(Rect2(at, Vector2(320, 12)), ArenaUi.NIGHT)
		draw_rect(Rect2(at, Vector2(320 * clampf(fill, 0.0, 1.0), 12)), color)

## The minimap overlay (Minimap.overlay): objectives, loot and your team.
func draw_minimap(canvas: Control, mm: Minimap) -> void:
	var me := _me()
	if me == null:
		return
	for team in raid.bases.size():
		canvas.draw_arc(mm._to_mini(raid.bases[team]), 7.0, 0.0, TAU, 20, Player.TEAM_COLORS[team], 3.0 if team == me.team else 1.5)
	for camp in raid.camps:
		if camp.left > 0:
			canvas.draw_circle(mm._to_mini(camp.pos), 4.0 if camp.bounty else 2.5, GOLD if camp.bounty else Color(0.9, 0.2, 0.15))
	for site in raid.shrines:
		var p := mm._to_mini(site.pos)
		canvas.draw_rect(Rect2(p - Vector2(4, 4), Vector2(8, 8)), Color.WHITE if site.owner < 0 else Player.TEAM_COLORS[site.owner])
	for entry: Dictionary in raid.loot.values():
		canvas.draw_circle(mm._to_mini(entry.pos), 3.5 if entry.relic else 1.5, RELIC if entry.relic else Color(0.5, 0.3, 0.0))
	for zone in raid.zones:
		var p := mm._to_mini(zone)
		var open := raid.zones_open()
		canvas.draw_arc(p, 9.0 + (2.0 * sin(Time.get_ticks_msec() * 0.006) if open else 0.0), 0.0, TAU, 24, Color(ZONE, 1.0 if open else 0.5), 3.0)
	for c: ExtractionCreep in raid.creeps.values():
		if c.kind == "chaser" and not c.down:
			canvas.draw_circle(mm._to_mini(c.position), 1.8, MONSTER)
	if _monster_up():
		var p := mm._to_mini(_monster_at())
		canvas.draw_circle(p, 7.0, MONSTER)
		canvas.draw_arc(p, 11.0 + 2.0 * sin(Time.get_ticks_msec() * 0.008), 0.0, TAU, 24, MONSTER, 2.0)
	for pl: Player in raid.arena._players.values():
		if pl.team == me.team and not pl.down:
			var p := mm._to_mini(pl.global_position)
			canvas.draw_circle(p, 3.0, Color.WHITE if pl == me else Player.TEAM_COLORS[pl.team])
			canvas.draw_arc(p, 5.0, 0.0, TAU, 16, Color.BLACK, 1.5)

## World-space markers under the units: bases, zones, shrines and the loot on the ground.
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

	func _draw() -> void:
		for team in raid.bases.size():
			_ring(raid.bases[team], Extraction.BASE_RADIUS, Color(Player.TEAM_COLORS[team], 0.7), 0.08)
			_label(raid.bases[team] + Vector2(0, -Extraction.BASE_RADIUS - 8), "%s BASE" % Extraction.TEAM_NAMES[team], Player.TEAM_COLORS[team])
		var open := raid.zones_open()
		for zone in raid.zones:
			_ring(zone, Extraction.ZONE_RADIUS, Color(ZONE, 1.0 if open else 0.35), 0.2 if open else 0.05, 6.0)
			_label(zone + Vector2(0, -Extraction.ZONE_RADIUS - 8), "EXTRACTION" if open else "Extraction (opens after the horde)", ZONE)
		var warned: bool = raid.phase == Extraction.Phase.GATHER and raid.arena._time_left <= Extraction.PHASE_WARNING
		if warned or (raid.phase == Extraction.Phase.EXTRACT and (raid.horde.monster == null or not raid.horde.monster.down)):
			_ring(raid.lair, ExtractionHorde.GATHER_RADIUS, Color(MONSTER, 0.4), 0.04)
			_label(raid.lair + Vector2(0, -ExtractionHorde.GATHER_RADIUS - 8), "BEHEMOTH LAIR", MONSTER, 24)
		for id: int in raid.progress:
			var p: Player = raid.arena._players.get(id)
			if p:
				draw_arc(p.position + Vector2(0, 14), 34.0, -PI / 2.0, -PI / 2.0 + TAU * clampf(raid.progress[id] / Extraction.EXTRACT_STAY, 0.0, 1.0), 40, ZONE, 7.0)
		for site in raid.shrines:
			var color: Color = Color.WHITE if site.owner < 0 else Player.TEAM_COLORS[site.owner]
			_ring(site.pos, Extraction.SITE_RADIUS, Color(color, 0.6 if site.owner < 0 else 0.3), 0.06)
			_label(site.pos + Vector2(0, -Extraction.SITE_RADIUS - 8), "Shrine" if site.owner < 0 else "Shrine taken", color)
			var row := 0
			for team: int in site.progress:
				if site.owner < 0:
					draw_arc(site.pos, Extraction.SITE_RADIUS - 10.0 - row * 9.0, -PI / 2.0, -PI / 2.0 + TAU * clampf(site.progress[team] / Extraction.HOLD_STAY, 0.0, 1.0), 48, Player.TEAM_COLORS[team], 6.0)
					row += 1
		for entry: Dictionary in raid.loot.values():
			var at: Vector2 = entry.pos + Vector2(0, 14)
			var color := RELIC if entry.relic else GOLD
			var r := 18.0 if entry.relic else clampf(8.0 + entry.value * 0.08, 8.0, 18.0)
			var pts := PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r * 0.6), at + Vector2(-r, 0)])
			draw_colored_polygon(pts, color)
			pts.append(pts[0])
			draw_polyline(pts, Color.BLACK if entry.team < 0 else Player.TEAM_COLORS[entry.team], 2.0 if entry.team < 0 else 5.0)
			_label(at + Vector2(0, r + 18), "RELIC" if entry.relic else str(entry.value), color, 14)
		for id: int in raid.relics:
			var p: Player = raid.arena._players.get(id)
			if p and not p.down:
				_ring(p.position + Vector2(0, 14), 28.0, RELIC, 0.2)
