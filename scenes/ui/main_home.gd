class_name MainHome extends Control
## The redesigned main menu (prototype #menu): a per-mode backdrop that crossfades as the focus moves, a veil, drifting
## motes, the logo, Settings / Exit, the picked mode's pitch, three mode cards and a key-hint footer.
## Left/Right (or hover) pick a card, Enter / click / 1-3 play it, L opens the leaderboard, S settings, Esc asks to exit.

signal mode_chosen(id: String)
signal settings_pressed
signal board_pressed
signal quit_pressed

const VEIL := Color("#061016")
const MODES := [
	{"id": "online", "name": "Play online", "line": "Quick match, host or join", "kick": "Online match",
	 "title": "Brawl for the crown", "color": ChitaTheme.GOLD, "img": "res://assets/ui/menu/arena.jpg", "foot": "Arena: Four Quarters",
	 "desc": "Fight other players on the arena islands. Knock them into the sea, hold the crown, outscore everyone before the clock runs out.",
	 "facts": ["Quick match or lobby ID", "Free-for-all or teams", "Deathmatch, Draft Rounds, Extraction"]},
	{"id": "bots", "name": "Practice vs bots", "line": "Same rules, offline", "kick": "Practice",
	 "title": "Warm up on the island", "color": ChitaTheme.FOAM, "img": "res://assets/ui/menu/diorama.png", "foot": "Arena: Grass Isle",
	 "desc": "A full match against bots, with the same rules as online. Learn a hero, test a build, set as many bots as you like.",
	 "facts": ["Offline", "Any number of bots", "Pick the rules and arena"]},
	{"id": "gym", "name": "Gym arena", "line": "Try any hero on dummies", "kick": "Training",
	 "title": "Hit the dummies", "color": ChitaTheme.ALLY, "img": "res://assets/ui/menu/gym.jpg", "foot": "Gym: training yard",
	 "desc": "Three dummies that show your damage per second: one facing you, one turned away for backstabs, one to the side for area skills.",
	 "facts": ["Tab swaps hero", "Free spells toggle", "R resets dummies and cooldowns"]},
]

var online_note := ""            ## shown on the online card when Steam is missing
var _index := -1
var _bgs: Array[Control] = []
var _bg_layer: Control
var _stage: Control            ## the 1280x720 design, centred when the window has another shape
var _kick: Label
var _title: Label
var _desc: Label
var _chips: HBoxContainer
var _pitch: VBoxContainer
var _cards: Array[ModeCard] = []
var _foot_right: Label
var _quit: Control
var _stay: ChitaButton
var _busy := false

func _ready() -> void:
	theme = ArenaUi.THEME
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_backgrounds()
	_veil()
	_motes()
	_stage = Control.new()
	_stage.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_stage.offset_left = -640.0
	_stage.offset_right = 640.0
	_stage.offset_top = -360.0
	_stage.offset_bottom = 360.0
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)
	resized.connect(_fit_bg)
	_fit_bg.call_deferred()
	var logo := TextureRect.new()
	logo.texture = preload("res://assets/ui/chita-mark.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.position = Vector2(52, 36)
	logo.size = Vector2(220, 75)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(logo)
	_util()
	_pitch_block()
	_cards_row()
	_footer()
	_quit_modal()
	_pick(0, true)

# ---- layers ----------------------------------------------------------------------------------------------------

func _backgrounds() -> void:
	_bg_layer = Control.new()
	_bg_layer.size = Vector2(1280, 720)
	_bg_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg_layer)
	for i in MODES.size():
		var clip := Control.new()
		clip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		clip.clip_contents = true
		clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip.visible = false
		var tex: Texture2D = load(MODES[i].img)
		var t := tex.get_size()
		# the web insets each backdrop by -40px and "covers" it; the Diorama is 112% of the box height, the gym is
		# framed low-left. rect = where the image sits before the drift.
		var rect := Rect2(-40, -40, 1360, 800)
		var fit := maxf(rect.size.x / t.x, rect.size.y / t.y)
		if MODES[i].id == "bots":
			fit = 896.0 / t.y
			rect = Rect2(640.0 - t.x * fit / 2.0, 360.0 - 448.0, t.x * fit, 896.0)
		elif MODES[i].id == "gym":
			var sz := t * fit
			rect = Rect2(-40.0 - (sz.x - 1360.0) * 0.35, -40.0 - (sz.y - 800.0) * 0.70, sz.x, sz.y)
		else:
			var sz := t * fit
			rect = Rect2(rect.position - (sz - rect.size) / 2.0, sz)
		# A Sprite2D, not a Control: Controls snap to whole pixels, which turns a drift of ~1.4 px/s into a stutter.
		# A sprite moves by fractions of a pixel and the linear filter keeps that smooth.
		var spr := Sprite2D.new()
		spr.texture = tex
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		spr.centered = true
		spr.scale = Vector2.ONE * fit
		spr.position = rect.get_center()
		clip.add_child(spr)
		_bg_layer.add_child(clip)
		_bgs.append(clip)
		_ken_burns(spr, fit, rect.get_center())

