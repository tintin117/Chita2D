class_name GymPanel extends PanelContainer
## The gym's side panel (top left): the picked hero, one-click hero swap, the gym tools and every setting.
## The arrow in the header (or Esc) folds it away. Gamepad focus is enabled only while the gym is paused for panel navigation.

signal hero_picked(index: int)
signal free_spells(on: bool)
signal fog_preview(on: bool)
signal reset
signal quit
signal controller_toggle_requested
signal controller_close_requested
signal keyboard_toggle_requested

const WIDTH := 264.0
const FONT := 16
const ROW := 26   ## button height
const FACE := 36.0   ## side of a hero card's picture

var _portrait: TextureRect
var _name: Label
var _role: Label
var _fold: Button
var _body: VBoxContainer
var _cards: Array[ChitaButton] = []
var controller_navigation := false
var _sheet: Image   ## the portrait atlas, read once for the crops

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = ArenaUi.THEME
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	custom_minimum_size.x = WIDTH
	position = Vector2(12, 12)
	var frame := ArenaUi.THEME.get_stylebox("panel", "Panel").duplicate() as StyleBox   # the thin frame: no room for the menus' one
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		frame.set_content_margin(side, 14.0)   # clear of the corner curls
	add_theme_stylebox_override("panel", frame)
	var box := VBoxContainer.new()
	add_child(box)

	var header := HBoxContainer.new()
	box.add_child(header)
	_portrait = ArenaUi.picture(null, Vector2(44, 44))
	header.add_child(_portrait)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(words)
	_name = ArenaUi.label("", 20, ArenaUi.SUN)
	_role = ArenaUi.label("", FONT, ArenaUi.MOSS)
	words.add_child(_name)
	words.add_child(_role)
	_fold = ArenaUi.button("<", toggle)
	_fold.custom_minimum_size.x = 28
	_fold.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_fold)

	_body = VBoxContainer.new()
	box.add_child(_body)
	_section("Hero   [Tab]")
	var heroes := Hero.pickable()   # the gym's hero indices count the unlocked secret heroes too
	var grid := GridContainer.new()
	grid.columns = 5 if heroes.size() > 12 else 4   # with a secret unlocked: still three rows, so the panel grows no taller
	_body.add_child(grid)
	var group := ButtonGroup.new()
	for i in heroes.size():
		var card := ArenaUi.button("", func() -> void: hero_picked.emit(i)) as ChitaButton
		card.theme_type_variation = &"SmallCard"
		card.toggle_mode = true
		card.button_group = group
		card.tooltip_text = heroes[i].display_name
		card.glyph = _face(heroes[i])   # ChitaButton paints over the native icon
		card.glyph_scale = FACE / card.glyph.get_width()
		card.pad_x = 0.0
		card.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # shrunk by an uneven factor: nearest would drop pixels
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if heroes[i].base_id != "":
			card.glyph_tint = heroes[i].tint.lerp(Color.WHITE, 0.4)
		grid.add_child(card)
		_cards.append(card)

	_section("Gym")
	var tools := HBoxContainer.new()   # one row: the panel must end above the HUD
	_body.add_child(tools)
	var free := ArenaUi.button("Free spells: Off", Callable())
	free.toggle_mode = true
	free.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	free.toggled.connect(func(on: bool) -> void:
		free.text = "Free spells: On" if on else "Free spells: Off"
		free_spells.emit(on))
	tools.add_child(free)
	tools.add_child(ArenaUi.button("Reset [R]", reset.emit))

	var debug := HBoxContainer.new()
	_body.add_child(debug)
	var debug_label := ArenaUi.label("DEBUG", FONT, ArenaUi.SUN)
	debug_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	debug.add_child(debug_label)
	var fog := ArenaUi.button("Fog: Off", Callable())
	fog.toggle_mode = true
	fog.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fog.toggled.connect(func(on: bool) -> void:
		fog.text = "Fog: On" if on else "Fog: Off"
		fog_preview.emit(on))
	debug.add_child(fog)

	_section("Settings")
	MatchOverlay.add_settings(_body, false)   # no room for the "Playtest" caption under "SETTINGS"
	_body.add_child(ArenaUi.button("Quit to menu", quit.emit))
	_compact(self)
	for card in _cards:   # after _compact: the hero cards are bigger than the text buttons
		card.custom_minimum_size = Vector2(56 if grid.columns == 4 else 44, 46)

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var pad := event as InputEventJoypadButton
	if pad and pad.button_index == JOY_BUTTON_START and pad.pressed:
		get_viewport().set_input_as_handled()
		controller_toggle_requested.emit()
		return
	if pad and pad.button_index == JOY_BUTTON_B and controller_navigation:
		get_viewport().set_input_as_handled()
		if not pad.pressed:
			controller_close_requested.emit()
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if controller_navigation:
			controller_close_requested.emit()
		else:
			keyboard_toggle_requested.emit()

