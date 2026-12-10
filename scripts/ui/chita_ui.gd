extends RefCounted
## Shared pieces of the redesigned menus (prototype: .plate.notch, .opt2, .seg, .sw, .rng2, .ps2, sub-screen scaffold).
## Not a class_name: use `const CU := preload("res://scripts/ui/chita_ui.gd")` and CU.Plate, CU.OptRow, CU.Seg ...

const T := preload("res://scripts/ui/chita_theme.gd")
const SOFT := preload("res://assets/ui/menu/soft_dim.gdshader")
const DIORAMA := preload("res://assets/ui/menu/diorama.png")

class H:
	static func text(s: String, px := 16, col := T.CREAM, font: Font = T.TEXT) -> Label:
		var l := Label.new()
		l.text = s
		l.add_theme_font_override("font", font)
		l.add_theme_font_size_override("font_size", px)
		l.add_theme_color_override("font_color", col)
		return l

	static func display(s: String, px := 26, col := T.CREAM) -> Label:
		return text(s, px, col, T.DISPLAY)

# ---- the notched plate (.plate.notch) -------------------------------------------------------------------------------

class PlateBox extends StyleBox:
	## Slate plate, 3px ink outline, 6px stepped corners, a pale top edge and a dark bottom edge.
	var fill_a := 1.0   ## < 1 for the HUD's see-through plates
	func _draw(canvas: RID, rect: Rect2) -> void:
		var w := rect.size.x
		var h := rect.size.y
		var o := rect.position
		var pts := PackedVector2Array([Vector2(0, 6), Vector2(3, 6), Vector2(3, 3), Vector2(6, 3), Vector2(6, 0), Vector2(w - 6, 0),
			Vector2(w - 6, 3), Vector2(w - 3, 3), Vector2(w - 3, 6), Vector2(w, 6), Vector2(w, h - 6), Vector2(w - 3, h - 6),
			Vector2(w - 3, h - 3), Vector2(w - 6, h - 3), Vector2(w - 6, h), Vector2(6, h), Vector2(6, h - 3), Vector2(3, h - 3),
			Vector2(3, h - 6), Vector2(0, h - 6)])
		for i in pts.size():
			pts[i] += o
		if fill_a < 1.0:   # see-through: fill first, then only the 3px frame, so the world shows through
			RenderingServer.canvas_item_add_rect(canvas, Rect2(o + Vector2(3, 3), Vector2(w - 6, h - 6)), Color(T.SLATE, fill_a))
			for r: Rect2 in [Rect2(6, 0, w - 12, 3), Rect2(6, h - 3, w - 12, 3), Rect2(0, 6, 3, h - 12), Rect2(w - 3, 6, 3, h - 12),
					Rect2(3, 3, 3, 3), Rect2(w - 6, 3, 3, 3), Rect2(3, h - 6, 3, 3), Rect2(w - 6, h - 6, 3, 3)]:
				RenderingServer.canvas_item_add_rect(canvas, Rect2(o + r.position, r.size), T.INK)
			return
		RenderingServer.canvas_item_add_polygon(canvas, pts, PackedColorArray([T.INK]))
		RenderingServer.canvas_item_add_rect(canvas, Rect2(o + Vector2(3, 3), Vector2(w - 6, h - 6)), Color(T.SLATE, fill_a))
		RenderingServer.canvas_item_add_rect(canvas, Rect2(o + Vector2(3, 3), Vector2(w - 6, 6)), Color(1, 1, 1, 0.07))
		RenderingServer.canvas_item_add_rect(canvas, Rect2(o + Vector2(3, h - 9), Vector2(w - 6, 6)), Color(0, 0, 0, 0.28))

## A plate drawn straight onto a canvas item (the HUD draws itself); `alpha` < 1 lets the world show through.
static func draw_plate(canvas: CanvasItem, rect: Rect2, alpha := 1.0) -> void:
	var s := PlateBox.new()
	s.fill_a = alpha
	s.draw(canvas.get_canvas_item(), rect)

