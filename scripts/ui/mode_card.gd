class_name ModeCard extends Button
## A main-menu mode card (prototype .mode): thumbnail, name, one line, key cap. Focus lifts and grows it, ringed in the
## mode's colour, brightens and zooms the thumbnail with a glint, runs corner brackets in, fills the bar and slides a
## gold "Play >" chip in. Positions are set by the parent; the lift is tweened on `position:y` against `rest_y`.

const W := 284.0
const H := 166.0
const SHADER := preload("res://assets/ui/menu/thumb_tone.gdshader")

var mode_name := ""
var line := ""
var key_text := "1"
var color := ChitaTheme.GOLD
var thumb: Texture2D
var rest_y := 0.0

var _f := 0.0            ## focus 0..1
var _bar := 0.0          ## bar fill, stepped
var _brk := 0.0          ## bracket slide, stepped
var _glint := -1.0
var _nudge := 0.0
var _press := false
var _img: TextureRect
var _mat: ShaderMaterial
var _clip: Control
var _top: Control
var _tw: Tween
var _fx: Tween
var _loop: Tween

func _ready() -> void:
	custom_minimum_size = Vector2(W, H)
	size = Vector2(W, H)
	pivot_offset = Vector2(W, H) / 2.0
	focus_mode = Control.FOCUS_ALL
	for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		add_theme_color_override(c, Color(0, 0, 0, 0))
	_clip = Control.new()
	_clip.position = Vector2(3, 3)
	_clip.size = Vector2(W - 6, 96)
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_clip)
	_img = TextureRect.new()
	_img.texture = thumb
	_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_img.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_img.position = Vector2(-12, -12)
	_img.size = Vector2(W - 6 + 24, 96 + 24)
	_img.pivot_offset = _img.size / 2.0
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_img.material = _mat
	_clip.add_child(_img)
	var over := Control.new()   # glint + bottom ink line drawn above the thumbnail
	over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.draw.connect(func() -> void:
		var s := over.size
		over.draw_rect(Rect2(0, s.y - 3, s.x, 3), ChitaTheme.INK)
		if _glint >= 0.0:
			var x := lerpf(-1.2, 1.2, _glint) * s.x
			var band := PackedVector2Array([Vector2(x + s.x * 0.38, s.y), Vector2(x + s.x * 0.46 + 30, 0), Vector2(x + s.x * 0.54 + 30, 0), Vector2(x + s.x * 0.46, s.y)])
			for poly in Geometry2D.intersect_polygons(band, PackedVector2Array([Vector2.ZERO, Vector2(s.x, 0), s, Vector2(0, s.y)])):
				over.draw_colored_polygon(poly, Color(1, 1, 1, 0.4)))
	over.name = "Over"
	_clip.add_child(over)
	_top = Control.new()   # brackets and the key cap sit above the thumbnail
	_top.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.draw.connect(_draw_top)
	add_child(_top)
	focus_entered.connect(func() -> void: _focus(true))
	focus_exited.connect(func() -> void: _focus(false))
	button_down.connect(func() -> void:
		_press = true
		_apply())
	button_up.connect(func() -> void:
		_press = false
		_apply())
	_loop = create_tween().set_loops()
	_loop.tween_interval(0.4)
	_loop.tween_callback(func() -> void:
		_nudge = 4.0 if _nudge == 0.0 else 0.0
		queue_redraw())
	_apply()

