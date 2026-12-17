extends Node
## Local display controls shared by the menus and matches.

signal fullscreen_changed(enabled: bool)
signal crt_changed(enabled: bool)

const CURSOR := preload("res://assets/ui/mouse-cursor.png")
const CURSOR_TIP := Vector2(4, 3)
const CRT_SCENE := preload("res://scenes/ui/crt.tscn")

var _crt: CanvasLayer

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	PlaySettings.load_once()
	_apply_cursor()
	_apply_monitor()
	if DisplayServer.get_name() != "headless":
		_crt = CRT_SCENE.instantiate() as CanvasLayer
		_crt.visible = PlaySettings.crt_enabled
		add_child(_crt)

func _exit_tree() -> void:
	if PlaySettings.custom_cursor:
		Input.set_custom_mouse_cursor(null, Input.CURSOR_ARROW)

func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_F10:
			set_crt_enabled(not PlaySettings.crt_enabled)
		KEY_F11:
			set_fullscreen(not is_fullscreen())
		_:
			return
	get_viewport().set_input_as_handled()

func set_crt_enabled(enabled: bool) -> void:
	if PlaySettings.crt_enabled == enabled:
		return
	PlaySettings.crt_enabled = enabled
	if _crt:
		_crt.visible = enabled
	PlaySettings.save()
	crt_changed.emit(enabled)

func is_fullscreen() -> bool:
	return get_window().mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]

func set_fullscreen(enabled: bool) -> void:
	if is_fullscreen() == enabled:
		return
	get_window().mode = Window.MODE_FULLSCREEN if enabled else Window.MODE_WINDOWED
	fullscreen_changed.emit(is_fullscreen())

func set_monitor(index: int) -> void:
	PlaySettings.monitor = index
	PlaySettings.save()
	_apply_monitor()

## A saved screen that is no longer plugged in is ignored (and kept for when it comes back).
func _apply_monitor() -> void:
	if PlaySettings.monitor >= 0 and PlaySettings.monitor < DisplayServer.get_screen_count():
		get_window().current_screen = PlaySettings.monitor

func set_custom_cursor(enabled: bool) -> void:
	PlaySettings.custom_cursor = enabled
	PlaySettings.save()
	_apply_cursor()

func _apply_cursor() -> void:
	if PlaySettings.custom_cursor:
		Input.set_custom_mouse_cursor(CURSOR, Input.CURSOR_ARROW, CURSOR_TIP)
	else:
		Input.set_custom_mouse_cursor(null, Input.CURSOR_ARROW)
