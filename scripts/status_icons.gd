class_name StatusIcons extends RefCounted
## Status badges (Dota's buff bar): a dark coin with a glyph, a ring that drains as the time runs out (red for
## debuffs, green for buffs) and the stack count. Glyphs are drawn, not textures, so any size stays crisp.

const BUFF_RING := Color(0.45, 0.95, 0.45)
const DEBUFF_RING := Color(1.0, 0.32, 0.28)

## One badge of radius `r` at `c`. `frac` 0..1 = time left (1 = full ring, INF timers pass 1).
static func badge(ci: CanvasItem, c: Vector2, r: float, id: String, frac: float, stacks := 1, pop := 0.0) -> void:
	var d := Modifiers.def(id)
	var col: Color = d.get("color", Color.WHITE)
	r *= 1.0 + 0.45 * pop   # a fresh badge pops in
	ci.draw_circle(c, r + 1.5, Color(0, 0, 0, 0.85))
	ci.draw_circle(c, r, Color(0.1, 0.09, 0.12, 0.92))
	var ring: Color = DEBUFF_RING if d.get("debuff", false) else BUFF_RING
	ci.draw_arc(c, r - 1.0, 0.0, TAU, 20, Color(ring, 0.25), 2.0)
	ci.draw_arc(c, r - 1.0, -PI / 2.0, -PI / 2.0 + TAU * clampf(frac, 0.0, 1.0), 20, ring, 2.0)
	glyph(ci, d.get("glyph", ""), c, r * 0.62, col)
	if stacks > 1:
		var font := ThemeDB.fallback_font
		var at := c + Vector2(r * 0.15, r + 3.0)
		ci.draw_string_outline(font, at, str(stacks), HORIZONTAL_ALIGNMENT_LEFT, -1, int(r * 1.1), 3, Color.BLACK)
		ci.draw_string(font, at, str(stacks), HORIZONTAL_ALIGNMENT_LEFT, -1, int(r * 1.1), Color.WHITE)

## A row of badges centred on `c`: entries from Modifiers.shown() (plus any the caller adds).
static func row(ci: CanvasItem, c: Vector2, r: float, entries: Array, pops := {}) -> void:
	var gap := r * 2.0 + 3.0
	var x0 := c.x - gap * (entries.size() - 1) / 2.0
	for i in entries.size():
		var e: Dictionary = entries[i]
		var frac: float = 1.0 if e.total == INF or e.total <= 0.0 else e.left / e.total
		badge(ci, Vector2(x0 + gap * i, c.y), r, e.id, frac, e.stacks, pops.get(e.id, 0.0))

static func _poly(ci: CanvasItem, c: Vector2, s: float, pts: Array, col: Color) -> void:
	var out := PackedVector2Array()
	for p: Vector2 in pts:
		out.append(c + p * s)
	ci.draw_colored_polygon(out, col)

static func _line(ci: CanvasItem, c: Vector2, s: float, pts: Array, col: Color, w := 2.0) -> void:
	var out := PackedVector2Array()
	for p: Vector2 in pts:
		out.append(c + p * s)
	ci.draw_polyline(out, col, w, true)

