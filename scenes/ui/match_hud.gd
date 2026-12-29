class_name MatchHud extends RefCounted
## Match HUD in the prototype's style: a score plate (your kills | clock + goal | the leader), the event chip top-left,
## a kill feed top-right and the Tab scoreboard. Plates are the see-through slate with the notched corners.

const CU := preload("res://scripts/ui/chita_ui.gd")
const T := preload("res://scripts/ui/chita_theme.gd")

static func outlined(ci: CanvasItem, font: Font, pos: Vector2, s: String, px: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	ci.draw_string_outline(font, pos, s, align, width, px, 4, T.INK)
	ci.draw_string(font, pos, s, align, width, px, col)

static func cap(ci: CanvasItem, at: Vector2, label: String, px := 12, h := 20.0) -> float:
	var w := maxf(24.0, T.DISPLAY.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 14.0)
	var r := Rect2(at, Vector2(w, h))
	ci.draw_rect(r, T.INK)
	ci.draw_rect(r.grow(-2), T.CREAM)
	ci.draw_rect(Rect2(r.position + Vector2(2, h - 5), Vector2(w - 4, 3)), Color("#b9ae8c"))
	ci.draw_string(T.DISPLAY, Vector2(r.position.x, r.position.y + h / 2.0 + (T.DISPLAY.get_ascent(px) - T.DISPLAY.get_descent(px)) / 2.0 - 1.0), label, HORIZONTAL_ALIGNMENT_CENTER, w, px, T.INK)
	return w

class Board extends Control:
	const SCORE := Vector2(364, 76)   ## the prototype's cells: 110 + 128 + 110, plus the plate's own edge
	const PAD := 28.0
	const SIDE := 62.0   ## the side groups are centred this far in from the plate's edges (one 110px cell)
	const SCORE_SCALE := 0.7   ## the score plate is drawn at 70% to leave the top of the screen free
	const SB_W := 520.0
	const SB_ROW := 34.0
	var arena: Node
	var _portraits := {}

	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		mouse_filter = MOUSE_FILTER_IGNORE

	func _process(_delta: float) -> void:
		queue_redraw()

	var _base := Transform2D.IDENTITY   ## the score plate's transform, so the kill bump can scale a number about its own centre
	var _last_mine := -1
	var _bump_at := -1000

	func _crown_mode() -> bool:
		return arena._cm or arena._rounds != null   # both rank by points

	func _ranked() -> Array:
		var ids: Array = arena._players.keys()
		var crown_mode := _crown_mode()
		ids.sort_custom(func(a: int, b: int) -> bool:
			if crown_mode and int(arena._score[a]) != int(arena._score[b]):
				return arena._score[a] > arena._score[b]
			if arena._kills[a] != arena._kills[b]:
				return arena._kills[a] > arena._kills[b]
			if arena._deaths[a] != arena._deaths[b]:
				return arena._deaths[a] < arena._deaths[b]
			return a < b)
		return ids

	func _points(id: int) -> int:
		return int(arena._score[id]) if _crown_mode() else int(arena._kills[id])

	func _goal_text() -> String:
		if arena._cm:
			if not arena.finalists.is_empty():
				return "Hold for 3s" if Net.local_id() in arena.finalists else "Finalists only"
			if arena.final_hunt:
				var lead: int = arena._leader()
				return "HUNT  •  %d to win" % (int(arena._cfg.score_limit) - _points(lead)) if lead != 0 else "FINAL HUNT"
		if arena.survival:
			return arena.survival.status()
		if arena._rounds:
			return arena._rounds.label()
		if arena._tdm:
			return "Team match"
		var goal := int(arena._cfg.score_limit) if arena._cm else int(Net.settings.kill_limit)
		if goal <= 0:
			return ""
		return "First to %d%s" % [goal, " pts" if arena._cm else ""]

	func _draw() -> void:
		var vw := get_viewport_rect().size.x
		if arena._cm and (arena.final_hunt or not arena.finalists.is_empty()):
			var heat := 0.55 + 0.18 * sin(Time.get_ticks_msec() * 0.005)
			var frame := get_viewport_rect()
			draw_rect(frame, Color(1.0, 0.32, 0.06, heat * 0.07))
			draw_rect(frame.grow(-3), Color(1.0, 0.42, 0.09, heat), false, 6.0)
		var plate := Rect2(Vector2(roundf((vw - SCORE.x * SCORE_SCALE) * 0.5), 12), SCORE * SCORE_SCALE)   # where it lands on screen
		draw_set_transform(plate.position, 0.0, Vector2(SCORE_SCALE, SCORE_SCALE))
		_base = Transform2D(0.0, Vector2(SCORE_SCALE, SCORE_SCALE), 0.0, plate.position)
		_draw_score(Rect2(Vector2.ZERO, SCORE))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var below := _draw_event_chip()
		_draw_buffs(plate, plate.end.y + 4.0)
		if Input.is_physical_key_pressed(KEY_TAB):
			_draw_scoreboard(vw)
		else:
			var w := MatchHud.cap(self, Vector2(-100, -100), "Tab")   # measure only
			var label_w := T.TEXT_600.get_string_size("Scores", HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			var x := roundf((vw - (w + 6.0 + label_w)) * 0.5)
			var y := plate.end.y + (46.0 if _has_buffs() else 8.0)
			MatchHud.cap(self, Vector2(x, y), "Tab")
			MatchHud.outlined(self, T.TEXT_600, Vector2(x + w + 6.0, y + 15.0), "Scores", 13, T.MUTED)

	func _has_buffs() -> bool:
		var me: Player = arena._players.get(Net.local_id())
		if not me or me.down:
			return false
		return not OverheadHpBar.entries(me).is_empty() or (arena._rounds != null and arena._rounds.alive(Net.local_id()))

	## An icon and a number side by side, centred on `centre_x`, with a small label centred under them.
	func _group(top_centre: Vector2, icon: Texture2D, icon_px: float, number: String, col: Color, label: String, bump := 1.0) -> void:
		var nw := T.DISPLAY.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
		var gap := 6.0
		var x := top_centre.x - (icon_px + gap + nw) / 2.0
		draw_texture_rect(icon, Rect2(Vector2(x, top_centre.y + 39.0 - 21.0 + (21.0 - icon_px) / 2.0), Vector2(icon_px, icon_px)), false)
		var num_at := Vector2(x + icon_px + gap, top_centre.y + 39.0)
		if bump > 1.0:   # .bump: the number swells in steps and settles
			var mid := num_at + Vector2(nw / 2.0, -11.0)
			draw_set_transform_matrix(_base.translated_local(mid).scaled_local(Vector2(bump, bump)).translated_local(-mid))
			MatchHud.outlined(self, T.DISPLAY, num_at, number, 30, col)
			draw_set_transform_matrix(_base)
		else:
			MatchHud.outlined(self, T.DISPLAY, num_at, number, 30, col)
		MatchHud.outlined(self, T.TEXT_600, Vector2(top_centre.x - 60.0, top_centre.y + SCORE.y - 17.0), label, 12, T.MUTED, HORIZONTAL_ALIGNMENT_CENTER, 120.0)

	func _draw_score(plate: Rect2) -> void:
		CU.draw_plate(self, plate, 1.0)
		var ids := _ranked()
		var me_id := Net.local_id()
		var cy := plate.get_center().y
		# left: your score
		if arena._tdm:
			var scores: Array[int] = arena.team_totals(arena._kills, arena._teams)
			MatchHud.outlined(self, T.DISPLAY, Vector2(plate.position.x + PAD, plate.position.y + 39), str(scores[0]), 30, Player.TEAM_COLORS[0])
			MatchHud.outlined(self, T.DISPLAY, Vector2(plate.end.x - PAD - 80, plate.position.y + 39), str(scores[1]), 30, Player.TEAM_COLORS[1], HORIZONTAL_ALIGNMENT_RIGHT, 80.0)
		else:
			var mine := _points(me_id) if arena._players.has(me_id) else 0
			if _last_mine >= 0 and mine > _last_mine:
				_bump_at = Time.get_ticks_msec()
			_last_mine = mine
			var bk := (Time.get_ticks_msec() - _bump_at) / 250.0
			var bump: float = [1.12, 1.25, 1.12][clampi(int(bk * 3.0), 0, 2)] if bk < 1.0 else 1.0
			_group(Vector2(plate.position.x + SIDE, plate.position.y), ArenaUi.CROWN if arena._cm else ArenaUi.SWORDS, 20.0, str(mine), T.GOLD_HI, "You", bump)
			# right: the leader
			if arena.survival:
				var alive := 0
				for player: Player in arena._players.values():
					if not player.down:
						alive += 1
				_group(Vector2(plate.end.x - SIDE, plate.position.y), ArenaUi.CROWN, 22.0, str(alive), T.CREAM, "Alive")
			elif not ids.is_empty():
				var lead: int = ids[0]
				var lp: Player = arena._players[lead]
				_group(Vector2(plate.end.x - SIDE, plate.position.y), ArenaUi.CROWN, 22.0, str(_points(lead)), T.CREAM, "You lead" if lead == me_id else "%s leads" % lp.display_name)
		# centre: the clock and the goal
		var clock := "--:--"
		if arena._cm and not arena.finalists.is_empty():
			clock = "OT %.1f" % maxf(0.0, arena.OVERTIME_GOAL - arena.overtime_hold)
		elif arena._time_left != INF:
			var t := int(ceil(arena._time_left))
			clock = "%d:%02d" % [t / 60, t % 60]
		MatchHud.outlined(self, T.DISPLAY, Vector2(plate.position.x, plate.position.y + 40), clock, 32, T.CREAM, HORIZONTAL_ALIGNMENT_CENTER, plate.size.x)
		var goal := _goal_text()
		if goal != "":
			MatchHud.outlined(self, T.TEXT_600, Vector2(plate.position.x, plate.end.y - 17), goal, 13, T.GOLD_HI if arena._cm and arena.final_hunt else T.MUTED, HORIZONTAL_ALIGNMENT_CENTER, plate.size.x)

	## The match event, top-left: a pulsing dot and its name in the event's colour.
	func _draw_event_chip() -> float:
		var ev: String = MatchEvent.current
		if ev == MatchEvent.NONE:
			return 12.0
		var col := MatchEvent.color(ev)
		var title := MatchEvent.title(ev)
		var tw := T.DISPLAY.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		var next: int = arena.event_in()
		var when := "%d:%02d" % [next / 60, next % 60] if next >= 0 else ""
		var in_w := T.TEXT_600.get_string_size("in", HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		var when_w := T.TEXT_700.get_string_size(when, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		var extra := (8.0 + in_w + 6.0 + when_w) if next >= 0 else 0.0
		var box := Rect2(12, 12, tw + 52.0 + extra, 38)
		CU.draw_plate(self, box, 1.0)
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.004)
		draw_rect(Rect2(box.position + Vector2(16, 14), Vector2(10, 10)), Color(col, 0.6 + 0.4 * pulse))
		MatchHud.outlined(self, T.DISPLAY, box.position + Vector2(36, 26), title, 16, col)
		if next >= 0:   # "in 0:17": when the next strike lands
			var x := box.position.x + 36.0 + tw + 8.0
			MatchHud.outlined(self, T.TEXT_600, Vector2(x, box.position.y + 26.0), "in", 16, T.CREAM)
			MatchHud.outlined(self, T.TEXT_700, Vector2(x + in_w + 6.0, box.position.y + 26.0), when, 16, T.CREAM)
		return box.end.y

	## Your status bar under the score plate: the same badges as over your head, bigger. Draft gold beside it.
	func _draw_buffs(clock_box: Rect2, top: float) -> void:
		var me: Player = arena._players.get(Net.local_id())
		if not me or me.down:
			return
		var list := OverheadHpBar.entries(me)
		var gold: bool = arena._rounds != null and arena._rounds.alive(Net.local_id())
		if list.is_empty() and not gold:
			return
		var r := 14.0
		var width := maxf(list.size() * (r * 2.0 + 3.0) + 16.0, 0.0) + (84.0 if gold else 0.0)
		var box := Rect2(Vector2(clock_box.get_center().x - width / 2.0, top), Vector2(width, r * 2.0 + 10))
		CU.draw_plate(self, box, 1.0)
		if gold:
			MatchHud.outlined(self, T.DISPLAY, box.position + Vector2(12, box.size.y / 2.0 + 6.0), "%d g" % arena._rounds.shop.gold, 16, T.GOLD)
		var row_w := list.size() * (r * 2.0 + 3.0)
		StatusIcons.row(self, Vector2(box.end.x - 8.0 - row_w / 2.0, box.get_center().y), r, list)

	## Hold Tab: every player, best first (the prototype's .sb).
	func _draw_scoreboard(vw: float) -> void:
		var ids := _ranked()
		var head := 52.0
		var box := Rect2(roundf((vw - SB_W) * 0.5), 130, SB_W, head + ids.size() * SB_ROW + 14.0)
		CU.draw_plate(self, box, 1.0)
		var goal := _goal_text()
		MatchHud.outlined(self, T.DISPLAY, Vector2(box.position.x, box.position.y + 30), goal if goal != "" else "Scores", 18, T.CREAM, HORIZONTAL_ALIGNMENT_CENTER, box.size.x)
		var crown_mode := _crown_mode()
		var c1 := box.end.x - 110.0
		var c2 := box.end.x - 44.0
		MatchHud.outlined(self, T.TEXT_600, Vector2(c1 - 30, box.position.y + head - 8), "Points" if crown_mode else "Kills", 12, T.MUTED, HORIZONTAL_ALIGNMENT_CENTER, 60.0)
		MatchHud.outlined(self, T.TEXT_600, Vector2(c2 - 30, box.position.y + head - 8), "Kills" if crown_mode else "Deaths", 12, T.MUTED, HORIZONTAL_ALIGNMENT_CENTER, 60.0)
		for i in ids.size():
			var id: int = ids[i]
			var p: Player = arena._players[id]
			var row := Rect2(box.position + Vector2(10, head + i * SB_ROW), Vector2(box.size.x - 20, SB_ROW - 3))
			var color: Color = Player.TEAM_COLORS[p.team] if p.team >= 0 else Player.NAME_COLORS[p.player_index % Player.NAME_COLORS.size()]
			if id == Net.local_id():
				draw_rect(row, Color(T.GOLD, 0.16))
				draw_rect(row, T.GOLD, false, 2.0)
			else:
				draw_rect(row, Color(0, 0, 0, 0.22))
			var mid := row.position.y + row.size.y / 2.0
			MatchHud.outlined(self, T.DISPLAY, Vector2(row.position.x + 8, mid + 6), str(i + 1), 16, T.MUTED)
			if not _portraits.has(id) and p.hero != null:
				_portraits[id] = ArenaUi.portrait(p.hero, Player.TEAM_SPRITES[p.team] if p.team >= 0 else Player.COLORS[p.player_index % Player.COLORS.size()])
			if _portraits.has(id):
				draw_texture_rect(_portraits[id], Rect2(row.position + Vector2(36, 3), Vector2(26, 26)), false)
			var nx := row.position.x + 72.0
			MatchHud.outlined(self, T.TEXT_700, Vector2(nx, mid + 6), p.display_name, 17, color, HORIZONTAL_ALIGNMENT_LEFT, 220.0)
			if id == arena._crown:
				var nw := T.TEXT_700.get_string_size(p.display_name, HORIZONTAL_ALIGNMENT_LEFT, 220.0, 17).x
				draw_texture_rect(ArenaUi.CROWN, Rect2(Vector2(nx + nw + 6, mid - 8), Vector2(16, 16)), false)
			var first := str(int(arena._score[id])) if crown_mode else str(arena._kills[id])
			if (arena._rounds and arena._score[id] < 0) or (arena.survival and arena.survival.final and p.down):
				first = "OUT"
			var second := str(arena._kills[id]) if crown_mode else str(arena._deaths[id])
			MatchHud.outlined(self, T.DISPLAY, Vector2(c1 - 30, mid + 7), first, 20, T.GOLD_HI, HORIZONTAL_ALIGNMENT_CENTER, 60.0)
			MatchHud.outlined(self, T.DISPLAY, Vector2(c2 - 30, mid + 7), second, 18, T.MUTED, HORIZONTAL_ALIGNMENT_CENTER, 60.0)

## Top-right feed: [killer] (cause icon) [victim] on slate plates; yours get a gold edge, a drowning a foam edge and a SPLASH tag.
class KillFeed extends Control:
	const LIFE := 6.0
	const LIFE_ME := 8.0
	const MAX := 4
	const W_MAX := 340.0
	const CAUSE_GLYPH := {"fall": "splash", "bomb": "bomb", "meteor": "meteor", "creep": "skull", "reflect": "spikes", "out": "skull"}
	var _lines: Array[Dictionary] = []

	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		mouse_filter = MOUSE_FILTER_IGNORE

	## `killer` "" = nobody credited. `cause` as in Player.fragged ("hit", "fall", ...), or "out" (Draft elimination).
	func add_kill(killer: String, killer_color: Color, victim: String, victim_color: Color, cause: String, bounty := 0, mine := false) -> void:
		_lines.append({"killer": killer, "kc": killer_color, "victim": victim, "vc": victim_color, "cause": cause, "bounty": bounty, "mine": mine, "age": 0.0})
		if _lines.size() > MAX:
			_lines.pop_front()

	func _process(delta: float) -> void:
		for line in _lines:
			line.age += delta
		_lines = _lines.filter(func(line: Dictionary) -> bool: return line.age < (LIFE_ME if line.mine else LIFE))
		queue_redraw()

	func _draw() -> void:
		var vw := get_viewport_rect().size.x
		var y := 12.0
		for i in _lines.size():
			var line: Dictionary = _lines[_lines.size() - 1 - i]
			var life: float = LIFE_ME if line.mine else LIFE
			var alpha := clampf((life - line.age) / 0.6, 0.0, 1.0)
			var pop := clampf(line.age / 0.15, 0.0, 1.0)   # slides in from the right
			var splash: bool = line.cause == "fall"
			var f := T.TEXT_700
			var kw := f.get_string_size(line.killer, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x if line.killer != "" else 0.0
			var vw_name := f.get_string_size(line.victim, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
			var tag_w := (T.DISPLAY.get_string_size("SPLASH", HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 10.0) if splash else 0.0
			var width := 14.0 + tag_w + (kw + 10.0 if kw > 0.0 else 0.0) + 26.0 + vw_name + (50.0 if line.bounty > 0 else 0.0) + 14.0
			var at := Vector2(vw - 12.0 - width + 50.0 * (1.0 - pop), y)
			var box := Rect2(at, Vector2(width, 34))
			CU.draw_plate(self, box, alpha)
			if line.mine:
				draw_rect(box, Color(T.GOLD, alpha), false, 2.0)
			elif splash:
				draw_rect(box, Color(T.FOAM, alpha), false, 2.0)
			var x := at.x + 14.0
			var base := at.y + 23.0
			if splash:
				draw_string(T.DISPLAY, Vector2(x, base - 1.0), "SPLASH", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(T.FOAM, alpha))
				x += tag_w
			if kw > 0.0:
				draw_string(f, Vector2(x, base), line.killer, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(line.kc, alpha))
				x += kw + 10.0
			var icon_c := Vector2(x + 8.0, at.y + 17.0)
			if CAUSE_GLYPH.has(line.cause):
				StatusIcons.glyph(self, CAUSE_GLYPH[line.cause], icon_c, 8.0, Color(T.FOAM if splash else T.CREAM, alpha))
			else:
				draw_texture_rect(ArenaUi.SWORDS, Rect2(icon_c - Vector2(8, 8), Vector2(16, 16)), false, Color(1, 1, 1, alpha))
			x += 26.0
			draw_string(f, Vector2(x, base), line.victim, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(line.vc, alpha))
			if line.bounty > 0:   # killed the king: a crown and the bounty
				x += vw_name + 8.0
				draw_texture_rect(ArenaUi.CROWN, Rect2(Vector2(x, at.y + 9), Vector2(16, 16)), false, Color(1, 1, 1, alpha))
				draw_string(T.DISPLAY, Vector2(x + 20, base), "+%d" % line.bounty, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(T.GOLD, alpha))
			y += 40.0

## The match event's rule, under the event chip (top-left): a plate in the event's colour that slides in, stays SHOW
## seconds, then fades. Players read it before the first drop.
class EventCard extends Control:
	const SHOW := 6.0
	const FADE := 0.7
	const W := 340.0
	var _event := MatchEvent.NONE
	var _age := INF

	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		mouse_filter = MOUSE_FILTER_IGNORE

	func show_event(id: String) -> void:
		_event = id
		_age = 0.0

	func _process(delta: float) -> void:
		if _age < SHOW + FADE:
			_age += delta
			queue_redraw()

	func _draw() -> void:
		if _event == MatchEvent.NONE or _age >= SHOW + FADE:
			return
		var alpha := 1.0 if _age < SHOW else 1.0 - (_age - SHOW) / FADE
		var pop := clampf(_age / 0.3, 0.0, 1.0)
		pop = 1.0 - pow(1.0 - pop, 3.0)   # slides in from the left
		var col := MatchEvent.color(_event)
		var blurb: String = MatchEvent.cfg(_event).blurb
		var font: Font = T.TEXT_600
		var inner := W - 44.0
		var th := font.get_multiline_string_size(blurb, HORIZONTAL_ALIGNMENT_LEFT, inner, 14).y
		var box := Rect2(Vector2(12.0 - (1.0 - pop) * 40.0, 56.0), Vector2(W, th + 24.0))   # chip: y 12..50
		CU.draw_plate(self, box, alpha)
		draw_rect(Rect2(box.position + Vector2(14, 12), Vector2(4, box.size.y - 24)), Color(col, alpha))
		draw_multiline_string(font, box.position + Vector2(28, 12.0 + font.get_ascent(14)), blurb, HORIZONTAL_ALIGNMENT_LEFT, inner, 14, -1, Color(T.CREAM, alpha))

class Results extends Control:
	var title := ""
	var board: Array[Dictionary] = []   ## every player: name, hero, color, kills, deaths, score (-1 = no points), won, me
	var rows: Array[Dictionary] = []
	var next_label := ""
	var proceed: Callable

	func _ready() -> void:
		theme = ArenaUi.THEME
		set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		ArenaUi.scrim(self, 0.82)
		var center := CenterContainer.new()
		center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		add_child(center)
		var panel := ArenaUi.OrnatePanel.new()
		panel.custom_minimum_size.x = 760
		center.add_child(panel)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 8)
		panel.add_child(box)
		var header := HBoxContainer.new()
		header.add_child(ArenaUi.picture(ArenaUi.CROWN, Vector2(48, 48)))
		var winner := ArenaUi.heading(title, 42)
		winner.size_flags_horizontal = SIZE_EXPAND_FILL
		winner.size_flags_vertical = SIZE_SHRINK_CENTER
		winner.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		header.add_child(winner)
		box.add_child(header)
		box.add_child(HSeparator.new())
		for entry in board:
			_add_player(box, entry)
		if not board.is_empty():
			box.add_child(HSeparator.new())
		if not rows.is_empty():
			box.add_child(ArenaUi.heading("Match Awards", 19))
			for i in mini(rows.size(), 3 if board.size() > 6 else rows.size()):   # a full lobby: keep it on one screen
				_add_award(box, rows[i])
		var actions := HBoxContainer.new()
		actions.alignment = BoxContainer.ALIGNMENT_CENTER
		box.add_child(actions)
		var leave := ArenaUi.button("Leave", Net.leave)
		actions.add_child(leave)
		if proceed.is_valid():
			var next := ArenaUi.button(next_label, proceed, true)
			actions.add_child(next)
			ArenaUi.defer_focus(next)
		else:
			actions.add_child(ArenaUi.label("Waiting for the host", 16, ArenaUi.MUTED))
			ArenaUi.defer_focus(leave)

	## One player on the scoreboard: a crown for the winner, the name (gold for you), the hero they played in its own
	## colour, then K / D (and points in Crown mode).
	func _add_player(box: VBoxContainer, e: Dictionary) -> void:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		box.add_child(row)
		if e.won:
			row.add_child(ArenaUi.picture(ArenaUi.CROWN, Vector2(22, 22)))
		else:
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(22, 22)
			row.add_child(gap)
		var who := ArenaUi.label(e.name, 18, ArenaUi.GOLD if e.me else ArenaUi.INK)
		who.size_flags_horizontal = SIZE_EXPAND_FILL
		who.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.add_child(who)
		var hero := ArenaUi.label(e.hero, 18, Color(e.color).lightened(0.25))
		hero.custom_minimum_size.x = 170
		row.add_child(hero)
		var kd := "%d / %d" % [e.kills, e.deaths]
		if int(e.score) >= 0:
			kd = "%d %s   %s" % [e.score, e.get("unit", "pts"), kd]
		var stat := ArenaUi.label(kd, 18, ArenaUi.MUTED)
		stat.custom_minimum_size.x = 150
		stat.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(stat)

	func _add_award(box: VBoxContainer, award: Dictionary) -> void:
		var stripe := PanelContainer.new()
		var tint := StyleBoxFlat.new()
		tint.bg_color = ArenaUi.SLATE
		tint.content_margin_left = 12
		tint.content_margin_right = 12
		tint.content_margin_top = 5
		tint.content_margin_bottom = 5
		stripe.add_theme_stylebox_override("panel", tint)
		box.add_child(stripe)
		var row := HBoxContainer.new()
		stripe.add_child(row)
		var name := ArenaUi.label(award.title, 18, ArenaUi.SUN)
		name.custom_minimum_size.x = 176
		row.add_child(name)
		var player := ArenaUi.label(award.who, 18)
		player.size_flags_horizontal = SIZE_EXPAND_FILL
		player.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.add_child(player)
		var detail := ArenaUi.label(award.detail, 16, ArenaUi.MUTED)
		detail.custom_minimum_size.x = 246
		detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(detail)