static func plate_style(pad := Vector4(20, 16, 20, 18)) -> StyleBox:
	var s := PlateBox.new()
	s.content_margin_left = pad.x
	s.content_margin_top = pad.y
	s.content_margin_right = pad.z
	s.content_margin_bottom = pad.w
	return s

static func plate(pad := Vector4(20, 16, 20, 18)) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", plate_style(pad))
	return p

# ---- text -------------------------------------------------------------------------------------------------------------

static func text(s: String, px := 16, col := T.CREAM, font: Font = T.TEXT) -> Label:
	return H.text(s, px, col, font)

static func display(s: String, px := 26, col := T.CREAM) -> Label:
	return H.display(s, px, col)

# ---- an option row (.opt2) --------------------------------------------------------------------------------------------

class OptRow extends PanelContainer:
	## label + optional small description on the left, a control on the right; a gold bar marks hover and focus.
	var _hot := false

	func _init(title: String, about := "", control: Control = null, height := 54.0, ctl_width := 300.0) -> void:
		custom_minimum_size.y = height
		var box := StyleBoxFlat.new()
		box.bg_color = T.DEEP
		box.border_color = T.INK
		box.set_border_width_all(3)
		box.content_margin_left = 14
		box.content_margin_right = 14
		box.content_margin_top = 6
		box.content_margin_bottom = 6
		add_theme_stylebox_override("panel", box)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		add_child(row)
		var left := VBoxContainer.new()
		left.add_theme_constant_override("separation", 0)
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		left.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(left)
		left.add_child(H.text(title, 18, T.CREAM, T.TEXT_600))
		if about != "":
			left.add_child(H.text(about, 14, T.MUTED, T.TEXT))
		if control:
			var holder := HBoxContainer.new()
			holder.custom_minimum_size.x = ctl_width
			holder.alignment = BoxContainer.ALIGNMENT_END
			holder.add_child(control)
			row.add_child(holder)
		mouse_entered.connect(func() -> void: _set_hot(true))
		mouse_exited.connect(func() -> void: _set_hot(false))

	func _set_hot(on: bool) -> void:
		_hot = on
		var b := get_theme_stylebox("panel") as StyleBoxFlat
		b.border_color = T.SLATE2 if on else T.INK
		queue_redraw()

	func _process(_d: float) -> void:
		var f := get_viewport().gui_get_focus_owner()
		var focused := f != null and is_ancestor_of(f)
		if focused != _hot and not get_global_rect().has_point(get_global_mouse_position()):
			_set_hot(focused)

	func _draw() -> void:
		if _hot:
			draw_rect(Rect2(0, 0, 6, size.y), T.GOLD)

# ---- the arrow picker (.seg) --------------------------------------------------------------------------------------------

class ArrowBtn extends Button:
	## Same motion as ChitaButton: hover/focus lifts 3px in 0.08s and brightens, a press sinks 3px.
	var dir := 1
	var _lift := 0.0
	var _tween: Tween
	func _init(d: int) -> void:
		dir = d
		custom_minimum_size = Vector2(40, 40)
		focus_mode = Control.FOCUS_ALL
		for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		mouse_entered.connect(_sync)
		mouse_exited.connect(_sync)
		focus_entered.connect(_sync)
		focus_exited.connect(_sync)
		button_down.connect(func() -> void: _to(3.0))
		button_up.connect(_sync)

	func _sync() -> void:
		_to(-3.0 if ((is_hovered() or has_focus()) and not disabled) else 0.0)

	func _to(y: float) -> void:
		if _tween:
			_tween.kill()
		_tween = create_tween()
		_tween.tween_method(func(v: float) -> void:
			_lift = v
			queue_redraw(), _lift, y, 0.08)

	func _draw() -> void:
		var hover := (is_hovered() or has_focus()) and not disabled
		var fill := T.SEA if hover else T.SLATE2
		var edge := T.CREAM if (has_focus() and not is_hovered()) else T.INK
		var a := 0.35 if disabled else 1.0
		var o := Vector2(0, _lift)
		draw_rect(Rect2(o, size), Color(edge, a))
		draw_rect(Rect2(o + Vector2(3, 3), size - Vector2(6, 6)), Color(fill, a))
		draw_rect(Rect2(o + Vector2(3, size.y - 7), Vector2(size.x - 6, 4)), Color(0, 0, 0, 0.3 * a))
		var c := size / 2.0 - Vector2(0, 2) + o
		for k in range(-3, 4):   # a stepped chevron, 3px blocks, its tip on the side the arrow points to
			var off := absf(float(k)) * 3.0
			var x := (c.x - 6.0 + off) if dir < 0 else (c.x + 3.0 - off)
			draw_rect(Rect2(Vector2(x, c.y + k * 3.0 - 1.5), Vector2(3, 3)), Color(T.CREAM, a))

