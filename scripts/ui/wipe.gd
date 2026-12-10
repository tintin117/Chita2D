extends CanvasLayer
## The prototype's screen wipe: a sea-coloured band with a stepped, notched leading edge sweeps left to right in
## 560 ms (14 steps). Whatever changes the screen runs at 240 ms, when the band covers it.
##   Wipe.to(func() -> void: ...)   run a screen change under the wipe
##   Wipe.scene("res://...tscn")    change scene under the wipe

const TIME := 0.56
const STEPS := 14.0
const SWAP_AT := 0.33
const EDGE_W := 90.0
## the notched edge, as fractions of its 90 px width and of the screen height (the prototype's clip-path)
const EDGE := [[0, 0], [.4, 0], [.4, .06], [.7, .06], [.7, .14], [.4, .14], [.4, .24], [.85, .24], [.85, .32], [.55, .32],
	[.55, .44], [1, .44], [1, .52], [.6, .52], [.6, .64], [.8, .64], [.8, .72], [.45, .72], [.45, .84], [.75, .84],
	[.75, .92], [.4, .92], [.4, 1], [0, 1]]

var _band: Control
var _t := -1.0
var _action := Callable()
var _swapped := false
var _ready_check := Callable()   # optional: the swap waits (band covering) until this returns true
var _settle := 0                 # frames to hold after the swap so the scene's build hitch happens under the band

func _ready() -> void:
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS
	_band = Control.new()
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_band.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_band.draw.connect(_paint)
	_band.visible = false
	add_child(_band)
	set_process(false)

func busy() -> bool:
	return _t >= 0.0

## Runs `action` once the band covers the screen. Without a wipe (already running) it just runs.
func to(action: Callable, wait_for: Callable = Callable()) -> void:
	if busy():
		action.call()
		return
	_action = action
	_ready_check = wait_for
	_settle = 0
	_swapped = false
	_t = 0.0
	_band.mouse_filter = Control.MOUSE_FILTER_STOP   # no clicks fall through while it sweeps
	_band.visible = true
	set_process(true)
	_band.queue_redraw()

## Loads the scene on a thread while the band sweeps, so the swap itself is just an instance + add.
func scene(path: String) -> void:
	ResourceLoader.load_threaded_request(path)
	to(func() -> void:
		var ps := ResourceLoader.load_threaded_get(path) as PackedScene
		if ps:
			get_tree().change_scene_to_packed(ps)
		else:
			get_tree().change_scene_to_file(path),
		func() -> bool: return ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_IN_PROGRESS)

func _process(delta: float) -> void:
	delta = minf(delta, 1.0 / 30.0)   # a hitch must never skip the sweep
	if _settle > 0:                   # the new scene is being built: keep the band where it is
		_settle -= 1
		_band.queue_redraw()
		return
	if not _swapped and _t + delta >= SWAP_AT and _ready_check.is_valid() and not _ready_check.call():
		_band.queue_redraw()          # still loading: hold, fully covering
		return
	_t += delta
	if not _swapped and _t >= SWAP_AT:
		_swapped = true
		_t = SWAP_AT
		if _action.is_valid():
			_action.call()
		_settle = 3                   # scene change is deferred; absorb its build frames under the band
		_band.queue_redraw()
		return
	if _t >= TIME:
		_t = -1.0
		_band.visible = false
		_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_process(false)
		return
	_band.queue_redraw()

func _paint() -> void:
	if _t < 0.0:
		return
	var vp := _band.size
	var p := floorf(clampf(_t / TIME, 0.0, 1.0) * STEPS) / STEPS   # steps(14)
	var w := vp.x + 640.0                                          # the web's inset: 0 -320px
	var x := -320.0 + lerpf(-1.2, 1.2, p) * w
	var sea := ChitaTheme.SEA
	_band.draw_rect(Rect2(x, 0, w - EDGE_W, vp.y), sea)
	var poly := PackedVector2Array()
	for pt in EDGE:
		poly.append(Vector2(x + w - EDGE_W + pt[0] * EDGE_W, pt[1] * vp.y))
	_band.draw_colored_polygon(poly, sea)
