class_name MenuScreens extends Control
## The full-screen sub-menus of the redesign: Play online, Open lobbies, the lobby (waiting room), Practice vs bots and the leaderboard.
## main_menu.gd owns the flow (which screen, back, Net calls that change screens); this class draws a screen from Net state.

const CU := preload("res://scripts/ui/chita_ui.gd")
const T := preload("res://scripts/ui/chita_theme.gd")
const ICON_CROWN := preload("res://assets/ui/menu/crown.png")
const ICON_SWORDS := preload("res://assets/ui/menu/crossed-swords.png")
const ICON_PLAY := preload("res://assets/tiny_swords/ui/Icon_07.png")
const SHOT := preload("res://assets/ui/menu/arena.jpg")

const DIFFICULTY := [["Easy", 0.3], ["Normal", 0.6], ["Hard", 0.9]]
const DIFF_COL := [Color("#46e2c6"), Color("#f0b545"), Color("#ff5864")]   ## Easy foam, Normal gold, Hard red
const TIME_OPTIONS := [[180, "3 min"], [300, "5 min"], [480, "8 min"], [0, "No limit"]]
const KILL_OPTIONS := [[10, "10 kills"], [15, "15 kills"], [25, "25 kills"], [0, "No limit"]]
const PCOL := [Color("#58c4ff"), Color("#ff6a4d"), Color("#46e2c6"), Color("#ffd982"), Color("#9fdc6f"), Color("#f0b545"), Color("#c9a6ff"), Color("#f1ead0")]
const TEAM_TAGS := [Color("#ff6a4d"), Color("#58c4ff")]

signal changed            ## a rule changed locally (offline screens redraw from this)
signal back_requested
signal go(screen: String) ## "join"

var difficulty := 1
var bots := 3
var lobbies: Array = []
var status_text := ""

var _kind := ""
var _shown := ""
var _id_edit: LineEdit
var _msg: Label
var _status: Label
var _stage: Control   ## the 1280x720 design, centred in a window of another shape

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	Net.ranking.updated.connect(func() -> void:
		if _kind == "board":
			rebuild())

## kind: "online", "join", "room", "solo" or "board".
func show_screen(kind: String) -> void:
	_kind = kind
	rebuild()

func rebuild() -> void:
	var held := _focus_index()
	for c in get_children():
		remove_child(c)
		c.queue_free()
	if _kind == "":
		return
	add_child(CU.backdrop())
	_stage = Control.new()
	_stage.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_stage.offset_left = -640.0
	_stage.offset_right = 640.0
	_stage.offset_top = -360.0
	_stage.offset_bottom = 360.0
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)
	match _kind:
		"online":
			_online()
		"join":
			_join()
		"room":
			_room()
		"solo":
			_solo()
		"board":
			_board()
	_status = CU.text(status_text, 15, T.MUTED)
	_status.position = Vector2(52, 78)
	_status.visible = status_text != ""
	_stage.add_child(_status)
	if _kind != _shown:
		_shown = _kind
		held = -1
		modulate.a = 0.0
		position.y = 14.0
		var t := create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		t.tween_property(self, "modulate:a", 1.0, 0.18)
		t.tween_property(self, "position:y", 0.0, 0.18)
	_restore_focus.call_deferred(held)

func set_status(text: String) -> void:
	status_text = text
	if _status:
		_status.text = text
		_status.visible = text != ""

# ---- focus bookkeeping --------------------------------------------------------------------------------------------------

