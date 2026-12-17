class_name MenuSettings extends Control
## The full-screen Settings of the redesign: groups on the left, the group's options on the right.
## Every change applies at once and is saved (PlaySettings / ClientDisplay), so there is no Apply step.

const CU := preload("res://scripts/ui/chita_ui.gd")
const T := preload("res://scripts/ui/chita_theme.gd")
const GROUPS := [["Gameplay", "How fighting feels."], ["Video", "Window, screen and cursor."], ["Audio", "Sound levels."]]

var _group := 0
var _panel: PanelContainer
var _rail: VBoxContainer
var _body: VBoxContainer
var _stage: Control
var _crt_toggle: Button

func _ready() -> void:
	theme = ArenaUi.THEME
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
	PlaySettings.load_once()
	ClientDisplay.fullscreen_changed.connect(func(_on: bool) -> void:
		if visible and _group == 1:
			_build_panel())
	ClientDisplay.crt_changed.connect(func(on: bool) -> void:
		if is_instance_valid(_crt_toggle) and _crt_toggle.is_visible_in_tree():
			_crt_toggle.button_pressed = on)

func open() -> void:
	show()
	_build()

func close() -> void:
	hide()

func _unhandled_input(event: InputEvent) -> void:
	if visible and ArenaUi.back_pressed(event):
		get_viewport().set_input_as_handled()
		UiTone.click()
		Wipe.to(close)

func _build() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	add_child(CU.backdrop())
	_stage = Control.new()
	_stage.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_stage.offset_left = -640.0
	_stage.offset_right = 640.0
	_stage.offset_top = -360.0
	_stage.offset_bottom = 360.0
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)
	_stage.add_child(CU.heading("Settings"))
	_rail = VBoxContainer.new()
	_rail.add_theme_constant_override("separation", 8)
	_rail.position = Vector2(52, 112)
	_rail.custom_minimum_size.x = 240
	_stage.add_child(_rail)
	for i in GROUPS.size():
		var b := ChitaButton.new()
		b.text = GROUPS[i][0]
		b.align_left = true
		b.look = "gold" if i == _group else ""
		b.custom_minimum_size = Vector2(240, 56)
		b.add_theme_font_size_override("font_size", 20)
		b.pressed.connect(func() -> void:
			_group = i
			_build())
		_rail.add_child(b)
	_panel = CU.plate(Vector4(22, 18, 22, 20))
	_panel.anchor_right = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = 316
	_panel.offset_top = 112
	_panel.offset_right = -52
	_panel.offset_bottom = -92
	_panel.clip_contents = true
	_stage.add_child(_panel)
	var bar := CU.bar("Changes apply at once and are saved.")
	_stage.add_child(bar)
	bar.add_child(CU.button("Back", func() -> void: Wipe.to(close)))
	bar.add_child(CU.button("Reset group", _reset))
	_build_panel()
	var list: Array = []
	for c in _rail.get_children():
		list.append(c)
	if not list.is_empty():
		(list[_group] as Control).grab_focus.call_deferred()

func _build_panel() -> void:
	for c in _panel.get_children():
		_panel.remove_child(c)
		c.queue_free()
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_panel.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 6)
	scroll.add_child(_body)
	var h := CU.display(GROUPS[_group][0], 26)
	_body.add_child(h)
	_body.add_child(CU.text(GROUPS[_group][1], 15, T.MUTED))
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	_body.add_child(gap)
	match _group:
		0:
			_gameplay()
		1:
			_video()
		2:
			_audio()

func _toggle(title: String, about: String, on: bool, set_to: Callable) -> Button:
	var t := CU.Toggle.new(on)
	t.toggled.connect(func(v: bool) -> void: set_to.call(v))
	_body.add_child(CU.OptRow.new(title, about, t, 66.0, 300.0))
	return t

func _choice(title: String, about: String, value: String, step: Callable, locked := false) -> void:
	var seg := CU.Seg.new(value, func(d: int) -> void:
		step.call(d)
		_build_panel(), 150.0)
	seg.lock(locked)
	_body.add_child(CU.OptRow.new(title, about, seg, 66.0, 300.0))

func _gameplay() -> void:
	_choice("Attack aim", "Where your basic attack goes.", "Move direction" if PlaySettings.aim_facing else "Mouse", func(_d: int) -> void:
		PlaySettings.aim_facing = not PlaySettings.aim_facing
		PlaySettings.save())
	_toggle("Melee step-in", "Melee basics take a small step toward the target.", PlaySettings.melee_step, func(v: bool) -> void:
		PlaySettings.melee_step = v
		PlaySettings.save())
	_toggle("Bot state labels", "Debug: what each bot is thinking.", PlaySettings.bot_debug, func(v: bool) -> void:
		PlaySettings.bot_debug = v
		PlaySettings.save())

func _video() -> void:
	_toggle("Fullscreen", "F11 toggles fullscreen.", ClientDisplay.is_fullscreen(), ClientDisplay.set_fullscreen)
	_crt_toggle = _toggle("CRT filter", "F10 toggles scanlines across the whole game.", PlaySettings.crt_enabled, ClientDisplay.set_crt_enabled)
	var count := DisplayServer.get_screen_count()
	var cur := get_window().current_screen
	_choice("Monitor", "Which screen the game opens on.", "%d of %d" % [cur + 1, count], func(d: int) -> void:
		ClientDisplay.set_monitor(posmod(get_window().current_screen + d, count)), count < 2)
	_toggle("Custom cursor", "The game's pixel cursor.", PlaySettings.custom_cursor, ClientDisplay.set_custom_cursor)

func _audio() -> void:
	var bus := AudioServer.get_bus_index("Master")
	var level := 0.0 if AudioServer.is_bus_mute(bus) else db_to_linear(AudioServer.get_bus_volume_db(bus))
	var s := CU.slider(roundf(level * 100.0), 0.0, 100.0, 5.0)
	var num := CU.display(str(roundi(level * 100.0)), 18)
	num.custom_minimum_size.x = 44
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	num.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.add_child(s)
	box.add_child(num)
	s.value_changed.connect(func(v: float) -> void:
		num.text = str(roundi(v))
		var k := v / 100.0
		AudioServer.set_bus_mute(bus, is_zero_approx(k))
		if k > 0.0:
			AudioServer.set_bus_volume_db(bus, linear_to_db(k)))
	_body.add_child(CU.OptRow.new("Master volume", "Everything.", box, 66.0, 300.0))

func _reset() -> void:
	UiTone.click()
	match _group:
		0:
			PlaySettings.aim_facing = false
			PlaySettings.melee_step = false
			PlaySettings.bot_debug = false
			PlaySettings.save()
		1:
			ClientDisplay.set_fullscreen(false)
			ClientDisplay.set_custom_cursor(true)
			ClientDisplay.set_crt_enabled(true)
		2:
			var bus := AudioServer.get_bus_index("Master")
			AudioServer.set_bus_mute(bus, false)
			AudioServer.set_bus_volume_db(bus, 0.0)
	_build_panel()
