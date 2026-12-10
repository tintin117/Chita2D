extends Node2D
## Gym arena: a small room for trying a hero before a match (starts on Net.my_hero).
## Three dummies: one facing you (front), one facing away (its back is yours: backstabs), one off to the side so line
## and area skills (Shadow Rush, Arrow Rain, Meteor) catch more than one. Dummies slide when knocked back and say when
## a stun or freeze lands. The side panel (GymPanel) swaps heroes and holds the tools and settings. Keys: Tab /
## Shift+Tab swap hero, R resets the dummies and cooldowns and fills the ult, Esc shows / hides the panel. A gamepad's
## Start opens the paused panel controls; B closes them.
## Free spells (panel toggle): the skill is ready again after FREE_CD and the ult is always full. The basic keeps its pace.

const FREE_CD := 0.4   ## not 0: a button held for a few frames would cast once per frame
const DUMMY_SPOTS := [[Vector2(60, 0), Vector2.LEFT], [Vector2(260, -150), Vector2.RIGHT], [Vector2(230, 170), Vector2.UP]]

var _map: WorldMap
var _player: Player
var _hud: Hud
var _cam: GameCamera
var _dummies: Array[Dummy] = []
var _hero_i := 0
var _panel: GymPanel
var _free_spells := false

func _ready() -> void:
	_map = WorldMap.new()
	add_child(_map)
	_map.generate_gym()

	for spot: Array in DUMMY_SPOTS:
		var d := Dummy.new()
		d.position = _map.spawn_point + spot[0]
		d.aim_dir = spot[1]
		_map.add_child(d)
		_dummies.append(d)

	_cam = GameCamera.new()
	add_child(_cam)
	var heroes := Hero.pickable()
	_hero_i = maxi(heroes.find(Hero.by_id(Net.my_hero)), 0)
	_spawn_hero(_map.spawn_point + Vector2(-260, 0))
	var fog := FogOverlay.new()
	fog.preview_targets.assign(_dummies)
	fog.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(fog)

	var ui := CanvasLayer.new()
	ui.layer = 10
	var hint := Label.new()
	hint.text = "WASD / LS move   LMB / X basic   RMB / B skill   Space / A dash\nF / E / Y ult   Esc / Start: panel   D-pad: navigate   A: select   B: close"
	hint.theme = ArenaUi.THEME
	hint.add_theme_font_size_override("font_size", 18)
	hint.add_theme_stylebox_override("normal", ArenaUi.THEME.get_stylebox("panel", "HudPlate"))
	hint.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	hint.offset_left = GymPanel.WIDTH + 32.0
	hint.offset_right = -16.0
	hint.offset_top = 12.0
	hint.offset_bottom = 66.0
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ui.add_child(hint)
	_panel = GymPanel.new()
	_panel.hero_picked.connect(_swap_hero)
	_panel.free_spells.connect(func(on: bool) -> void: _free_spells = on)
	_panel.fog_preview.connect(func(on: bool) -> void:
		fog.preview_enabled = on
		_player.queue_redraw())
	_panel.reset.connect(_reset)
	_panel.quit.connect(_quit)
	_panel.controller_toggle_requested.connect(_toggle_controller_panel)
	_panel.controller_close_requested.connect(_close_controller_panel)
	_panel.keyboard_toggle_requested.connect(_toggle_keyboard_panel)
	ui.add_child(_panel)
	add_child(ui)
	var overlay: Node = preload("res://scenes/ui/combat_overlay.gd").new()   # the ult burst, ready tag and the glows, so they can be tried here
	overlay.arena = self
	add_child(overlay)
	_panel.show_hero(_hero_i)

## A mouse button over the panel is a click on it, not an attack.
func _physics_process(_delta: float) -> void:
	_player.pointer_on_ui = _panel.get_global_rect().has_point(_panel.get_global_mouse_position())
	if _free_spells:
		_apply_free_spells()

func _apply_free_spells() -> void:
	for i in range(1, _player.cooldowns.size()):
		_player.cooldowns[i] = minf(_player.cooldowns[i], FREE_CD)
	_player.ult_charge = _player.hero.ult_cost

## (Re)builds the hero at `pos` with Hero.pickable()[_hero_i], and its HUD.
func _spawn_hero(pos: Vector2) -> void:
	if is_instance_valid(_player):
		_player.queue_free()
	if is_instance_valid(_hud):
		_hud.queue_free()
	_player = Player.new()
	_player.hero = Hero.pickable()[_hero_i]
	_player.display_name = Net.my_name
	_player.position = pos
	_map.add_child(_player)
	_cam.target = _player
	_cam.global_position = pos
	_hud = Hud.new()
	_hud.with_sheet = false
	_hud.online = true
	add_child(_hud)
	_hud.add_player(_player)

func _swap_hero(i: int) -> void:
	_hero_i = i
	_spawn_hero(_player.global_position)
	_panel.show_hero(i)

func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_TAB:
			var n := Hero.pickable().size()
			_swap_hero((_hero_i + (n - 1 if key.shift_pressed else 1)) % n)
			get_viewport().set_input_as_handled()
		KEY_U:
			_player.ult_charge = _player.hero.ult_cost
			_player.float_text("ULT FILLED", Color(0.85, 0.5, 1.0), 20)
			get_viewport().set_input_as_handled()
		KEY_R:
			_reset()
			get_viewport().set_input_as_handled()

func _quit() -> void:
	get_tree().paused = false
	_panel.set_controller_navigation(false)
	get_tree().change_scene_to_file(Net.MENU_SCENE)

func _toggle_controller_panel() -> void:
	if _panel.controller_navigation:
		_close_controller_panel()
	else:
		_panel.set_controller_navigation(true)
		get_tree().paused = true

func _toggle_keyboard_panel() -> void:
	_panel.toggle()

func _close_controller_panel() -> void:
	_panel.set_controller_navigation(false)
	if _panel.body_open():
		_panel.toggle()
	get_tree().paused = false

func _exit_tree() -> void:
	get_tree().paused = false

func _reset() -> void:
	for i in _dummies.size():
		_dummies[i].knock = Vector2.ZERO
		_dummies[i].position = _map.spawn_point + DUMMY_SPOTS[i][0]
		_dummies[i].aim_dir = DUMMY_SPOTS[i][1]
	for i in _player.cooldowns.size():
		_player.cooldowns[i] = 0.0
	_player.dash_charges = Player.MAX_DASH
	_player.ult_charge = _player.hero.ult_cost
	_player.heal(_player.max_hp)
	_player.float_text("RESET", Color(0.8, 0.9, 1.0), 20)