func _focusables(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is Control:
			var ctl := c as Control
			if ctl.focus_mode == Control.FOCUS_ALL and ctl.is_visible_in_tree() and not (ctl is BaseButton and (ctl as BaseButton).disabled):
				out.append(ctl)
		_focusables(c, out)

func _focus_index() -> int:
	var f := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if f == null:
		return -1
	var list: Array = []
	_focusables(self, list)
	return list.find(f)

func _restore_focus(index: int) -> void:
	if not is_inside_tree() or not visible:
		return
	var list: Array = []
	_focusables(self, list)
	if list.is_empty():
		return
	if index < 0:
		index = 0
		if _kind == "room" or _kind == "solo":   # land on the action, not the first rule
			index = list.size() - 1
	(list[clampi(index, 0, list.size() - 1)] as Control).grab_focus()

# ---- shared bits ----------------------------------------------------------------------------------------------------------

func _panel(left: float, width: float, right := false) -> PanelContainer:
	var p := CU.plate()
	p.anchor_top = 0.0
	p.anchor_bottom = 1.0
	p.offset_top = 112
	p.offset_bottom = -92
	if right:
		p.anchor_left = 0.0
		p.anchor_right = 1.0
		p.offset_left = left
		p.offset_right = -52
	else:
		p.offset_left = left
		p.offset_right = left + width
	p.clip_contents = true
	_stage.add_child(p)
	return p

func _col(into: Control, title: String) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 5)
	col.mouse_filter = Control.MOUSE_FILTER_PASS
	into.add_child(col)
	if title != "":
		var h := CU.display(title, 26)
		h.custom_minimum_size.y = 34
		col.add_child(h)
		var gap := Control.new()
		gap.custom_minimum_size.y = 3
		col.add_child(gap)
	return col

func _bar(hint: String) -> HBoxContainer:
	var row := CU.bar(hint)
	_stage.add_child(row)
	return row

## Baked picture of the arena (assets/ui/menu/arenas); the generic one if it is missing.
func _arena_shot(index: int) -> Texture2D:
	var path := "res://assets/ui/menu/arenas/arena_%d.jpg" % index
	return load(path) as Texture2D if ResourceLoader.exists(path) else SHOT

func _seg_row(col: Control, title: String, value: String, step: Callable, locked := false, tone := T.CREAM, tag := "") -> void:
	var seg := CU.Seg.new(value, step, 170.0, tone)
	seg.lock(locked)
	col.add_child(CU.OptRow.new(title, tag, seg, 54.0, 300.0))

func _opt_name(opts: Array, value: int) -> String:
	for o in opts:
		if o[0] == value:
			return o[1]
	return str(value)

func _opt_step(opts: Array, value: int, d: int) -> int:
	for i in opts.size():
		if opts[i][0] == value:
			return opts[posmod(i + d, opts.size())][0]
	return opts[0][0]

func _slot_for(r: Dictionary, id: int, tiny := false) -> CU.Slot:
	var s := CU.Slot.new(48.0 if tiny else 64.0)
	s.who = str(r.name)
	s.initial = str(r.name).substr(0, 1).to_upper()
	var team := Net.is_team_mode()
	var tm: int = int(r.get("team", 0))
	s.tint = TEAM_TAGS[tm] if team else PCOL[int(r.slot) % PCOL.size()]
	s.me = id == multiplayer.get_unique_id()
	if id == 1:
		s.tags.append(["Host", T.CREAM])
	if s.me:
		s.tags.append(["You", T.ALLY])
	if team:
		s.tags.append(["Team " + str(Net.TEAM_NAMES[tm]), TEAM_TAGS[tm]])
	s.state = "Ready" if r.get("ready", true) else "Picking"
	return s

# ---- Play online --------------------------------------------------------------------------------------------------------