## Marks hero `i` as the one being played.
func show_hero(i: int) -> void:
	var hero := Hero.pickable()[i]
	_portrait.texture = _face(hero)
	_name.text = hero.display_name
	_role.text = hero.archetype
	_cards[i].button_pressed = true   # the group lets go of the old card; `pressed` is not emitted
	for card in _cards:
		card.look = "gold" if card.button_pressed else ""

func toggle() -> void:
	_body.visible = not _body.visible
	_fold.text = "<" if _body.visible else ">"
	reset_size()   # shrink to the header when folded
	if controller_navigation:
		ArenaUi.defer_focus(_selected_card() if _body.visible else _fold)

func set_controller_navigation(active: bool) -> void:
	if active and not _body.visible:
		toggle()
	if not active:
		var focused := get_viewport().gui_get_focus_owner()
		if is_instance_valid(focused) and is_ancestor_of(focused):
			focused.release_focus()
	controller_navigation = active
	_set_controller_focus(self, active)
	if active:
		ArenaUi.defer_focus(_selected_card())

func body_open() -> bool:
	return _body.visible

func _selected_card() -> Control:
	for card in _cards:
		if card.button_pressed:
			return card
	return _fold

func _set_controller_focus(node: Node, enabled: bool) -> void:
	if node is Button or node is Slider:
		(node as Control).focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
	for child in node.get_children():
		_set_controller_focus(child, enabled)

## The hero's portrait with the empty border of its atlas cell cut off, so it reads at this size: the smallest square
## around what is painted (the heroes fill their cells differently, a fixed crop took the Paladin's head off).
func _face(hero: Hero) -> Texture2D:
	var face := ArenaUi.portrait(hero, Player.COLORS[0]) as AtlasTexture
	if _sheet == null:
		_sheet = face.atlas.get_image()
	var used := Rect2(_sheet.get_region(Rect2i(face.region)).get_used_rect())
	var side := maxf(used.size.x, used.size.y)
	var at := (used.get_center() - Vector2(side, side) / 2.0).clamp(Vector2.ZERO, face.region.size - Vector2(side, side)).round()
	face.region = Rect2(face.region.position + at, Vector2(side, side))
	return face

func _section(title: String) -> void:
	_body.add_child(ArenaUi.label(title.to_upper(), FONT, ArenaUi.SUN))

## Smaller text, rows and gaps than the full-screen menus use (the panel must end above the HUD). Focus stays off
## during play and turns on while the controller has paused the gym for menu navigation.
func _compact(node: Node) -> void:
	if node is BoxContainer or node is GridContainer:
		node.add_theme_constant_override("separation", 2 if node is VBoxContainer else 3)
		node.add_theme_constant_override("h_separation", 4)
		node.add_theme_constant_override("v_separation", 3)
	if node is Button or node is Slider:
		node.focus_mode = Control.FOCUS_NONE
	if node is Button:
		node.custom_minimum_size.y = ROW
		node.add_theme_font_size_override("font_size", FONT)
		if node.theme_type_variation == &"":
			node.theme_type_variation = &"SmallButton"
	elif node is Label and node != _name:
		node.add_theme_font_size_override("font_size", FONT)
	elif node is Slider:
		node.custom_minimum_size.y = 18
		node.theme_type_variation = &"SmallSlider"
	for child in node.get_children():
		_compact(child)