class Seg extends HBoxContainer:
	## [<] value [>]; step(-1) / step(+1) are called, then the owner rebuilds.
	var _step: Callable
	var left: ArrowBtn
	var right: ArrowBtn

	func _init(value: String, step: Callable, width := 150.0, tone := T.CREAM) -> void:
		_step = step
		add_theme_constant_override("separation", 6)
		left = ArrowBtn.new(-1)
		right = ArrowBtn.new(1)
		var label := H.display(value, 18, tone)
		label.custom_minimum_size.x = width
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(left)
		add_child(label)
		add_child(right)
		left.pressed.connect(func() -> void:
			UiTone.click()
			_step.call(-1))
		right.pressed.connect(func() -> void:
			UiTone.click()
			_step.call(1))
		left.mouse_entered.connect(UiTone.hover)
		right.mouse_entered.connect(UiTone.hover)

	func lock(on: bool) -> void:
		left.disabled = on
		right.disabled = on

# ---- toggle (.sw) and slider (.rng2) ------------------------------------------------------------------------------------

class Toggle extends Button:
	var _on := false
	var _x := 0.0   # 0..1, in 3 steps
	func _init(on: bool) -> void:
		_on = on
		_x = 1.0 if on else 0.0
		toggle_mode = true
		button_pressed = on
		custom_minimum_size = Vector2(64, 34)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		toggled.connect(func(v: bool) -> void:
			_on = v
			UiTone.click()
			var t := create_tween()
			t.tween_method(func(k: float) -> void:
				_x = floorf(k * 3.0) / 3.0
				queue_redraw(), _x, 1.0 if v else 0.0, 0.12))
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), T.CREAM if (has_focus() and not is_hovered()) else T.INK)
		draw_rect(Rect2(Vector2(3, 3), size - Vector2(6, 6)), T.INK)
		draw_rect(Rect2(Vector2(lerpf(4.0, 34.0, _x), 4), Vector2(26, 26)), T.FOAM if _on else T.MUTED)

static func thumb_texture() -> Texture2D:
	var img := Image.create(24, 36, false, Image.FORMAT_RGBA8)
	img.fill(T.INK)
	img.fill_rect(Rect2i(3, 3, 18, 30), T.GOLD)
	img.fill_rect(Rect2i(3, 29, 18, 4), T.GOLD_LO)
	return ImageTexture.create_from_image(img)

static func slider(value: float, lo := 0.0, hi := 100.0, step := 1.0) -> HSlider:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(200, 36)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var track := StyleBoxFlat.new()
	track.bg_color = T.INK
	track.border_color = T.INK
	track.set_border_width_all(3)
	track.content_margin_top = 7
	track.content_margin_bottom = 7
	var fill := StyleBoxFlat.new()
	fill.bg_color = T.FOAM
	fill.border_color = T.INK
	fill.set_border_width_all(3)
	fill.border_width_right = 0
	fill.content_margin_top = 7
	fill.content_margin_bottom = 7
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill)
	var th := thumb_texture()
	s.add_theme_icon_override("grabber", th)
	s.add_theme_icon_override("grabber_highlight", th)
	s.add_theme_icon_override("grabber_disabled", th)
	return s

# ---- sub-screen scaffold --------------------------------------------------------------------------------------------------

