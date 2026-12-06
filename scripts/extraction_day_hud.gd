class_name ExtractionDayHud extends Control
## The day camp's HUD: the daylight clock, the camp's stock, today's checklist, what you wear and ate, and the prompt
## for whatever you stand at.

const PLATE := Vector2(420, 56)
const CHIP := 64.0

var day: ExtractionDay

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE

func _process(_delta: float) -> void:
	queue_redraw()

func _text(at: Vector2, text: String, color: Color, px := 16, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string_outline(ArenaUi.BODY, at, text, align, width, px, 4, Color(0, 0, 0, 0.8))
	draw_string(ArenaUi.BODY, at, text, align, width, px, color)

func _draw() -> void:
	var me := day.me() if day else null
	if me == null or day.phase == ExtractionDay.Phase.WAIT:
		return
	var view := get_viewport_rect().size
	var left: float = day.arena._time_left
	var t := ceili(left) if left != INF else 0
	var box := Rect2(Vector2(roundf((view.x - PLATE.x) / 2.0), 10), PLATE)
	ArenaUi.plate(self, box)
	_text(box.position + Vector2(18, 34), "DAY %d" % day.camp.day, ArenaUi.INK, 20)
	draw_string(ArenaUi.DISPLAY, box.position + Vector2(0, 37), "%d:%02d" % [t / 60, t % 60], HORIZONTAL_ALIGNMENT_CENTER, PLATE.x, 32,
		ArenaUi.SUN if t > ExtractionDay.BOT_TO_PORTAL else ArenaUi.DANGER)
	var sun := Rect2(box.position.x + 10, box.end.y + 4, PLATE.x - 20, 6)
	draw_rect(sun, ArenaUi.NIGHT)
	var gone := clampf(1.0 - t / ExtractionRules.DAY_SECONDS, 0.0, 1.0)
	draw_circle(Vector2(sun.position.x + sun.size.x * gone, sun.get_center().y), 8.0, Color(1.0, 0.82, 0.3).lerp(Color(0.7, 0.6, 1.0), gone))
	_draw_stock(view, box.end.y + 18)
	_draw_list(view, me)
	_draw_you(view, me)
	_draw_prompt(view, me)

func _draw_stock(view: Vector2, y: float) -> void:
	var kinds := ExtractionRules.KINDS
	var x := roundf((view.x - CHIP * kinds.size()) / 2.0)
	ArenaUi.plate(self, Rect2(x - 6, y, CHIP * kinds.size() + 12, 28), 0.85)
	for i in kinds.size():
		var kind: String = kinds[i]
		var at := Vector2(x + i * CHIP, y + 20)
		StatusIcons.glyph(self, kind, at + Vector2(12, -6), 8.0, ExtractionRules.COLORS[kind])
		_text(at + Vector2(26, 0), str(day.camp.stock[kind]), ArenaUi.INK if day.camp.stock[kind] > 0 else ArenaUi.MUTED, 16)

## Right side: what is worth doing before night.
func _draw_list(view: Vector2, me: Player) -> void:
	var camp := day.camp
	var items: Array = []   # [text, done]
	var ripe := 0
	var dry := 0
	var empty := 0
	for i in camp.plots.size():
		var job := day.plot_job(i, day.crop)
		if job.is_empty():
			continue
		match job[0]:
			"harvest": ripe += 1
			"water": dry += 1
			"plant": empty += 1
	# [icon, what is left to do]; finished jobs leave the list instead of being ticked off in words
	var seeds: int = camp.stock.seed
	if ripe:
		items.append(["veg", "Harvest  %d" % ripe])
	if dry:
		items.append(["splash", "Water  %d" % dry])
	if empty:
		items.append(["seed", "Plant  %d" % empty if seeds else "No seeds"])
	var everyone: Array = day.arena._players.keys()
	var fed := everyone.size() - ExtractionRules.unfed(camp, everyone).size()
	var covered := fed + ExtractionRules.servings(camp) >= everyone.size()
	if fed < everyone.size():
		items.append(["meat", "Supper  %d / %d" % [fed, everyone.size()]])
	if ExtractionRules.member(camp, me.peer_id).meal == "":
		items.append(["heart", "Eat"])
	var affordable := ExtractionRules.BUILDINGS.keys().filter(func(id: String) -> bool:
		return ExtractionRules.refusal(camp, ["build", id]) == "").size()
	if affordable:
		items.append(["hammer", "Build  %d" % affordable])
	var warn := "Not enough food!" if not covered else ("Hungry last night!" if camp.hungry > 0 else "")
	if items.is_empty() and warn == "":
		return
	var box := Rect2(view.x - 196, 108, 184, 20 + items.size() * 26 + (30 if warn != "" else 0))
	ArenaUi.plate(self, box, 0.85)
	var y := 34.0
	for item: Array in items:
		StatusIcons.glyph(self, item[0], box.position + Vector2(24, y - 6), 8.0, ExtractionRules.COLORS.get(item[0], ArenaUi.INK))
		_text(box.position + Vector2(42, y), item[1], ArenaUi.INK, 16)
		y += 26.0
	if warn != "":
		_text(box.position + Vector2(16, y + 2), warn, ArenaUi.DANGER, 16)

## Bottom left: what you take into the night.
func _draw_you(view: Vector2, me: Player) -> void:
	var record := ExtractionRules.member(day.camp, me.peer_id)
	# gear slots as icons (lit in the item's colour when worn), the meal, then max health
	var box := Rect2(12, view.y - 74, 236, 62)
	ArenaUi.plate(self, box)
	var glyphs := {"weapon": "sword", "armor": "shield", "trinket": "ring"}
	var x := 30.0
	for slot: String in Item.SLOTS:
		var tier: int = record.gear[slot]
		var c := box.position + Vector2(x, 31)
		draw_circle(c, 17.0, Color(0, 0, 0, 0.45))
		StatusIcons.glyph(self, glyphs.get(slot, "sword"), c, 10.0, ExtractionRules.gear_item(slot, tier).color() if tier else Color(ArenaUi.MUTED, 0.45))
		if tier > 1:
			_text(c + Vector2(6, 16), str(tier), ArenaUi.INK, 14)
		x += 40.0
	var meal: String = record.meal
	StatusIcons.glyph(self, "meat", box.position + Vector2(x, 31), 10.0, ArenaUi.MOSS if meal else Color(ArenaUi.MUTED, 0.45))
	StatusIcons.glyph(self, "heart", box.position + Vector2(x + 36, 31), 8.0, Color(0.9, 0.3, 0.3))
	_text(box.position + Vector2(x + 48, 37), str(me.max_hp), ArenaUi.INK, 16)

## Above the hero panel: what the work key would do here.
func _draw_prompt(view: Vector2, me: Player) -> void:
	if day.panel or day.phase != ExtractionDay.Phase.DAY:
		return
	var lines: Array = []   # [text, color]
	var fill := -1.0
	var plot := day.plot_near(me.global_position)
	var station := day.station_near(me.global_position)
	if me.global_position.distance_to(day.portal_at()) <= ExtractionDay.PORTAL_RADIUS:
		lines.append(["At the portal: %d of %d ready" % [day.humans_in_portal(), day.humans().size()], ArenaUi.INK])
		fill = day.portal_time / ExtractionDay.PORTAL_HOLD
	elif plot >= 0:
		var state: Dictionary = day.camp.plots[plot]
		var job := day.plot_job(plot, day.crop)
		if job.is_empty():
			lines.append(["%s: watered, growing" % ExtractionRules.CROPS[state.crop].name, ArenaUi.MUTED])
		else:
			var crop: Dictionary = ExtractionRules.CROPS[state.crop if state.crop else day.crop]
			var why := ExtractionRules.refusal(day.camp, job)
			var verb := "%s %s" % [job[0], crop.name.to_lower()]
			lines.append(["Hold E: %s" % verb if why == "" else "%s: %s" % [verb.capitalize(), why], ArenaUi.INK if why == "" else ArenaUi.DANGER])
			if job[0] == "plant":
				lines.append(["Q: change crop  (%d %s, %d %s)" % [crop.nights, "day" if crop.nights == 1 else "days", crop.amount,
					ExtractionRules.NAMES[crop.kind].to_lower()], ArenaUi.MUTED])
			if day.held > 0.0:
				fill = day.held / ExtractionDay.ACT_TIME[job[0]]
	elif station != "":
		var built := ExtractionRules.level(day.camp, station) > 0
		lines.append(["E: %s%s" % ["" if built else "build the ", ExtractionRules.BUILDINGS[station].name], ArenaUi.INK])
	var y := view.y - 176.0
	if fill >= 0.0:
		var bar := Rect2(view.x / 2.0 - 120, y, 240, 10)
		draw_rect(bar, ArenaUi.NIGHT)
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(fill, 0.0, 1.0), bar.size.y)), ArenaUi.MOSS)
		y -= 10.0
	for i in range(lines.size() - 1, -1, -1):
		_text(Vector2(view.x / 2.0 - 250, y), lines[i][0], lines[i][1], 20, 500, HORIZONTAL_ALIGNMENT_CENTER)
		y -= 24.0
