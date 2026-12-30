extends Control
## The end-of-match screen (prototype: #results). The arena dimmed behind a big gold banner that slams in, a ranked
## scoreboard whose rows slide in and count up, award cards that flip in one by one with a rising note each, and
## Main menu / Change hero / Rematch. pvp_match fills the fields below and adds it; set_damage() fills the
## Damage column as every peer reports what its own players dealt.

const T := preload("res://scripts/ui/chita_theme.gd")
const CU := preload("res://scripts/ui/chita_ui.gd")
const CROWN := preload("res://assets/ui/menu/crown.png")
const SWORDS := preload("res://assets/ui/menu/crossed-swords.png")

var title := ""
var sub := ""
var board: Array[Dictionary] = []   ## name, hero, hero_id, color, kills, deaths, score (-1 = no points), unit, won, me, id, damage
var rows: Array[Dictionary] = []    ## awards: title, who, detail
var next_label := "Rematch"
var proceed: Callable
var can_change_hero := false
var lobby: Callable   ## host, when the main button is a straight rematch
var arena_index := 0

var _shot: Texture2D
var _t := 0.0
var _beeped := {}
var _row_h := 72.0

func _ready() -> void:
	theme = ArenaUi.THEME
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var path := "res://assets/ui/menu/arenas/arena_%d.jpg" % arena_index
	_shot = load(path) if ResourceLoader.exists(path) else load("res://assets/ui/menu/arena.jpg")
	@warning_ignore("integer_division")
	_row_h = clampf((720.0 - 180.0 - 36.0 - 70.0) / maxf(board.size(), 1) - 8.0, 40.0, 72.0)
	_buttons()
	UiTone.ok()

func _buttons() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_END
	row.position = Vector2(1280 - 40 - 640, 720 - 30 - 64)
	row.size = Vector2(640, 64)
	add_child(row)
	row.add_child(CU.button("Main menu", Net.leave, "", 0.0))
	if can_change_hero:
		row.add_child(CU.button("Change hero", func() -> void: Wipe.scene(Net.HERO_SCENE), "", 0.0))
	if lobby.is_valid():
		row.add_child(CU.button("Lobby", lobby, "", 0.0))
	var go := CU.button(next_label if proceed.is_valid() else "Waiting for the host", proceed, "gold" if proceed.is_valid() else "", 200.0)
	go.disabled = not proceed.is_valid()
	go.add_theme_font_size_override("font_size", 26)
	go.custom_minimum_size.y = 64
	for b in row.get_children():
		b.custom_minimum_size.y = 64
	row.add_child(go)
	if proceed.is_valid():
		ArenaUi.defer_focus(go)

func set_damage(id: int, value: int) -> void:
	for e in board:
		if e.get("id", -1) == id:
			e["damage"] = value

func _process(delta: float) -> void:
	_t += delta
	for i in rows.size():
		var at := 0.6 + i * 0.14
		if _t >= at and not _beeped.has(i):
			_beeped[i] = true
			UiTone.tone(700 + i * 90, 0.06)
	queue_redraw()

static func _back(x: float) -> float:   # overshoot, then settle
	var c1 := 1.70158
	var c3 := c1 + 1.0
	return 1.0 + c3 * pow(x - 1.0, 3.0) + c1 * pow(x - 1.0, 2.0)

func _draw() -> void:
	if _shot:   # the arena picture, covering the screen at 30% brightness (children, the buttons, draw over this)
		var ts := _shot.get_size()
		var k := maxf(1280.0 / ts.x, 720.0 / ts.y)
		var src := Rect2((ts - Vector2(1280, 720) / k) * 0.5, Vector2(1280, 720) / k)
		draw_texture_rect_region(_shot, Rect2(0, 0, 1280, 720), src, Color(0.3, 0.3, 0.3))
	_banner()
	_scoreboard()
	_awards()

