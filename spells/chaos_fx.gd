class_name ChaosFx extends Node2D
## Chaos Lord's effects share the 32x16 arena tile projection.

const CLEAVE := "chaos_cleave"
const BLAST := "chaos_blast"
const GROUND_SCALE := Vector2(1.0, 0.5)
const EDGE := Color("#b642cb")
const ECHO := Color("#7155cc")
const LIGHT := Color("#f4d6ff")
const VOID := Color("#231633")
const RIFT_PINK := Color("#ff6ecc")
const RIFT_BLUE := Color("#9c96ff")

enum Shape { STRIKE, BURST, RELEASE, FIZZLE }

var _shape := Shape.STRIKE
var _power := 0.0
var _age := 0.0
var _life := 0.25
var _direction := Vector2.RIGHT

static func is_impact(cause: String) -> bool:
	return cause == CLEAVE or cause == BLAST

static func ground_distance(offset: Vector2) -> float:
	return (offset / GROUND_SCALE).length()

## Frame 8 is the painted contact pose. The same physics clock opens the hit.
static func cleave_frame(age: float, windup: float, recovery_end: float) -> int:
	if age < windup:
		return mini(floori(8.0 * age / windup), 7)
	return 8 + mini(floori(7.0 * inverse_lerp(windup, recovery_end, age)), 6)

static func victim_impact(victim: Node2D, cause: String, direction: Vector2, power: float) -> void:
	var at := victim.global_position + Vector2(0, -25)
	_spawn(victim.get_parent(), at, direction, power, Shape.STRIKE if cause == CLEAVE else Shape.BURST)

static func release(parent: Node, origin: Vector2, direction: Vector2, power: float, behind := false) -> void:
	var aperture := _spawn(parent, origin, direction, power, Shape.RELEASE)
	if behind:
		aperture.z_index = -1

static func fizzle(parent: Node, at: Vector2, direction: Vector2, power: float) -> void:
	_spawn(parent, at + Vector2(0, -28), direction, power, Shape.FIZZLE)

static func _spawn(parent: Node, at: Vector2, direction: Vector2, power: float, shape: Shape) -> ChaosFx:
	var node := ChaosFx.new()
	node._shape = shape
	node._power = clampf(power, 0.0, 1.0)
	node._direction = direction
	node._life = 0.30 if shape == Shape.BURST else (0.25 if shape == Shape.STRIKE else 0.16)
	node.z_index = 18 if shape == Shape.STRIKE or shape == Shape.BURST else 4
	parent.add_child(node)
	node.global_position = at
	return node

static func draw_boundary(canvas: CanvasItem, direction: Vector2, angle: float, reach: float,
		age: float, windup: float, active: float) -> void:
	var heading := (direction / GROUND_SCALE).angle()
	var progress := clampf((age - windup) / active, 0.0, 1.0)
	var opacity := lerpf(0.20, 0.62, smoothstep(0.0, windup, age)) * (1.0 - progress)
	if opacity <= 0.0:
		return
	# Mark the reach with open ground ticks. The animated blade carries the swipe.
	for i in 7:
		var radial := Vector2.from_angle(heading + angle * (i / 6.0 - 0.5))
		var axis := radial * GROUND_SCALE
		var tangent := radial.orthogonal() * GROUND_SCALE
		var tip := axis * reach
		var foot := tip - axis * (9.0 if i == 0 or i == 6 else 6.0)
		canvas.draw_polyline(PackedVector2Array([foot - tangent * 3.0, tip, foot + tangent * 3.0]),
			Color(RIFT_BLUE if i % 3 != 0 else LIGHT, opacity), 1.5)

static func draw_bolt(canvas: CanvasItem, at: Vector2, heading: Vector2, age: float, power: float, echo := 0.0) -> void:
	var axis := heading.normalized()
	var cross := axis.orthogonal()
	var k := lerpf(0.87, 1.23, power)
	var tick := floori(age * 30.0)
	if echo > 0.0:
		for i in 2:
			var lane := cross * (6.0 * (i * 2 - 1)) * k
			var offset := lane + axis * (3.0 * posmod(tick + i, 3))
			draw_shard(canvas, (at + offset).round(), axis, lerpf(10.0, 3.0, echo), 2.0,
				RIFT_BLUE if i == 0 else RIFT_PINK, (1.0 - echo) * 0.66)
		return
	# A dark slit between two broken, opposing blades. The bright tips remain
	# distinct on both grass and stone, even when the ghost trail bends.
	for i in 2:
		var side := float(i * 2 - 1)
		var flicker := float(posmod(tick + i, 3) - 1)
		var rim := cross * side * k
		var tip := at + axis * 17.0 * k
		var leading := at + axis * 3.0 * k + rim * (10.0 + flicker)
		var elbow := at - axis * 14.0 * k + rim * 7.0
		var tail := at - axis * (30.0 - 3.0 * flicker) * k + rim * 12.0
		var color := RIFT_PINK if i == 0 else RIFT_BLUE
		var inner := at - axis * 2.0 * k + rim * 2.0
		canvas.draw_colored_polygon(PackedVector2Array([tip, leading, elbow, tail, inner]), VOID)
		canvas.draw_polyline(PackedVector2Array([tail, elbow, leading, tip]), color, 2.0)
		canvas.draw_line(leading, tip, LIGHT, 1.5)
		draw_shard(canvas, (tail - axis * 5.0 * k).round(), axis, 5.0, 2.0, color, 0.62)
	draw_shard(canvas, at, axis, 16.0 * k, 2.5 * k, LIGHT, 1.0)

