class_name KeyCap extends Control
## The prototype's .key: a cream cap with a darker lip and a 2px ink edge, Pixelify text.

var label := ""
var px := 15

static func make(text: String, font_px := 15) -> KeyCap:
	var k := KeyCap.new()
	k.label = text
	k.px = font_px
	var w := ChitaTheme.DISPLAY.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x
	k.custom_minimum_size = Vector2(maxf(30.0, w + 14.0), 28.0 * font_px / 15.0)
	k.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	k.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return k

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, ChitaTheme.INK)
	draw_rect(r.grow(-2), ChitaTheme.CREAM)
	draw_rect(Rect2(Vector2(2, size.y - 6), Vector2(size.x - 4, 4)), Color("#b9ae8c"))
	var f := ChitaTheme.DISPLAY
	var asc := f.get_ascent(px)
	var desc := f.get_descent(px)
	draw_string(f, Vector2(0, (size.y - 3) / 2.0 + (asc - desc) / 2.0), label, HORIZONTAL_ALIGNMENT_CENTER, size.x, px, ChitaTheme.INK)