class Choice extends Button:
	var kick := ""
	var title := ""
	var body := ""
	var bullets: Array = []
	var art: Texture2D
	var accent := T.GOLD
	var rest_y := 150.0
	const BASE := 0.7   # the whole card is drawn at 440x400 and shown at 70%
	var key_text := ""
	var _tween: Tween

	func _ready() -> void:
		custom_minimum_size = Vector2(440, 400)
		size = Vector2(440, 400)
		pivot_offset = size / 2.0
		scale = Vector2(BASE, BASE)
		for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		mouse_entered.connect(func() -> void:
			if not disabled:
				UiTone.hover()
				grab_focus())
		focus_entered.connect(func() -> void: _lift(true))
		focus_exited.connect(func() -> void: _lift(false))
		button_down.connect(func() -> void: _to(rest_y - 3.0, 1.0))
		pressed.connect(UiTone.click)
		var cap := KeyCap.make(key_text)
		cap.size = cap.custom_minimum_size
		cap.position = Vector2(440 - 24 - cap.size.x, 30)
		add_child(cap)

	func _to(y: float, k: float) -> void:
		if _tween:
			_tween.kill()
		_tween = create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		_tween.tween_property(self, "position:y", y, 0.2)
		_tween.tween_property(self, "scale", Vector2(k, k) * BASE, 0.2)
		_tween.tween_property(self, "self_modulate", Color(1.1, 1.1, 1.1) if k > 1.0 else Color.WHITE, 0.2)

	func _lift(on: bool) -> void:
		if disabled:
			return
		_to(rest_y - 9.0 if on else rest_y, 1.04 if on else 1.0)
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var edge := T.CREAM if (has_focus() and not is_hovered()) else T.INK
		var dim := 0.5 if disabled else 1.0
		draw_rect(Rect2(0, 0, w, h), edge)
		draw_rect(Rect2(3, 3, w - 6, h - 6), T.SLATE)
		draw_rect(Rect2(3, 3, w - 6, 6), Color(accent, dim))
		draw_rect(Rect2(3, h - 8, w - 6, 5), Color(0, 0, 0, 0.3))
		var fk := T.TEXT_700
		var kw := fk.get_string_size(kick, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		draw_rect(Rect2(30, 26, kw + 20, 23), Color(accent, dim))
		draw_string(fk, Vector2(40, 28 + fk.get_ascent(14)), kick, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, T.INK)
		draw_texture_rect(art, Rect2(30, 67, 96, 96), false, Color(1, 1, 1, dim))
		draw_string(T.DISPLAY, Vector2(30, 177 + T.DISPLAY.get_ascent(36)), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 36, Color(T.CREAM, dim))
		var fb := T.TEXT_500
		var lh := 19.0 * 1.35
		var fh := fb.get_height(19)
		var wrap := w - 60.0
		draw_multiline_string(fb, Vector2(30, 230.0 + (lh - fh) / 2.0 + fb.get_ascent(19)), body, HORIZONTAL_ALIGNMENT_LEFT, wrap, 19, -1, Color(T.CREAM, dim), TextServer.BREAK_WORD_BOUND | TextServer.BREAK_MANDATORY, TextServer.JUSTIFICATION_NONE)
		var lines := roundi(fb.get_multiline_string_size(body, HORIZONTAL_ALIGNMENT_LEFT, wrap, 19).y / fh)
		var y := 230.0 + lines * lh + 14.0
		var f6 := T.TEXT_600
		var step := f6.get_height(16) + 5.0
		for b in bullets:
			draw_rect(Rect2(30, y + (f6.get_height(16) - 8.0) / 2.0, 8, 8), Color(accent, dim))
			draw_string(f6, Vector2(48, y + f6.get_ascent(16)), b, HORIZONTAL_ALIGNMENT_LEFT, w - 78.0, 16, T.MUTED)
			y += step

func _online() -> void:
	_stage.add_child(CU.heading("Play online"))
	var ok := Net.available()
	var defs := [
		{"kick": "Fastest", "title": "Quick match", "body": "One press puts you in an open lobby with other players.",
			"bullets": ["Picks the fullest open lobby", "None open? You host a new one", "The host picks mode and arena"],
			"icon": ICON_PLAY, "color": T.FOAM, "key": "1", "act": Net.quick_match},
		{"kick": "Create", "title": "Host a lobby", "body": "Set the rules, share your lobby ID and wait for players to join.",
			"bullets": ["You choose mode, arena and score", "Time and kill limits are yours", "Start when 2 or more are in"],
			"icon": ICON_CROWN, "color": T.GOLD, "key": "2", "act": Net.host},
		{"kick": "Find", "title": "Join a lobby", "body": "Enter a lobby ID from a friend, or pick one from the open lobbies.",
			"bullets": ["See the host and the players", "The host's rules apply", "The host starts the match"],
			"icon": ICON_SWORDS, "color": T.ALLY, "key": "3", "act": func() -> void: go.emit("join")},
	]
	for i in defs.size():
		var d: Dictionary = defs[i]
		var c := Choice.new()
		c.kick = d.kick
		c.title = d.title
		c.body = d.body
		c.bullets = d.bullets
		c.art = d.icon
		c.accent = d.color
		c.key_text = d.key
		c.position = Vector2(68 + i * 352, 150)
		c.rest_y = 150.0
		c.disabled = not ok
		c.pressed.connect(d.act)
		_stage.add_child(c)
	if not ok:
		var n := CU.text("Start Steam and relaunch Chita to play online.", 17, Color("#efab88"))
		n.position = Vector2(134, 512)
		_stage.add_child(n)
	var row := _bar("Pick how you want to play online.")
	row.add_child(CU.button("Back", back_requested.emit))

func _unhandled_key_input(event: InputEvent) -> void:
	if _kind == "online" and event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if k in [KEY_1, KEY_2, KEY_3]:
			for c in _stage.get_children():
				if c is Choice and (c as Choice).key_text == str(k - KEY_0) and not (c as Choice).disabled:
					get_viewport().set_input_as_handled()
					(c as Choice).pressed.emit()

# ---- the leaderboard ----------------------------------------------------------------------------------------------------

## One line of the leaderboard; `entry` is a Ranking.top dictionary, empty for the column heads.
class BoardRow extends Control:
	const KILLS_RIGHT := 1108.0   ## right edge of the kills, from the left: rows in the list are a scrollbar narrower
	var entry := {}

	func _init(e := {}) -> void:
		entry = e
		custom_minimum_size.y = 28.0 if e.is_empty() else 46.0
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		Net.ranking.named.connect(queue_redraw)

	func _draw() -> void:
		var mid := size.y / 2.0
		var f := T.TEXT_700   # not the display font: its 2, 5 and 8 look alike
		if entry.is_empty():
			draw_string(f, Vector2(14, mid + 5), "RANK", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, T.MUTED)
			draw_string(f, Vector2(94, mid + 5), "PLAYER", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, T.MUTED)
			draw_string(f, Vector2(KILLS_RIGHT - 160.0, mid + 5), "KILLS", HORIZONTAL_ALIGNMENT_RIGHT, 160, 13, T.MUTED)
			return
		draw_rect(Rect2(Vector2.ZERO, size), T.GOLD if entry.me else T.INK)
		draw_rect(Rect2(Vector2.ZERO, size).grow(-3), T.SLATE if entry.me else T.DEEP)
		var place := int(entry.rank)
		draw_string(f, Vector2(14, mid + 7), str(place) if place > 0 else "-", HORIZONTAL_ALIGNMENT_LEFT, 76, 20, T.GOLD_HI if place in [1, 2, 3] else T.MUTED)
		draw_string(f, Vector2(94, mid + 7), entry.name if entry.name != "" else "...", HORIZONTAL_ALIGNMENT_LEFT, 830, 20, T.CREAM)
		draw_string(f, Vector2(KILLS_RIGHT - 160.0, mid + 7), str(entry.kills), HORIZONTAL_ALIGNMENT_RIGHT, 160, 22, T.GOLD_HI)

## The scrolling list: Up / Down scroll it while it has the focus, and pass the focus on at either end.
class BoardScroll extends ScrollContainer:
	func _init() -> void:
		focus_mode = Control.FOCUS_ALL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

	func _gui_input(event: InputEvent) -> void:
		var was := scroll_vertical
		if event.is_action_pressed("ui_down", true):
			scroll_vertical += 102
		elif event.is_action_pressed("ui_up", true):
			scroll_vertical -= 102
		if scroll_vertical != was:
			accept_event()

func _board() -> void:
	_stage.add_child(CU.heading("Leaderboard"))
	var col := _col(_panel(52, 0, true), "")
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var ranking := Net.ranking
	if not ranking.loaded or ranking.top.is_empty():
		var why := "Start Steam and relaunch Chita to see the leaderboard."
		if ranking.loaded:
			why = "Nobody is on the board yet. Get a kill in an online match to be the first."
		elif Net.available():
			why = "Waiting for Steam..."
		col.add_child(CU.text(why, 17, T.MUTED, T.TEXT_600))
	else:
		col.add_child(BoardRow.new())
		var scroll := BoardScroll.new()
		col.add_child(scroll)
		var list := VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_theme_constant_override("separation", 5)
		scroll.add_child(list)
		for e in ranking.top:
			list.add_child(BoardRow.new(e))
	if ranking.kills > 0:   # always in view, also from place 101 down
		col.add_child(BoardRow.new({"name": Net.my_name, "me": true, "rank": ranking.rank, "kills": ranking.kills}))
	var bar := _bar("Every kill in an online match adds to your total.")
	bar.add_child(CU.button("Refresh", ranking.refresh))
	bar.add_child(CU.button("Back", back_requested.emit))

# ---- Open lobbies -----------------------------------------------------------------------------------------------------------

func _join() -> void:
	_stage.add_child(CU.heading("Join a lobby"))
	var p := _panel(52, 0, true)
	var col := _col(p, "Join with an ID")
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var jrow := HBoxContainer.new()
	jrow.add_theme_constant_override("separation", 12)
	col.add_child(jrow)
	var lbl := CU.text("Lobby ID", 18, T.CREAM, T.TEXT_600)
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	jrow.add_child(lbl)
	_id_edit = LineEdit.new()
	_id_edit.placeholder_text = "Lobby ID"
	_id_edit.custom_minimum_size = Vector2(220, 48)
	_id_edit.max_length = 24
	_id_edit.add_theme_font_override("font", T.TEXT_700)
	_id_edit.add_theme_font_size_override("font_size", 26)
	_id_edit.add_theme_color_override("font_color", T.CREAM)
	_id_edit.add_theme_color_override("font_placeholder_color", Color(T.MUTED, 0.6))
	_id_edit.add_theme_color_override("caret_color", T.GOLD)
	var box := StyleBoxFlat.new()
	box.bg_color = T.INK
	box.border_color = T.SLATE2
	box.set_border_width_all(3)
	box.content_margin_left = 14
	box.content_margin_right = 14
	box.content_margin_bottom = 4
	_id_edit.add_theme_stylebox_override("normal", box)
	var fbox := box.duplicate() as StyleBoxFlat
	fbox.border_color = T.CREAM
	_id_edit.add_theme_stylebox_override("focus", fbox)
	_id_edit.text_submitted.connect(func(_t: String) -> void: _join_id())
	jrow.add_child(_id_edit)
	jrow.add_child(CU.button("Join", _join_id, "gold", 120))
	_msg = CU.text("", 15, T.MUTED, T.TEXT_600)
	_msg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	jrow.add_child(_msg)
	var gap := Control.new()
	gap.custom_minimum_size.y = 11
	col.add_child(gap)
	var jh := HBoxContainer.new()
	col.add_child(jh)
	var h := CU.display("Open lobbies", 26)
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	jh.add_child(h)
	var refresh := CU.button("Refresh", Net.refresh_lobbies)
	refresh.custom_minimum_size = Vector2(0, 38)
	refresh.add_theme_font_size_override("font_size", 17)
	refresh.add_theme_font_override("font", T.TEXT_700)
	jh.add_child(refresh)
	var head := HBoxContainer.new()
	head.custom_minimum_size.y = 30
	col.add_child(head)
	var h1 := CU.text("HOST", 13, T.MUTED, T.TEXT_700)
	h1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h1.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(h1)
	var h2 := CU.text("PLAYERS", 13, T.MUTED, T.TEXT_700)
	h2.custom_minimum_size.x = 110
	h2.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(h2)
	var h3 := Control.new()
	h3.custom_minimum_size.x = 132
	head.add_child(h3)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	col.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 5)
	scroll.add_child(list)
	if lobbies.is_empty():
		list.add_child(CU.text("No open matches found", 17, T.MUTED, T.TEXT_600))
	for l: Dictionary in lobbies:
		var row := PanelContainer.new()
		var rb := StyleBoxFlat.new()
		rb.bg_color = T.DEEP
		rb.border_color = T.INK
		rb.set_border_width_all(3)
		rb.content_margin_left = 14
		rb.content_margin_right = 8
		rb.content_margin_top = 6
		rb.content_margin_bottom = 6
		row.add_theme_stylebox_override("panel", rb)
		row.custom_minimum_size.y = 54
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)
		row.add_child(hb)
		var nm := CU.display(str(l.name), 20)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		hb.add_child(nm)
		var full: bool = int(l.members) >= Net.MAX_PLAYERS
		var pc := CU.display("%d / %d" % [l.members, Net.MAX_PLAYERS], 18, T.CORAL if full else T.CREAM)
		pc.custom_minimum_size.x = 98
		pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(pc)
		var jb := CU.button("Full" if full else "Join", Net.join.bind(l.id), "", 120)
		jb.custom_minimum_size.y = 38
		jb.add_theme_font_size_override("font_size", 16)
		jb.add_theme_font_override("font", T.TEXT_700)
		jb.disabled = full
		hb.add_child(jb)
		list.add_child(row)
	var bar := _bar("Join with a lobby ID or pick an open lobby.")
	bar.add_child(CU.button("Back", back_requested.emit))