func _focus(on: bool) -> void:
	if _tw: _tw.kill()
	if _fx: _fx.kill()
	_tw = create_tween()
	_tw.tween_method(func(v: float) -> void:
		_f = v
		_apply(), _f, 1.0 if on else 0.0, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_fx = create_tween().set_parallel()
	_fx.tween_method(func(t: float) -> void:
		_bar = floorf(t * 6.0) / 6.0
		queue_redraw(), _bar, 1.0 if on else 0.0, 0.3)
	_fx.tween_method(func(t: float) -> void:
		_brk = floorf(t * 3.0) / 3.0
		queue_redraw()
		_top.queue_redraw(), _brk, 1.0 if on else 0.0, 0.25)
	if on:
		_fx.tween_method(func(t: float) -> void:
			_glint = floorf(t * 10.0) / 10.0
			_clip.get_node("Over").queue_redraw(), 0.0, 1.0, 0.6)
		_fx.chain().tween_callback(func() -> void:
			_glint = -1.0
			_clip.get_node("Over").queue_redraw())

func _apply() -> void:
	var lift := -12.0 * _f + (8.0 if _press else 0.0)
	position.y = rest_y + lift
	var s := (1.0 + 0.09 * _f) * (0.99 / 1.09 if _press else 1.0)
	scale = Vector2(s, s)
	z_index = 3 if _f > 0.01 else 0
	_mat.set_shader_parameter("sat", lerpf(0.55, 1.0, _f))
	_mat.set_shader_parameter("bright", lerpf(0.6, 1.0, _f))
	_img.scale = Vector2.ONE * lerpf(1.0, 1.18, _f)
	_img.position = Vector2(-12, -12) + Vector2(-10, -4) * _f
	queue_redraw()
	if _top:
		_top.queue_redraw()

func _draw() -> void:
	var f := _f
	var r := Rect2(Vector2.ZERO, Vector2(W, H))
	if f > 0.01:   # the ring and the drop shadow that go with the lift
		draw_rect(Rect2(Vector2(3, 12), Vector2(W - 6, H - 3)), Color(0, 0, 0, 0.45 * f))
		draw_rect(r.grow(3), ChitaTheme.INK)
	draw_rect(r, color if f > 0.5 else ChitaTheme.INK)
	draw_rect(r.grow(-3), ChitaTheme.SLATE)
	draw_rect(Rect2(Vector2(3, H - 3 - 8 - 2 * f), Vector2(W - 6, 8 + 2 * f)), Color(0, 0, 0, 0.35))
	# bar
	if _bar > 0.0:
		draw_rect(Rect2(3, H - 8, (W - 6) * _bar, 5), color)
	# name and line
	var kf := ChitaTheme.DISPLAY
	var name_col := ChitaTheme.GOLD_HI if f > 0.5 else ChitaTheme.CREAM
	draw_string(kf, Vector2(14, 106 + 20), mode_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, name_col)
	draw_string(ChitaTheme.TEXT_500, Vector2(14, 135 + 12), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ChitaTheme.MUTED)
	# Play > chip
	if f > 0.02:
		var chip_w := 63.0
		var chip := Rect2(Vector2(W - 10 - chip_w + 16.0 * (1.0 - f) + _nudge * f, H - 16 - 30), Vector2(chip_w, 30))
		var al := clampf(f * 1.5, 0.0, 1.0)
		draw_rect(chip, Color(ChitaTheme.INK, al))
		var ci := chip.grow(-3)
		draw_rect(Rect2(ci.position, Vector2(ci.size.x, ci.size.y * 0.46)), Color(ChitaTheme.GOLD_HI, al))
		draw_rect(Rect2(ci.position + Vector2(0, ci.size.y * 0.46), Vector2(ci.size.x, ci.size.y * 0.54)), Color(ChitaTheme.GOLD, al))
		draw_rect(Rect2(ci.position + Vector2(0, ci.size.y - 4), Vector2(ci.size.x, 4)), Color(ChitaTheme.GOLD_LO, al))
		draw_string(kf, chip.position + Vector2(0, 19), "Play >", HORIZONTAL_ALIGNMENT_CENTER, chip_w, 15, Color(ChitaTheme.INK, al))

func _draw_top() -> void:
	# corner brackets, sliding in
	if _brk > 0.0:
		var m := 6.0 * (1.0 - _brk)
		var a := Vector2(7 + m, 7 + m)
		_top.draw_rect(Rect2(a, Vector2(14, 3)), color)
		_top.draw_rect(Rect2(a, Vector2(3, 14)), color)
		var b := Vector2(W - 7 - m, H - 7 - m)
		_top.draw_rect(Rect2(b - Vector2(14, 3), Vector2(14, 3)), color)
		_top.draw_rect(Rect2(b - Vector2(3, 14), Vector2(3, 14)), color)
	# key cap at 0.75 scale, top right
	var kf := ChitaTheme.DISPLAY
	var cap := Rect2(Vector2(W - 9 - 22.5, 9), Vector2(22.5, 21))
	_top.draw_rect(cap, ChitaTheme.INK)
	_top.draw_rect(cap.grow(-1.5), ChitaTheme.CREAM)
	_top.draw_rect(Rect2(cap.position + Vector2(1.5, cap.size.y - 4.5), Vector2(cap.size.x - 3, 3)), Color("#b9ae8c"))
	_top.draw_string(kf, cap.position + Vector2(0, 15), key_text, HORIZONTAL_ALIGNMENT_CENTER, cap.size.x, 12, ChitaTheme.INK)