## The slow drift of every backdrop: scale 1.04 -> 1.12 and a small pan, ping-ponging every 26 s.
func _ken_burns(spr: Sprite2D, fit: float, centre: Vector2) -> void:
	var move := func(k: float) -> void:
		k = k * k * (3.0 - 2.0 * k)   # smoothstep: ease in and out like the web's ease-in-out
		spr.scale = Vector2.ONE * fit * lerpf(1.04, 1.12, k)
		spr.position = centre + Vector2(lerpf(-18.0, 18.0, k), lerpf(8.0, -10.0, k))
	var t := create_tween().set_loops()
	t.tween_method(move, 0.0, 1.0, 26.0)
	t.tween_method(move, 1.0, 0.0, 26.0)

func _veil() -> void:
	var h := Gradient.new()
	h.offsets = PackedFloat32Array([0.0, 0.30, 0.55, 0.80, 1.0])
	h.colors = PackedColorArray([Color(VEIL, 0.92), Color(VEIL, 0.92), Color(VEIL, 0.45), Color(VEIL, 0.10), Color(VEIL, 0.10)])
	var v := Gradient.new()
	v.offsets = PackedFloat32Array([0.0, 0.55, 0.86, 1.0])
	v.colors = PackedColorArray([Color(VEIL, 0.0), Color(VEIL, 0.0), Color(VEIL, 0.96), Color(VEIL, 0.96)])
	for pair in [[h, Vector2(1, 0)], [v, Vector2(0, 1)]]:
		var tex := GradientTexture2D.new()
		tex.gradient = pair[0]
		tex.fill_from = Vector2.ZERO
		tex.fill_to = pair[1]
		var rect := TextureRect.new()
		rect.texture = tex
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(rect)

## 18 foam-coloured squares rising slowly, each on its own speed and phase.
func _motes() -> void:
	var vp := get_viewport_rect().size
	for i in 18:
		var m := ColorRect.new()
		m.size = Vector2(6, 6)
		m.color = Color(ChitaTheme.FOAM, 0.2 + (i % 4) * 0.12)
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var dur := 9.0 + float((i * 7) % 11)
		var phase := fmod(i * 3.7, 12.0) / dur
		m.position = Vector2(fmod(i * 71.0 * vp.x / 1280.0, vp.x), vp.y + 12.0 - (vp.y + 40.0) * phase)
		add_child(m)
		var t := create_tween()
		t.tween_property(m, "position:y", -28.0, dur * (1.0 - phase))
		t.tween_callback(func() -> void:
			var l := create_tween().set_loops()
			l.tween_callback(func() -> void: m.position.y = vp.y + 12.0)
			l.tween_property(m, "position:y", -28.0, dur))

func _util() -> void:
	var board := _util_button("Leaderboard", "res://assets/ui/menu/crown.png", Color.WHITE)
	board.glyph_scale = 2.0   # a 16px icon next to the 7px ones
	board.pressed.connect(func() -> void: board_pressed.emit())
	var settings := _util_button("Settings", "res://assets/ui/menu/icon_settings.png", Color.WHITE)
	settings.pressed.connect(func() -> void: settings_pressed.emit())
	var exit := _util_button("Exit", "res://assets/ui/menu/icon_exit.png", Color("#ffb3a3"))
	exit.pressed.connect(_ask_quit)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.anchor_left = 1.0
	row.anchor_right = 1.0
	row.offset_right = -36.0
	row.offset_top = 34.0
	row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	row.add_child(board)
	row.add_child(settings)
	row.add_child(exit)
	_stage.add_child(row)

func _util_button(label: String, icon_path: String, tint: Color) -> ChitaButton:
	var b := ChitaButton.new()
	b.text = label
	b.glyph = load(icon_path)
	b.glyph_tint = tint
	b.add_theme_font_size_override("font_size", 18)
	b.custom_minimum_size = Vector2(0, 50)
	b.pad_x = 16.0
	return b