## The blurred, dimmed Diorama behind every sub-screen.
static func backdrop() -> Control:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var base := ColorRect.new()
	base.color = T.DEEP
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(base)
	var img := TextureRect.new()
	img.texture = DIORAMA
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	img.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	img.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	img.offset_left = -20.0
	img.offset_top = -20.0
	img.offset_right = 20.0
	img.offset_bottom = 20.0
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = SOFT
	img.material = mat
	root.add_child(img)
	return root

static func heading(s: String) -> Label:
	var l := display(s, 44)
	l.position = Vector2(52, 24)
	return l

## Bottom bar: hint on the left, buttons right-aligned.
static func bar(hint: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.anchor_left = 0.0
	row.anchor_right = 1.0
	row.anchor_top = 1.0
	row.anchor_bottom = 1.0
	row.offset_left = 52
	row.offset_right = -52
	row.offset_top = -80
	row.offset_bottom = -24
	row.add_theme_constant_override("separation", 12)
	var h := text(hint, 15, T.MUTED)
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(h)
	return row

static func button(label: String, action: Callable, look := "", width := 0.0) -> ChitaButton:
	var b := ChitaButton.new()
	b.text = label
	b.look = look
	b.custom_minimum_size = Vector2(width, 56)
	b.add_theme_font_size_override("font_size", 22)
	if action.is_valid():
		b.pressed.connect(action)
	return b

# ---- a player slot (.ps2) -----------------------------------------------------------------------------------------------

class Slot extends Control:
	var who := ""
	var initial := ""
	var tint := Color.WHITE
	var tags: Array = []      ## [[text, color], ...]
	var state := ""
	var state_col := T.FOAM
	var me := false
	var empty := false
	var h := 64.0
	var _dots := 0

	func _init(height := 64.0) -> void:
		h = height
		custom_minimum_size.y = height
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _ready() -> void:
		if empty:
			var t := create_tween().set_loops()
			t.tween_interval(0.3)
			t.tween_callback(func() -> void:
				_dots = (_dots + 1) % 4
				queue_redraw())

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, T.ALLY if me else (Color(T.INK, 0.75) if empty else T.INK))
		if not empty:
			draw_rect(r.grow(-3), T.DEEP)
		else:
			draw_rect(r.grow(-3), Color(0.04, 0.12, 0.17, 0.0))
		var av := 44.0 if h >= 60.0 else 34.0
		var ax := 14.0
		var ay := (h - av) / 2.0
		draw_rect(Rect2(ax, ay, av, av), T.INK)
		draw_rect(Rect2(ax + 3, ay + 3, av - 6, av - 6), T.SLATE if empty else tint)
		var fpx := 24 if h >= 60.0 else 19
		draw_string(T.DISPLAY, Vector2(ax, ay + av / 2.0 + fpx * 0.32), "?" if empty else initial, HORIZONTAL_ALIGNMENT_CENTER, av, fpx, T.MUTED if empty else T.INK)
		var x := ax + av + 12.0
		var npx := 19 if (empty or h < 60.0) else 22
		var shown := who + ".".repeat(_dots) if empty else who
		draw_string(T.DISPLAY, Vector2(x, h / 2.0 + npx * 0.32), shown, HORIZONTAL_ALIGNMENT_LEFT, -1, npx, T.MUTED if empty else T.CREAM)
		x += T.DISPLAY.get_string_size(who + ("..." if empty else ""), HORIZONTAL_ALIGNMENT_LEFT, -1, npx).x + 12.0
		for tg in tags:
			var tw := T.TEXT_700.get_string_size(tg[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 16.0
			draw_rect(Rect2(x, h / 2.0 - 10, tw, 20), tg[1])
			draw_string(T.TEXT_700, Vector2(x + 8, h / 2.0 + 5), tg[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, T.INK)
			x += tw + 8.0
		if state != "":
			var sw := T.TEXT_600.get_string_size(state, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
			draw_string(T.TEXT_600, Vector2(size.x - 14 - sw, h / 2.0 + 5), state, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, state_col)
