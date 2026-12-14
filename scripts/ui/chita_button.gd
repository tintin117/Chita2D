class_name ChitaButton extends Button
## The prototype's .btn: a two-tone slate plate with a 3px ink border and a dark ledge. Hover/focus lifts it 3px
## and brightens it, a glint sweeps across in 8 steps, a press sinks it. Variants: "" (slate), "gold", "coral".
## Draws itself (text and glyph included) so the lift moves everything; the native text is hidden.

var look := "":                      ## "", "gold", "coral"
	set(v):
		look = v
		if _skin:
			_skin.queue_redraw()
var glyph: Texture2D                 ## optional pixel icon drawn left of the text
var glyph_tint := Color.WHITE
var glyph_scale := 3.0
var sounds := true
var align_left := false              ## text starts at the left padding instead of being centred
var pad_x := 22.0                    ## horizontal padding on each side of the content (the web's .btn padding)

var _skin: Control
var _hover := false
var _lift := 0.0                     ## -3 raised .. +3 pressed
var _glint := -1.0                   ## 0..1 sweep, <0 idle
var _tween: Tween
var _glint_tween: Tween
var _kb_focus := false               ## focus is only drawn (lift + cream edge) when it came from keys / pad, not from a screen's default focus
static var _last_was_key := false

const PAD := 8.0                     ## the skin extends past the control so the lift is not clipped

func _ready() -> void:
	if theme_type_variation == &"PrimaryButton":
		look = "gold"
	focus_mode = Control.FOCUS_ALL
	clip_contents = false
	var empty := StyleBoxEmpty.new()
	empty.content_margin_left = pad_x + ((glyph.get_width() * glyph_scale + (10.0 if text != "" else 0.0)) if glyph else 0.0)   # room for the glyph the skin draws
	empty.content_margin_right = pad_x
	empty.content_margin_top = 0
	empty.content_margin_bottom = 6
	for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(state, empty)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color", "font_hover_pressed_color"]:
		add_theme_color_override(c, Color(0, 0, 0, 0))
	if custom_minimum_size.y <= 0.0:
		custom_minimum_size.y = 52.0
	_skin = Control.new()
	_skin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skin.show_behind_parent = false
	_skin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_skin.offset_left = -PAD
	_skin.offset_top = -PAD
	_skin.offset_right = PAD
	_skin.offset_bottom = PAD
	_skin.draw.connect(_paint)
	add_child(_skin)
	mouse_entered.connect(func() -> void: _set_hover(true))
	mouse_exited.connect(func() -> void: _set_hover(false))
	focus_entered.connect(func() -> void:
		_kb_focus = _last_was_key
		if _kb_focus:
			_raise(-3.0, true))
	focus_exited.connect(func() -> void:
		_kb_focus = false
		_raise(0.0 if not _hover else -3.0, false))
	button_down.connect(func() -> void: _raise(3.0, false))
	button_up.connect(func() -> void: _raise(-3.0 if (_hover or _kb_focus) else 0.0, false))
	if sounds:
		pressed.connect(UiTone.click)
	resized.connect(_skin.queue_redraw)

func _input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5):
		_last_was_key = true
		if has_focus() and not _kb_focus and not disabled:   # the default-focused button shows its focus once keys are used
			_kb_focus = true
			_raise(-3.0, true)
	elif event is InputEventMouseButton or (event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length() > 0.0):
		_last_was_key = false
		if _kb_focus and not _hover:
			_kb_focus = false
			_raise(0.0, false)

func _set_hover(on: bool) -> void:
	_hover = on
	if disabled:
		return
	if on and sounds:
		UiTone.hover()
	_raise(-3.0 if (on or _kb_focus) else 0.0, on)

func _raise(to: float, glint: bool) -> void:
	if disabled:
		to = 0.0
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(_set_lift, _lift, to, 0.08)
	if glint and to < 0.0 and (_glint < 0.0 or _glint >= 1.0):
		if _glint_tween:
			_glint_tween.kill()
		_glint_tween = create_tween()
		_glint_tween.tween_method(func(t: float) -> void:
			_glint = floorf(t * 8.0) / 8.0
			_skin.queue_redraw(), 0.0, 1.0, 0.5)
		_glint_tween.tween_callback(func() -> void:
			_glint = -1.0
			_skin.queue_redraw())

func _set_lift(v: float) -> void:
	_lift = v
	_skin.queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_DISABLED or what == NOTIFICATION_ENABLED:
		if _skin:
			_skin.queue_redraw()