func _pitch_block() -> void:
	# y positions are the prototype's (kick 180, h2 210, p 289, facts 360); the title label is nudged so its glyphs
	# sit where the CSS line box puts them
	_kick = Label.new()
	_kick.add_theme_font_override("font", ChitaTheme.DISPLAY)
	_kick.add_theme_font_size_override("font_size", 18)
	_kick.position = Vector2(56, 180)
	_stage.add_child(_kick)
	_title = Label.new()
	_title.add_theme_font_override("font", ChitaTheme.DISPLAY)
	_title.add_theme_font_size_override("font_size", 62)
	_title.add_theme_color_override("font_outline_color", ChitaTheme.INK)
	_title.add_theme_constant_override("outline_size", 4)
	_title.position = Vector2(56, 205)
	_stage.add_child(_title)
	_desc = Label.new()
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.custom_minimum_size.x = 540
	_desc.size = Vector2(540, 56)
	_desc.add_theme_font_override("font", ChitaTheme.TEXT_500)
	_desc.add_theme_font_size_override("font_size", 19)
	_desc.add_theme_constant_override("line_spacing", 4)
	_desc.position = Vector2(56, 289)
	_stage.add_child(_desc)
	_chips = HBoxContainer.new()
	_chips.add_theme_constant_override("separation", 8)
	_chips.position = Vector2(56, 360)
	_stage.add_child(_chips)

func _cards_row() -> void:
	for i in MODES.size():
		var m: Dictionary = MODES[i]
		var c := ModeCard.new()
		c.mode_name = m.name
		c.line = online_note if (m.id == "online" and online_note != "") else m.line
		c.key_text = str(i + 1)
		c.color = m.color
		c.thumb = load(m.img)
		c.rest_y = 720.0 - 78.0 - ModeCard.H
		c.position = Vector2(199.0 + i * (ModeCard.W + 15.0), c.rest_y)
		c.mouse_entered.connect(c.grab_focus)
		c.focus_entered.connect(_pick.bind(i, false))
		c.pressed.connect(_start.bind(i))
		_stage.add_child(c)
		_cards.append(c)

func _footer() -> void:
	var strip := ColorRect.new()   # the bar's backing spans the whole window; its content sits in the stage
	strip.color = Color(VEIL, 0.92)
	strip.anchor_top = 1.0
	strip.anchor_right = 1.0
	strip.anchor_bottom = 1.0
	strip.offset_top = -52.0
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(strip)
	move_child(strip, _stage.get_index())
	var line := ColorRect.new()
	line.color = ChitaTheme.INK
	line.anchor_right = 1.0
	line.offset_bottom = 3.0
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(line)
	var bar := Control.new()   # 1280 wide and centred, glued to the window's bottom edge
	bar.anchor_left = 0.5
	bar.anchor_right = 0.5
	bar.offset_left = -640.0
	bar.offset_right = 640.0
	bar.offset_bottom = 52.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(bar)
	var row := HBoxContainer.new()
	row.position = Vector2(28, 0)
	row.size = Vector2(1000, 49)
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(row)
	for pair in [["<>", "choose"], ["Enter", "play"], ["L", "leaderboard"], ["S", "settings"], ["Esc", "exit"]]:
		row.add_child(KeyCap.make(pair[0] if pair[0] != "<>" else "←→"))
		var l := Label.new()
		l.text = pair[1]
		l.add_theme_font_size_override("font_size", 16)
		l.add_theme_color_override("font_color", ChitaTheme.MUTED)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(l)
	_foot_right = Label.new()
	_foot_right.add_theme_font_override("font", ChitaTheme.TEXT_600)
	_foot_right.add_theme_font_size_override("font_size", 16)
	_foot_right.add_theme_color_override("font_color", ChitaTheme.CREAM)
	_foot_right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_foot_right.position = Vector2(780, 0)
	_foot_right.size = Vector2(472, 49)
	_foot_right.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(_foot_right)

func set_arena_name(_text: String) -> void:
	pass   # the footer follows the focused mode, like the prototype

# ---- exit dialog -----------------------------------------------------------------------------------------------

func _quit_modal() -> void:
	_quit = ColorRect.new()
	(_quit as ColorRect).color = Color(0.016, 0.039, 0.055, 0.7)
	_quit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_quit.visible = false
	add_child(_quit)
	var box := PanelContainer.new()
	box.theme_type_variation = &"HudPlate"
	box.add_theme_stylebox_override("panel", ChitaTheme.box(ChitaTheme.SLATE, ChitaTheme.INK, 3, 0, Vector4(28, 26, 28, 28)))
	box.custom_minimum_size = Vector2(440, 0)
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	_quit.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	box.add_child(v)
	var h := Label.new()
	h.text = "Leave Chita?"
	h.add_theme_font_override("font", ChitaTheme.DISPLAY)
	h.add_theme_font_size_override("font_size", 30)
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(h)
	var p := Label.new()
	p.text = "Your settings are saved. The sea will wait."
	p.add_theme_color_override("font_color", ChitaTheme.MUTED)
	p.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(p)
	var gap := Control.new()
	gap.custom_minimum_size.y = 12
	v.add_child(gap)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	_stay = ChitaButton.new()
	_stay.text = "Stay"
	_stay.custom_minimum_size = Vector2(150, 52)
	_stay.pressed.connect(_close_quit)
	row.add_child(_stay)
	var leave := ChitaButton.new()
	leave.text = "Exit game"
	leave.look = "coral"
	leave.custom_minimum_size = Vector2(150, 52)
	leave.pressed.connect(func() -> void: quit_pressed.emit())
	row.add_child(leave)

