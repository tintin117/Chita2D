## Author: Trieu Lai
## StormPx (load with preload: `const StormPx := preload("res://spells/storm_px.gd")`).
## Pixel drawing for the Sorcerer's lightning (Chain Lightning, Thunderstorm). Art space: 1 art px = PX world px,
## origin at the drawing node, so every effect sits on one world-aligned grid that matches the hero sprites. Flat
## palette (LightningBolt's colours), no anti-aliasing. Lightning Strike and the hit knot are baked sheets (LightningPx).

const PX := LightningBolt.PX

static func px(c: CanvasItem, p: Vector2, col: Color) -> void:
	c.draw_rect(Rect2(p.round() * PX, Vector2(PX, PX)), col)

## A line `w` art px thick at any angle: one rect per step across the minor axis, so diagonals stay solid.
static func thick(c: CanvasItem, a: Vector2, b: Vector2, w: int, col: Color) -> void:
	var d := b - a
	var n := int(maxf(absf(d.x), absf(d.y)))
	var h := w >> 1
	var across := Vector2(1, w) if absf(d.x) >= absf(d.y) else Vector2(w, 1)
	var shift := Vector2(0, h) if absf(d.x) >= absf(d.y) else Vector2(h, 0)
	for i in n + 1:
		var p := (a + d * (float(i) / maxi(n, 1))).round()
		c.draw_rect(Rect2((p - shift) * PX, across * PX), col)

static func poly(c: CanvasItem, pts: PackedVector2Array, w: int, col: Color) -> void:
	for i in range(1, pts.size()):
		thick(c, pts[i - 1], pts[i], w, col)

## Outline, body and core in one call: widths and colours from the outside in.
static func layered(c: CanvasItem, pts: PackedVector2Array, widths: Array, cols: Array) -> void:
	for i in widths.size():
		poly(c, pts, widths[i], cols[i])

## Every other segment only: a channel breaking up.
static func broken(c: CanvasItem, pts: PackedVector2Array, col: Color) -> void:
	for i in range(1, pts.size(), 2):
		thick(c, pts[i - 1], pts[i], 1, col)

## A jagged path from a to b, offsets across the line, pinned at both ends.
static func jag(rng: RandomNumberGenerator, a: Vector2, b: Vector2, step := 10.0, amp := 5) -> PackedVector2Array:
	var length := a.distance_to(b)
	var n := maxi(2, int(length / step))
	var side := (b - a).orthogonal() / maxf(length, 1.0)
	var pts := PackedVector2Array([a])
	for i in range(1, n):
		pts.append(a.lerp(b, float(i) / n) + side * rng.randi_range(-amp, amp))
	pts.append(b)
	return pts

## Short side forks off a path (for the big bolts).
static func forks(rng: RandomNumberGenerator, pts: PackedVector2Array, count: int) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	if pts.size() < 5:
		return out
	for _i in count:
		var at := pts[rng.randi_range(1, pts.size() - 3)]
		var dir := (pts[pts.size() - 1] - pts[0]).normalized().rotated(rng.randf_range(-1.1, 1.1))
		out.append(jag(rng, at, at + dir * rng.randi_range(10, 20), 5.0, 2))
	return out

## A filled ellipse, one rect per row.
static func blob(c: CanvasItem, at: Vector2, rx: float, ry: float, col: Color) -> void:
	if rx < 0.5 or ry < 0.5:
		px(c, at, col)
		return
	for y in range(-int(ry), int(ry) + 1):
		var half := floorf(rx * sqrt(maxf(0.0, 1.0 - pow(y / ry, 2.0))))
		c.draw_rect(Rect2((at.round() + Vector2(-half, y)) * PX, Vector2(2.0 * half + 1.0, 1.0) * PX), col)

## A pop of single pixels flying out from `at`; `k` 0..1 through its life.
static func burst(c: CanvasItem, at: Vector2, k: float, rng_seed: int, n := 8, reach := 10.0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	for _i in n:
		var a := rng.randf() * TAU
		var d := (2.0 + reach * k) * rng.randf_range(0.6, 1.0)
		px(c, at + Vector2(cos(a) * d, sin(a) * d * 0.6), LightningBolt.WHITE if k < 0.4 else LightningBolt.C2)

static var _bands := {}

## A dithered band just inside a ring of radius `r` (art px), cached: thousands of pixels, drawn as one texture.
static func band_texture(r: int, width: int, density: float, col: Color) -> Texture2D:
	var key := "%d %d %.2f %s" % [r, width, density, col.to_html()]
	if _bands.has(key):
		return _bands[key]
	var img := Image.create_empty(2 * r + 1, 2 * r + 1, false, Image.FORMAT_RGBA8)
	var inner := r - width
	for y in range(-r, r + 1):   # only the annulus is visited: a full square at r = 213 would hitch the first cast
		var outer_x := int(sqrt(float(r * r - y * y)))
		var inner_x := int(ceil(sqrt(maxf(0.0, float(inner * inner - y * y))))) if absi(y) < inner else 0
		for x in range(-outer_x, outer_x + 1):
			if absi(x) < inner_x:
				continue
			var d := sqrt(float(x * x + y * y))
			if d <= r and d > inner:
				var fade := 1.0 - (r - d) / width   # densest at the rim
				if density * fade > LightningBolt.bayer(x, y):
					img.set_pixel(x + r, y + r, col)
	var tex := ImageTexture.create_from_image(img)
	_bands[key] = tex
	return tex

static func band(c: CanvasItem, center: Vector2, r: int, width: int, density: float, col: Color) -> void:
	var tex := band_texture(r, width, density, col)
	c.draw_texture_rect(tex, Rect2((center.round() - Vector2(r, r)) * PX, Vector2(2 * r + 1, 2 * r + 1) * PX), false)

## A dashed circle that turns by `phase` art px; `dash` 0 = solid.
static func ring(c: CanvasItem, center: Vector2, r: float, col: Color, dash := 0, phase := 0) -> void:
	var n := int(TAU * r)
	for i in n:
		if dash > 0 and floori(float(i + phase) / dash) % 2 == 1:
			continue
		var a := i * TAU / n
		px(c, center + Vector2(cos(a), sin(a)) * r, col)