func _join_id() -> void:
	if _id_edit == null:
		return
	if Net.join_by_id(_id_edit.text):
		return
	UiTone.no()
	_msg.text = "Check the lobby ID."
	_msg.add_theme_color_override("font_color", T.CORAL)

# ---- the lobby ----------------------------------------------------------------------------------------------------------------

func _room() -> void:
	var host := multiplayer.is_server()
	_stage.add_child(CU.heading("Host a lobby" if host else "Joined lobby"))
	var rules := _panel(52, 640)
	var col := _col(rules, "Rules")
	var st: Dictionary = Net.settings
	var lock := not host
	var crown := Net.mode == GameMode.CROWN
	var playtest_tag := "PLAYTEST DEFAULT" if crown else ""
	_seg_row(col, "Game mode", GameMode.title(Net.mode), func(d: int) -> void:
		Net.set_mode(GameMode.MODES[posmod(GameMode.MODES.find(Net.mode) + d, GameMode.MODES.size())])
		changed.emit(), lock, T.CREAM, playtest_tag)
	var extraction := GameMode.is_extraction(Net.mode)
	if not extraction and not crown:
		_seg_row(col, "Teams", "Teams (2 v 2)" if Net.is_team_mode() else "Free-for-all", func(_d: int) -> void:
			Net.set_setting("mode", "ffa" if Net.is_team_mode() else "tdm")
			changed.emit(), lock)
	_seg_row(col, "Arena", Arenas.info(Net.arena).name, func(d: int) -> void:
		Net.set_arena(Net.arena + d)
		changed.emit(), lock or crown, T.CREAM, playtest_tag)
	if not crown and not extraction and not GameMode.is_rounds(Net.mode):
		_seg_row(col, "Score to win", _opt_name(KILL_OPTIONS, st.kill_limit), func(d: int) -> void:
			Net.set_setting("kill_limit", _opt_step(KILL_OPTIONS, st.kill_limit, d))
			changed.emit(), lock)
		_seg_row(col, "Time limit", _opt_name(TIME_OPTIONS, st.time_limit), func(d: int) -> void:
			Net.set_setting("time_limit", _opt_step(TIME_OPTIONS, st.time_limit, d))
			changed.emit(), lock)
	if Net.is_team_mode() and not extraction:
		_seg_row(col, "Friendly fire", "On" if st.friendly_fire else "Off", func(_d: int) -> void:
			Net.set_setting("friendly_fire", not st.friendly_fire)
			changed.emit(), lock)
	var note := CU.text(str(Arenas.info(Net.arena).blurb) + "  " + str(GameMode.cfg(Net.mode).blurb), 15, T.MUTED, T.TEXT_600)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 590
	col.add_child(note)
	_session_items(col, Net.roster.size(), 590)
	if lock:
		col.add_child(CU.text("The host sets the rules.", 15, T.MUTED, T.TEXT_600))

	var room := _panel(716, 0, true)
	var rc := _col(room, "")
	rc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var rh := HBoxContainer.new()
	rc.add_child(rh)
	var hn := CU.display("Your lobby" if host else "Lobby", 26)
	hn.custom_minimum_size.y = 34
	hn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rh.add_child(hn)
	var cnt := CU.text("%d / %d players" % [Net.roster.size(), Net.MAX_PLAYERS], 16, T.MUTED, T.TEXT_600)
	cnt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rh.add_child(cnt)
	if Net.lobby_id != 0:
		var idrow := PanelContainer.new()
		var ib := StyleBoxFlat.new()
		ib.bg_color = T.DEEP
		ib.border_color = T.INK
		ib.set_border_width_all(3)
		ib.content_margin_left = 14
		ib.content_margin_right = 10
		ib.content_margin_top = 8
		ib.content_margin_bottom = 8
		idrow.add_theme_stylebox_override("panel", ib)
		var ir := HBoxContainer.new()
		ir.add_theme_constant_override("separation", 12)
		idrow.add_child(ir)
		var il := CU.text("Lobby ID", 14, T.MUTED, T.TEXT_600)
		il.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ir.add_child(il)
		var iv := CU.text(str(Net.lobby_id), 32, T.CREAM, T.TEXT_700)
		iv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		iv.clip_text = true
		ir.add_child(iv)
		var copy := CU.button("Copy", func() -> void: DisplayServer.clipboard_set(str(Net.lobby_id)))
		copy.custom_minimum_size = Vector2(0, 38)
		copy.add_theme_font_size_override("font_size", 17)
		copy.add_theme_font_override("font", T.TEXT_700)
		ir.add_child(copy)
		rc.add_child(idrow)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rc.add_child(scroll)
	var slots := VBoxContainer.new()
	slots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slots.add_theme_constant_override("separation", 8)
	scroll.add_child(slots)
	var ids := Net.roster.keys()
	ids.sort_custom(func(a: int, b: int) -> bool: return Net.roster[a].slot < Net.roster[b].slot)
	var tiny := Net.roster.size() > 4
	for id: int in ids:
		slots.add_child(_slot_for(Net.roster[id], id, tiny))
	var shown := maxi(4, Net.roster.size())
	for i in range(Net.roster.size(), shown):
		var e := CU.Slot.new(48.0 if tiny else 64.0)
		e.empty = true
		e.who = "Waiting for player"
		slots.add_child(e)

	var n := Net.roster.size()
	var hint := "The host starts the match."
	if host:
		hint = "Waiting for at least one more player." if n < Net.MIN_PLAYERS else "Empty slots stay open until you start."
	var bar := _bar(hint)
	bar.add_child(CU.button("Leave", Net.leave))
	var me := multiplayer.get_unique_id()
	if Net.is_team_mode() and Net.roster.has(me):
		bar.add_child(CU.button("Swap team", Net.switch_team.bind(me)))
	if not Net.dev_enet:
		bar.add_child(CU.button("Invite friends", Net.invite_friends))
	if host:
		var go_btn := CU.button("Start match" if n < Net.MIN_PLAYERS else "Start match (%d/%d)" % [n, Net.MAX_PLAYERS], Net.start_match, "gold", 210)
		go_btn.disabled = n < Net.MIN_PLAYERS
		bar.add_child(go_btn)
	else:
		var w := CU.button("Waiting for host", Callable(), "", 210)
		w.disabled = true
		bar.add_child(w)