func _banner() -> void:
	var k := clampf(_t / 0.5, 0.0, 1.0)
	var s := lerpf(2.2, 1.0, _back(k))
	var a := minf(k * 4.0, 1.0)
	var px := 92
	var w := T.DISPLAY.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	if w > 1100.0:
		px = int(92.0 * 1100.0 / w)
	var centre := Vector2(640, 26.0 + 46.0)
	draw_set_transform(centre, 0.0, Vector2(s, s))
	var base := Vector2(-640, 34)
	draw_string_outline(T.DISPLAY, base, title, HORIZONTAL_ALIGNMENT_CENTER, 1280.0, px, 8, Color(T.INK, a))
	draw_string(T.DISPLAY, base, title, HORIZONTAL_ALIGNMENT_CENTER, 1280.0, px, Color(T.GOLD_HI, a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if sub != "":
		draw_string(T.TEXT_600, Vector2(0, 26.0 + 92.0 + 26.0), sub, HORIZONTAL_ALIGNMENT_CENTER, 1280.0, 20, Color(T.CREAM, a))

func _scoreboard() -> void:
	var n := board.size()
	var h := 16.0 + 30.0 + n * (_row_h + 8.0) + 12.0
	CU.draw_plate(self, Rect2(40, 180, 620, h))
	draw_string(T.DISPLAY, Vector2(56, 180 + 16 + 20), "Scoreboard", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, T.MUTED)
	for i in n:
		var e: Dictionary = board[i]
		var k := clampf((_t - (0.2 + i * 0.09)) / 0.3, 0.0, 1.0)
		if k <= 0.0:
			continue
		var y := 180.0 + 16.0 + 30.0 + i * (_row_h + 8.0)
		var b := _back(k)
		var r := Rect2(56.0 + (1.0 - b) * -24.0, y, 588, _row_h)
		var al := minf(k * 3.0, 1.0)
		var me: bool = e.me
		draw_rect(r, Color(T.GOLD if me else T.INK, al))
		draw_rect(r.grow(-3), Color(Color("#1d3040") if me else T.DEEP, al))
		var mid := r.position.y + _row_h * 0.5
		draw_string(T.DISPLAY, Vector2(r.position.x + 12, mid + 10), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, 44, 30, Color(T.GOLD_HI if i == 0 else T.MUTED, al))
		var ps := _row_h - 16.0
		var pr := Rect2(r.position.x + 12 + 44 + 10, r.position.y + 8, ps, ps)
		draw_rect(pr, Color(T.INK, al))
		draw_rect(pr.grow(-3), Color(T.SLATE, al))
		var hero := Hero.by_id(str(e.get("hero_id", "")))
		if hero:
			var color: String = Hero.COLOR_ORDER[int(e.get("slot", 0)) % Hero.COLOR_ORDER.size()]
			draw_texture_rect(ArenaUi.portrait(hero, color), pr.grow(-3), false, Color(1, 1, 1, al))
		var tx := pr.end.x + 10.0
		if e.won:
			draw_texture_rect(CROWN, Rect2(tx, mid - 22, 18, 18), false, Color(1, 1, 1, al))
		var name_x := tx + (22.0 if e.won else 0.0)
		draw_string(T.DISPLAY, Vector2(name_x, mid - 2), str(e.name), HORIZONTAL_ALIGNMENT_LEFT, 588 - 44 - 10 - ps - 10 - 148 - 40, 22, Color(T.CREAM, al))
		var detail_w := maxf(r.end.x - 168.0 - tx, 200.0)   # a Friendslop kit is longer than a hero name
		var detail_px := 14
		while detail_px > 11 and T.TEXT_600.get_string_size(str(e.hero), HORIZONTAL_ALIGNMENT_LEFT, -1, detail_px).x > detail_w:
			detail_px -= 1
		draw_string(T.TEXT_600, Vector2(tx, mid + 18), str(e.hero), HORIZONTAL_ALIGNMENT_LEFT, detail_w, detail_px, Color(Color(e.color), al))
		# the numbers count up over 0.7 s once the row is in
		var ck := clampf((_t - (0.2 + i * 0.09) - 0.3) / 0.7, 0.0, 1.0)
		var colr := r.end.x - 12.0
		_stat(colr - 74.0, mid, roundi(float(e.kills) * ck), "K / %d D" % int(e.deaths), al)
		var score := int(e.score)
		if score >= 0:
			_stat(colr, mid, roundi(float(score) * ck), str(e.get("unit", "pts")), al)
		else:
			var dm: int = int(e.get("damage", -1))
			_stat(colr, mid, roundi(float(dm) * ck) if dm >= 0 else 0, "Damage" if dm >= 0 else "...", al)

## One number with its small caption under it, right-aligned to `right`; returns its x.
func _stat(right: float, mid: float, value: int, caption: String, al: float) -> float:
	draw_string(T.DISPLAY, Vector2(right - 74.0, mid + 4), str(value), HORIZONTAL_ALIGNMENT_RIGHT, 74, 24, Color(T.CREAM, al))
	draw_string(T.TEXT_600, Vector2(right - 74.0, mid + 20), caption, HORIZONTAL_ALIGNMENT_RIGHT, 74, 12, Color(T.MUTED, al))
	return right - 74.0

func _awards() -> void:
	if rows.is_empty():
		return
	draw_string(T.DISPLAY, Vector2(700, 180 + 20), "Awards", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, T.MUTED)
	var cw := (540.0 - 24.0) / 3.0
	for i in rows.size():
		var a: Dictionary = rows[i]
		var k := clampf((_t - (0.6 + i * 0.14)) / 0.45, 0.0, 1.0)
		if k <= 0.0:
			continue
		var col := i % 3
		@warning_ignore("integer_division")
		var row := i / 3
		var r := Rect2(700.0 + col * (cw + 12.0), 180.0 + 30.0 + row * (150.0 + 12.0), cw, 150.0)
		# a flip: the card turns in from edge-on (rotateY 90 -> 0)
		var sx := _back(k)
		var cx := r.position.x + r.size.x * 0.5
		draw_set_transform(Vector2(cx, 0), 0.0, Vector2(clampf(sx, 0.02, 1.2), 1.0))
		var local := Rect2(-r.size.x * 0.5, r.position.y, r.size.x, r.size.y)
		CU.draw_plate(self, local, minf(k * 3.0, 1.0))
		var icon: Texture2D = CROWN if str(a.title) == "Long Live the King" else SWORDS
		draw_texture_rect(icon, Rect2(-16, r.position.y + 14 + 6, 32, 32), false, Color(1, 1, 1, minf(k * 3.0, 1.0)))
		var tpx := 19
		var tw := T.DISPLAY.get_string_size(str(a.title), HORIZONTAL_ALIGNMENT_LEFT, -1, tpx).x
		if tw > r.size.x - 24.0:
			tpx = int(19.0 * (r.size.x - 24.0) / tw)
		draw_string(T.DISPLAY, Vector2(-r.size.x * 0.5, r.position.y + 76), str(a.title), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, tpx, T.GOLD_HI)
		draw_string(T.TEXT_600, Vector2(-r.size.x * 0.5 + 8, r.position.y + 100), str(a.who), HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 16, 15, T.CREAM)
		draw_string(T.TEXT_600, Vector2(-r.size.x * 0.5 + 8, r.position.y + 120), str(a.detail), HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 16, 13, T.MUTED)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