func _ask_quit() -> void:
	_quit.visible = true
	UiTone.no()
	_stay.grab_focus()

func _close_quit() -> void:
	_quit.visible = false
	_cards[maxi(_index, 0)].grab_focus()

# ---- behaviour -------------------------------------------------------------------------------------------------

func focus_first() -> void:
	_cards[maxi(_index, 0)].grab_focus()

func _pick(i: int, quiet := false) -> void:
	if i == _index:
		return
	var first := _index == -1
	_index = i
	var m: Dictionary = MODES[i]
	# backdrop: the new one fades in over the previous
	for n in _bgs.size():
		var on := n == i
		var was := _bgs[n].visible
		if on and not was:
			_bgs[n].move_to_front()
			_bgs[n].visible = true
			_bgs[n].modulate.a = 0.0 if not first else 1.0
			if not first:
				create_tween().tween_property(_bgs[n], "modulate:a", 1.0, 0.25).finished.connect(_hide_others.bind(i))
		elif not on and first:
			_bgs[n].visible = false
	_kick.text = m.kick
	_kick.add_theme_color_override("font_color", m.color)
	_title.text = m.title
	_desc.text = m.desc
	for c in _chips.get_children():
		_chips.remove_child(c)
		c.queue_free()
	for f in m.facts:
		var chip := Label.new()
		chip.text = f
		chip.add_theme_font_override("font", ChitaTheme.TEXT_600)
		chip.add_theme_font_size_override("font_size", 15)
		var s := StyleBoxFlat.new()
		s.bg_color = Color(0.043, 0.133, 0.188, 0.85)
		s.border_color = ChitaTheme.INK
		s.set_border_width_all(3)
		s.content_margin_left = 12   # the web chip's padding is 6 12 9 and its borders are inset shadows: they add no size
		s.content_margin_right = 12
		s.content_margin_top = 6
		s.content_margin_bottom = 9
		chip.add_theme_stylebox_override("normal", s)
		chip.draw.connect(func() -> void:
			chip.draw_rect(Rect2(3, chip.size.y - 4, chip.size.x - 6, 1), m.color))   # inset 0 -4px 0 mode colour, mostly under the 3px ink ring: 1px shows
		_chips.add_child(chip)
	_foot_right.text = m.foot
	if not quiet:
		UiTone.choose(i)
		UiTone.hover()
		_swap()

func _hide_others(keep: int) -> void:
	for n in _bgs.size():
		if n != keep:
			_bgs[n].visible = false

## The pitch text rises in: title, then description, then the chips.
func _swap() -> void:
	var parts: Array = [_title, _desc, _chips]
	for n in parts.size():
		var p: Control = parts[n]
		p.modulate.a = 0.0
		var rest := p.position.y
		var t := create_tween().set_parallel()
		t.tween_property(p, "modulate:a", 1.0, 0.2).set_delay(0.04 * n)
		t.tween_property(p, "position:y", rest, 0.3).from(rest + 14.0).set_delay(0.04 * n).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _start(i: int) -> void:
	if _busy:
		return
	_busy = true
	UiTone.ok()
	await get_tree().create_timer(0.12).timeout
	_busy = false
	mode_chosen.emit(MODES[i].id)

func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if not visible or k == null or not k.pressed or k.echo:
		return
	if _quit.visible:
		if k.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_close_quit()
		return
	match k.keycode:
		KEY_RIGHT:
			get_viewport().set_input_as_handled()
			_cards[(_index + 1) % _cards.size()].grab_focus()
		KEY_LEFT:
			get_viewport().set_input_as_handled()
			_cards[(_index + _cards.size() - 1) % _cards.size()].grab_focus()
		KEY_1, KEY_2, KEY_3:
			get_viewport().set_input_as_handled()
			var n := k.keycode - KEY_1
			_cards[n].grab_focus()
			_start(n)
		KEY_L:
			get_viewport().set_input_as_handled()
			UiTone.click()
			board_pressed.emit()
		KEY_S:
			get_viewport().set_input_as_handled()
			UiTone.click()
			settings_pressed.emit()
		KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_ask_quit()

## The prototype's backdrops are designed for 1280x720: scale them to cover the window and centre them.
func _fit_bg() -> void:
	if _bg_layer == null:
		return
	var k := maxf(size.x / 1280.0, size.y / 720.0)
	_bg_layer.scale = Vector2(k, k)
	_bg_layer.position = (size - Vector2(1280.0, 720.0) * k) / 2.0