# ---- Practice vs bots ----------------------------------------------------------------------------------------------------------

func _solo() -> void:
	_stage.add_child(CU.heading("Practice vs bots"))
	var rules := _panel(52, 690)
	var col := _col(rules, "Rules")
	var crown := Net.mode == GameMode.CROWN
	var playtest_tag := "PLAYTEST DEFAULT" if crown else ""
	_seg_row(col, "Game mode", GameMode.title(Net.mode), func(d: int) -> void:
		Net.set_mode(GameMode.MODES[posmod(GameMode.MODES.find(Net.mode) + d, GameMode.MODES.size())])
		changed.emit(), false, T.CREAM, playtest_tag)
	_seg_row(col, "Arena", Arenas.info(Net.arena).name, func(d: int) -> void:
		Net.set_arena(Net.arena + d)
		changed.emit(), crown, T.CREAM, playtest_tag)
	_seg_row(col, "Bots", "%d bot%s" % [bots, "" if bots == 1 else "s"], func(d: int) -> void:
		bots = wrapi(bots + d, 1, Net.MAX_PLAYERS)
		changed.emit())
	_seg_row(col, "Bot difficulty", DIFFICULTY[difficulty][0], func(d: int) -> void:
		difficulty = posmod(difficulty + d, DIFFICULTY.size())
		changed.emit(), false, DIFF_COL[difficulty])
	var note := CU.text(str(Arenas.info(Net.arena).blurb) + "  " + str(GameMode.cfg(Net.mode).blurb), 15, T.MUTED, T.TEXT_600)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 640
	col.add_child(note)
	Net.ensure_pool_seed()
	_session_items(col, bots + 1, 640)

	var prev := _panel(766, 0, true)
	var pc := _col(prev, "Your match")
	var shot := Control.new()
	shot.custom_minimum_size.y = 150
	shot.clip_contents = true
	pc.add_child(shot)
	var pic := TextureRect.new()
	pic.texture = _arena_shot(Net.arena)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shot.add_child(pic)
	var edge := Panel.new()
	var eb := StyleBoxFlat.new()
	eb.bg_color = Color(0, 0, 0, 0)
	eb.border_color = T.INK
	eb.set_border_width_all(3)
	edge.add_theme_stylebox_override("panel", eb)
	edge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shot.add_child(edge)
	var cap := PanelContainer.new()
	var cb := StyleBoxFlat.new()
	cb.bg_color = Color(6 / 255.0, 16 / 255.0, 22 / 255.0, 0.82)
	cb.content_margin_left = 14
	cb.content_margin_right = 14
	cb.content_margin_top = 4
	cb.content_margin_bottom = 8
	cap.add_theme_stylebox_override("panel", cb)
	cap.anchor_top = 1.0
	cap.anchor_bottom = 1.0
	cap.offset_top = -40
	cap.offset_left = 3
	cap.offset_bottom = -3
	cap.add_child(CU.display(str(Arenas.info(Net.arena).name), 18))
	shot.add_child(cap)
	var sum := CU.text("%s · %d bot%s · %s" % [GameMode.title(Net.mode), bots, "" if bots == 1 else "s", DIFFICULTY[difficulty][0]], 16, T.MUTED, T.TEXT_600)
	sum.custom_minimum_size.y = 40
	sum.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pc.add_child(sum)
	var roster_scroll := ScrollContainer.new()   # up to 8 players: the list scrolls instead of running off the panel
	roster_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	roster_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pc.add_child(roster_scroll)
	var roster_list := VBoxContainer.new()
	roster_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roster_list.add_theme_constant_override("separation", 8)
	roster_scroll.add_child(roster_list)
	var me := CU.Slot.new(48.0)
	me.who = str(Net.my_name)
	me.initial = str(Net.my_name).substr(0, 1).to_upper()
	me.tint = PCOL[0]
	me.me = true
	me.tags.append(["You", T.ALLY])
	me.state = "Ready"
	roster_list.add_child(me)
	for i in bots:
		var b := CU.Slot.new(48.0)
		var nm := str(Net.BOT_NAMES[(i + 1) % Net.BOT_NAMES.size()])
		b.who = "Bot " + nm
		b.initial = nm.substr(0, 1)
		b.tint = PCOL[(i + 1) % PCOL.size()]
		b.state = DIFFICULTY[difficulty][0]
		b.state_col = DIFF_COL[difficulty]
		roster_list.add_child(b)
	var hero: bool = GameMode.cfg(Net.mode).hero_pick
	var bar := _bar("Offline: nothing is ranked.")
	bar.add_child(CU.button("Back", back_requested.emit))
	bar.add_child(CU.button("Pick your hero" if hero else "Play", func() -> void: Wipe.to(func() -> void: Net.start_solo(bots, DIFFICULTY[difficulty][1])), "gold", 210))

## Friendslop: the items this lobby session can draw, so the reading happens before the fight.
func _session_items(col: Control, players: int, width: float) -> void:
	var text := Friendslop.pool_text(int(Net.settings.get("pool_seed", 0)), players) if GameMode.is_friendslop(Net.mode) else ""
	if text == "":
		return
	var items := CU.text(text, 13, T.MUTED, T.TEXT_600)
	items.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	items.custom_minimum_size.x = width
	col.add_child(items)