static func draw_shard(canvas: CanvasItem, at: Vector2, axis: Vector2, length: float,
		width: float, color: Color, opacity: float) -> void:
	var cross := axis.orthogonal() * width
	var tip := at + axis * length
	var tail := at - axis * length * 0.53
	canvas.draw_colored_polygon(PackedVector2Array([tip, at + cross, tail, at - cross]), Color(color, opacity))
	canvas.draw_line(tip, at + cross, Color(LIGHT, opacity * 0.8), 1.0)

func _draw_launch(axis: Vector2, t: float, k: float) -> void:
	var fade := 1.0 - t
	var cross := axis.orthogonal()
	for side: float in [-1.0, 1.0]:
		var arm := cross * side * k
		var tip := axis * (13.0 + 24.0 * t) * k
		var split := arm * (10.0 + 15.0 * t)
		var bend := split - axis * 8.0 * k
		var tip_back := arm * (5.0 + 7.0 * t) - axis * (19.0 + 9.0 * t) * k
		var path := PackedVector2Array([tip_back, bend, split + axis * 4.0 * k, tip])
		draw_polyline(path, Color(VOID, fade * 0.8), 5.0)
		draw_polyline(path, Color(RIFT_BLUE if side < 0.0 else RIFT_PINK, fade), 2.0)
		draw_shard(self, bend - axis * 10.0 * t, axis, 6.0, 2.0, LIGHT, fade)
	draw_shard(self, Vector2.ZERO, axis, maxf(1.0, 14.0 * k * fade), 2.0, LIGHT, fade)

func _draw_shatter(axis: Vector2, t: float, k: float, hit: bool) -> void:
	var fade := 1.0 - smoothstep(0.12, 1.0, t)
	var expansion := 1.0 - (1.0 - t) * (1.0 - t)
	var count := 10 if hit else 4
	if hit and t < 0.37:
		var open := smoothstep(0.0, 0.30, t)
		draw_shard(self, Vector2.ZERO, axis.orthogonal(), (13.0 + 14.0 * open) * k,
			(6.0 - 4.0 * open) * k, VOID, 1.0 - open * 0.5)
		draw_shard(self, Vector2.ZERO, axis.orthogonal(), 16.0 * k, 2.0 * k, LIGHT, 1.0 - open)
	for i in count:
		var ray := axis.rotated((i + 0.5) * TAU / count)
		var at := (ray * (6.0 + expansion * (17.0 + 5.0 * (i % 3))) * k).round()
		var color := RIFT_PINK if i % 2 == 0 else RIFT_BLUE
		draw_shard(self, at, ray.rotated(t * 0.5), (5.0 + 3.0 * (i % 3)) * k, 2.5 * k, color, fade)
		if hit:
			var chip := (at + ray.orthogonal() * (4.0 + 8.0 * t)).round()
			draw_rect(Rect2(chip, Vector2(2, 2)), Color(color, fade * 0.72))

func _draw_cut(axis: Vector2, t: float, k: float) -> void:
	var fade := 1.0 - smoothstep(0.05, 0.67, t)
	var diagonal := Vector2(0.86 if axis.x >= 0.0 else -0.86, -0.51)
	var upper := diagonal * (12.0 + 8.0 * t) * k
	var lower := -upper
	var split := diagonal.orthogonal() * (2.0 + 5.0 * t) * k
	draw_polyline(PackedVector2Array([lower, -split, upper]), Color(VOID, fade), 5.0)
	draw_polyline(PackedVector2Array([lower, -split, upper]), Color(LIGHT, fade), 2.0)
	draw_line(lower + split, upper + split, Color(RIFT_PINK, fade * 0.85), 1.5)
	for i in 4:
		var ray := diagonal.rotated((i - 1.5) * 0.9)
		var at := ray * (10.0 + 20.0 * t) * k
		draw_shard(self, at.round(), ray, 3.0 + i % 2, 1.5, RIFT_BLUE, fade)

func _process(delta: float) -> void:
	_age += delta
	if _age >= _life:
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	var k := lerpf(0.69, 1.13, _power)
	var t := clampf(_age / _life, 0.0, 1.0)
	var axis := _direction.normalized() if _direction != Vector2.ZERO else Vector2.RIGHT
	match _shape:
		Shape.STRIKE: _draw_cut(axis, t, k)
		Shape.RELEASE: _draw_launch(axis, t, k)
		Shape.BURST: _draw_shatter(axis, t, k * 1.18, true)
		Shape.FIZZLE: _draw_shatter(axis, t, k * 0.52, false)