## Glyph `kind` in a box of half-size `s` round `c`.
static func glyph(ci: CanvasItem, kind: String, c: Vector2, s: float, col: Color) -> void:
	var w := maxf(s * 0.28, 1.5)
	match kind:
		"stun":   # a five-point star
			var pts := []
			for i in 10:
				var a := -PI / 2.0 + i * PI / 5.0
				pts.append(Vector2(cos(a), sin(a)) * (1.0 if i % 2 == 0 else 0.45))
			_poly(ci, c, s, pts, col)
		"frost":   # a snowflake
			for i in 3:
				var a := i * PI / 3.0
				var v := Vector2(cos(a), sin(a)) * s
				ci.draw_line(c - v, c + v, col, w)
		"hourglass":
			_poly(ci, c, s, [Vector2(-0.8, -1), Vector2(0.8, -1), Vector2(0, 0)], col)
			_poly(ci, c, s, [Vector2(0, 0), Vector2(0.8, 1), Vector2(-0.8, 1)], col)
		"egg":
			var pts := []
			for i in 16:
				var a := i * TAU / 16.0
				pts.append(Vector2(cos(a) * 0.7, sin(a) * (0.95 if sin(a) < 0.0 else 0.8) + 0.1))
			_poly(ci, c, s, pts, col)
		"chain":   # two links
			ci.draw_arc(c + Vector2(-0.4, 0) * s, s * 0.5, 0.0, TAU, 12, col, w)
			ci.draw_arc(c + Vector2(0.4, 0) * s, s * 0.5, 0.0, TAU, 12, col, w)
		"slow":   # a spiral (a snail's shell)
			var pts := []
			for i in 18:
				var t := i / 17.0
				var a := t * TAU * 1.6
				pts.append(Vector2(cos(a), sin(a)) * (0.15 + 0.85 * t))
			_line(ci, c, s, pts, col, w)
		"weak":   # an arrow down
			_poly(ci, c, s, [Vector2(-0.3, -1), Vector2(0.3, -1), Vector2(0.3, 0.1), Vector2(0.8, 0.1), Vector2(0, 1), Vector2(-0.8, 0.1), Vector2(-0.3, 0.1)], col)
		"up":   # an arrow up
			_poly(ci, c, s, [Vector2(-0.3, 1), Vector2(0.3, 1), Vector2(0.3, -0.1), Vector2(0.8, -0.1), Vector2(0, -1), Vector2(-0.8, -0.1), Vector2(-0.3, -0.1)], col)
		"cloud":
			for p: Vector2 in [Vector2(-0.45, 0.2), Vector2(0.45, 0.2), Vector2(0, -0.2)]:
				ci.draw_circle(c + p * s, s * 0.5, col)
		"eye":
			_poly(ci, c, s, [Vector2(-1, 0), Vector2(-0.5, -0.55), Vector2(0.5, -0.55), Vector2(1, 0), Vector2(0.5, 0.55), Vector2(-0.5, 0.55)], col)
			ci.draw_circle(c, s * 0.32, Color(0.1, 0.09, 0.12))
		"flame":
			_poly(ci, c, s, [Vector2(0, -1), Vector2(0.45, -0.3), Vector2(0.7, 0.3), Vector2(0.4, 0.85), Vector2(-0.4, 0.85), Vector2(-0.7, 0.3), Vector2(-0.3, -0.1)], col)
			_poly(ci, c, s, [Vector2(0, -0.1), Vector2(0.3, 0.4), Vector2(0, 0.8), Vector2(-0.3, 0.4)], Color(1, 0.95, 0.6))
		"crack":   # a cracked guard: off balance
			ci.draw_arc(c, s * 0.85, 0.0, TAU, 16, col, w)
			_line(ci, c, s, [Vector2(-0.2, -0.85), Vector2(0.15, -0.25), Vector2(-0.15, 0.2), Vector2(0.2, 0.85)], col, w)
		"halo":
			ci.draw_arc(c + Vector2(0, -0.45) * s, s * 0.7, 0.0, TAU, 16, col, w)
			ci.draw_circle(c + Vector2(0, 0.45) * s, s * 0.4, col)
		"parry":   # crossed blades
			_line(ci, c, s, [Vector2(-0.9, -0.9), Vector2(0.9, 0.9)], col, w)
			_line(ci, c, s, [Vector2(0.9, -0.9), Vector2(-0.9, 0.9)], col, w)
		"spin":
			for k in 3:
				var a := k * TAU / 3.0
				ci.draw_arc(c, s * 0.8, a, a + 1.4, 8, col, w)
		"shield":
			_poly(ci, c, s, [Vector2(-0.8, -0.85), Vector2(0.8, -0.85), Vector2(0.75, 0.1), Vector2(0, 1), Vector2(-0.75, 0.1)], col)
		"horns":
			_poly(ci, c, s, [Vector2(-0.9, -1), Vector2(-0.2, 0.2), Vector2(-0.7, 0.6)], col)
			_poly(ci, c, s, [Vector2(0.9, -1), Vector2(0.7, 0.6), Vector2(0.2, 0.2)], col)
		"bolt":
			_poly(ci, c, s, [Vector2(0.2, -1), Vector2(-0.6, 0.15), Vector2(-0.05, 0.15), Vector2(-0.2, 1), Vector2(0.6, -0.15), Vector2(0.05, -0.15)], col)
		"target":
			ci.draw_arc(c, s * 0.7, 0.0, TAU, 16, col, w)
			for v: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				ci.draw_line(c + v * s * 0.35, c + v * s, col, w)
		"sword":
			_line(ci, c, s, [Vector2(-0.8, 0.8), Vector2(0.8, -0.8)], col, w * 1.3)
			_line(ci, c, s, [Vector2(-0.75, 0.25), Vector2(-0.25, 0.75)], col, w)
		# --- resources (Extraction) and gear slots
		"wood":   # a log, end on
			_poly(ci, c, s, [Vector2(-1, -0.45), Vector2(0.5, -0.45), Vector2(0.5, 0.45), Vector2(-1, 0.45)], col)
			ci.draw_circle(c + Vector2(0.5, 0) * s, s * 0.45, col.lightened(0.25))
			ci.draw_arc(c + Vector2(0.5, 0) * s, s * 0.22, 0.0, TAU, 10, col.darkened(0.4), maxf(w * 0.6, 1.0))
		"stone":
			_poly(ci, c, s, [Vector2(-0.9, 0.6), Vector2(-0.6, -0.4), Vector2(0.1, -0.8), Vector2(0.8, -0.3), Vector2(0.9, 0.6)], col)
		"iron":   # an ingot
			_poly(ci, c, s, [Vector2(-0.6, -0.4), Vector2(0.6, -0.4), Vector2(0.95, 0.5), Vector2(-0.95, 0.5)], col)
		"veg":   # a carrot
			_poly(ci, c, s, [Vector2(-0.45, -0.45), Vector2(0.45, -0.45), Vector2(0, 1)], col)
			_line(ci, c, s, [Vector2(0, -0.45), Vector2(-0.3, -1)], Color(0.45, 0.85, 0.35), w)
			_line(ci, c, s, [Vector2(0, -0.45), Vector2(0.3, -1)], Color(0.45, 0.85, 0.35), w)
		"meat":   # a drumstick
			ci.draw_circle(c + Vector2(-0.25, -0.25) * s, s * 0.6, col)
			_line(ci, c, s, [Vector2(0.1, 0.1), Vector2(0.8, 0.8)], Color(0.95, 0.92, 0.85), w * 1.2)
		"herb":   # a leaf
			_poly(ci, c, s, [Vector2(0, -1), Vector2(0.6, -0.2), Vector2(0, 0.9), Vector2(-0.6, -0.2)], col)
			_line(ci, c, s, [Vector2(0, -0.8), Vector2(0, 1)], col.darkened(0.4), maxf(w * 0.6, 1.0))
		"seed":
			for p: Vector2 in [Vector2(-0.45, 0.3), Vector2(0.45, 0.3), Vector2(0, -0.4)]:
				ci.draw_circle(c + p * s, s * 0.32, col)
		"essence":   # a crystal
			_poly(ci, c, s, [Vector2(0, -1), Vector2(0.6, -0.2), Vector2(0, 1), Vector2(-0.6, -0.2)], col)
			_poly(ci, c, s, [Vector2(0, -1), Vector2(0.25, -0.2), Vector2(0, 1)], col.lightened(0.4))
		"ring":   # trinket
			ci.draw_arc(c + Vector2(0, 0.2) * s, s * 0.6, 0.0, TAU, 14, col, w)
			_poly(ci, c, s, [Vector2(0, -1), Vector2(0.3, -0.6), Vector2(0, -0.3), Vector2(-0.3, -0.6)], col.lightened(0.3))
		"hammer":
			_line(ci, c, s, [Vector2(-0.7, 0.8), Vector2(0.3, -0.2)], col, w * 1.2)
			_poly(ci, c, s, [Vector2(-0.1, -0.9), Vector2(0.9, 0.1), Vector2(0.55, 0.45), Vector2(-0.45, -0.55)], col)
		"bag":
			ci.draw_circle(c + Vector2(0, 0.2) * s, s * 0.75, col)
			_poly(ci, c, s, [Vector2(-0.3, -0.5), Vector2(0.3, -0.5), Vector2(0.45, -0.95), Vector2(-0.45, -0.95)], col)
		"check":
			_line(ci, c, s, [Vector2(-0.8, 0), Vector2(-0.2, 0.6), Vector2(0.8, -0.6)], col, w * 1.3)
		"heart":
			ci.draw_circle(c + Vector2(-0.38, -0.3) * s, s * 0.45, col)
			ci.draw_circle(c + Vector2(0.38, -0.3) * s, s * 0.45, col)
			_poly(ci, c, s, [Vector2(-0.82, -0.15), Vector2(0.82, -0.15), Vector2(0, 0.9)], col)
		"skull":
			ci.draw_circle(c + Vector2(0, -0.15) * s, s * 0.75, col)
			_poly(ci, c, s, [Vector2(-0.45, 0.35), Vector2(0.45, 0.35), Vector2(0.4, 0.95), Vector2(-0.4, 0.95)], col)
			var hole := Color(0.08, 0.07, 0.1)
			ci.draw_circle(c + Vector2(-0.3, -0.1) * s, s * 0.22, hole)
			ci.draw_circle(c + Vector2(0.3, -0.1) * s, s * 0.22, hole)
		"splash":   # a drop over two waves: drowned
			_poly(ci, c, s, [Vector2(0, -1), Vector2(0.4, -0.25), Vector2(0.3, 0.1), Vector2(0, 0.2), Vector2(-0.3, 0.1), Vector2(-0.4, -0.25)], col)
			for y in [0.5, 0.9]:
				_line(ci, c, s, [Vector2(-1, y), Vector2(-0.5, y - 0.2), Vector2(0, y), Vector2(0.5, y - 0.2), Vector2(1, y)], col, w)
		"bomb":
			ci.draw_circle(c + Vector2(-0.1, 0.2) * s, s * 0.75, col)
			_line(ci, c, s, [Vector2(0.35, -0.4), Vector2(0.7, -0.85)], col, w)
			ci.draw_circle(c + Vector2(0.8, -0.95) * s, s * 0.2, Color(1.0, 0.7, 0.2))
		"meteor":
			ci.draw_circle(c + Vector2(0.3, 0.3) * s, s * 0.55, col)
			for k in 3:
				var o := Vector2(-0.2 * k, -0.2 + 0.2 * k)
				_line(ci, c, s, [Vector2(-0.1, -0.1) + o, Vector2(-0.9, -0.9) + o], col, w * 0.8)
		"spikes":
			for k in 6:
				var a := k * TAU / 6.0
				ci.draw_line(c + Vector2(cos(a), sin(a)) * s * 0.3, c + Vector2(cos(a), sin(a)) * s, col, w)
		_:
			ci.draw_circle(c, s * 0.5, col)