func _colors() -> Dictionary:
	match look:
		"gold":
			return {"top": ChitaTheme.GOLD_HI, "bot": ChitaTheme.GOLD, "ledge": ChitaTheme.GOLD_LO, "hi": Color(1, 1, 1, 0.35), "text": ChitaTheme.INK, "split": 0.46}
		"coral":
			return {"top": Color("#ff8a6e"), "bot": ChitaTheme.CORAL, "ledge": Color(0, 0, 0, 0.35), "hi": Color(1, 1, 1, 0.08), "text": ChitaTheme.INK, "split": 0.46}
	return {"top": ChitaTheme.SLATE2, "bot": ChitaTheme.SLATE, "ledge": Color(0, 0, 0, 0.35), "hi": Color(1, 1, 1, 0.08), "text": ChitaTheme.CREAM, "split": 0.5}

func _paint() -> void:
	var c := _colors()
	var pressed_now := _lift > 0.5
	var lit := _lift < -0.5
	var gain := 1.12 if lit else 1.0
	var grey := disabled
	var r := Rect2(Vector2(PAD, PAD + _lift), size)
	var edge := ChitaTheme.INK
	if _kb_focus and not _hover and not disabled:
		edge = ChitaTheme.CREAM
	var top: Color = c.top
	var bot: Color = c.bot
	var ledge: Color = c.ledge
	var hi: Color = c.hi
	var text_col: Color = c.text
	if grey:
		top = Color(top.get_luminance(), top.get_luminance(), top.get_luminance()) * 0.6
		bot = Color(bot.get_luminance(), bot.get_luminance(), bot.get_luminance()) * 0.6
		ledge = Color(0, 0, 0, 0.35)
		text_col = Color(text_col.get_luminance(), text_col.get_luminance(), text_col.get_luminance()) * 0.6
	top = Color(minf(top.r * gain, 1.0), minf(top.g * gain, 1.0), minf(top.b * gain, 1.0))
	bot = Color(minf(bot.r * gain, 1.0), minf(bot.g * gain, 1.0), minf(bot.b * gain, 1.0))
	_skin.draw_rect(r, edge)
	var inner := r.grow(-3.0)
	var split := inner.position.y + inner.size.y * float(c.split)
	_skin.draw_rect(Rect2(inner.position, Vector2(inner.size.x, split - inner.position.y)), top)
	_skin.draw_rect(Rect2(Vector2(inner.position.x, split), Vector2(inner.size.x, inner.end.y - split)), bot)
	if pressed_now:
		_skin.draw_rect(Rect2(inner.position, Vector2(inner.size.x, 6)), Color(0, 0, 0, 0.3))
	else:
		_skin.draw_rect(Rect2(inner.position, Vector2(inner.size.x, 6)), hi)
		_skin.draw_rect(Rect2(Vector2(inner.position.x, inner.end.y - 9), Vector2(inner.size.x, 9)), ledge)
	if _glint >= 0.0 and not grey:
		var w := inner.size.x
		var x := inner.position.x + lerpf(-1.1, 1.1, _glint) * w
		var band := PackedVector2Array([Vector2(x + w * 0.35, inner.end.y), Vector2(x + w * 0.45 + 14, inner.position.y), Vector2(x + w * 0.55 + 14, inner.position.y), Vector2(x + w * 0.45, inner.end.y)])
		for poly in Geometry2D.intersect_polygons(band, PackedVector2Array([inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y)])):
			_skin.draw_colored_polygon(poly, Color(1, 1, 1, 0.35))
	# content: glyph + text, centred, shifted up 3px like the web's bottom padding
	var font := get_theme_font("font")
	var px := get_theme_font_size("font_size")
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x if text != "" else 0.0
	var gw := glyph.get_width() * glyph_scale if glyph else 0.0
	var gap := 10.0 if (glyph and text != "") else 0.0
	var x0 := r.position.x + (pad_x if align_left else (r.size.x - (gw + gap + tw)) / 2.0)
	var cy := r.position.y + r.size.y / 2.0 - (0.0 if pressed_now else 3.0) + (3.0 if pressed_now else 0.0)
	if glyph:
		var gh := glyph.get_height() * glyph_scale
		_skin.draw_texture_rect(glyph, Rect2(Vector2(x0, cy - gh / 2.0), Vector2(gw, gh)), false, glyph_tint if not grey else Color(0.5, 0.5, 0.5))
	if text != "":
		var asc := font.get_ascent(px)
		var desc := font.get_descent(px)
		_skin.draw_string(font, Vector2(x0 + gw + gap, cy + (asc - desc) / 2.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, text_col)
