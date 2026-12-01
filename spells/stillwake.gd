class_name Stillwake extends Spell
## Chaos Lord ult: stop time in a disk projected onto the arena floor at the cursor. Everyone inside but him (allies too) is held in stopped time
## for as long as the field lasts, anyone who walks in is caught for what is left, and he moves and swings freely in it.
## Loaded Dice sets the length: BASE x roll (0.4 .. 2.8 s). The hold ignores the stun immunity (it is the ult) and
## starts it when time runs again (Player.chrono_hold). Runs on every peer.

const MAX_RANGE := 450.0
const RADIUS := 180.0
const BASE := 0.8
const RELEASE_TIME := 0.22

static func spot(from: Vector2, aim_pos: Vector2) -> Vector2:
	return from + (aim_pos - from).limit_length(MAX_RANGE)

class Field extends Node2D:
	var caster: Node2D
	var dur := BASE
	var _age := 0.0
	var _floor: Node2D
	var _held: Array[Node2D] = []

	func _ready() -> void:
		add_to_group("zones")
		_floor = Node2D.new()
		_floor.z_as_relative = false
		_floor.z_index = -1
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_floor.draw.connect(_draw_floor)
		add_child(_floor)

	func _physics_process(delta: float) -> void:
		_age += delta
		if not is_instance_valid(caster) or _age >= dur + RELEASE_TIME:
			queue_free()
			return
		if _age < dur:
			for e in Spell.foes(caster):
				if ChaosFx.ground_distance(e.global_position - global_position) <= RADIUS and e.has_method("chrono_hold"):
					e.chrono_hold(dur - _age)
					if e.has_method("time_stopped") and e.time_stopped() and e not in _held:
						_held.append(e)
		elif is_in_group("zones"):
			remove_from_group("zones")
		queue_redraw()
		_floor.queue_redraw()

	func bot_avoid(pos: Vector2) -> Vector2:
		var off := pos - global_position
		return off.normalized() if _age < dur and ChaosFx.ground_distance(off) < RADIUS + 40.0 and off.length() > 1.0 else Vector2.ZERO

	const SECTORS := 12
	const STEP := TAU / SECTORS
	const START := -PI / 2.0

	func _point(angle: float, radius: float) -> Vector2:
		return Vector2.from_angle(angle) * ChaosFx.GROUND_SCALE * radius

	func _arc(from: float, to: float, radius: float) -> PackedVector2Array:
		var path := PackedVector2Array()
		for i in 6:
			path.append(_point(lerpf(from, to, i / 5.0), radius))
		return path

	func _draw_floor() -> void:
		if _age >= dur:
			var collapse := smoothstep(dur, dur + RELEASE_TIME, _age)
			for i in SECTORS:
				var angle := START + i * STEP
				_floor.draw_polyline(_arc(angle, angle + STEP * 0.80, RADIUS * (1.0 - collapse)),
					Color(ChaosFx.RIFT_BLUE, (1.0 - collapse) * 0.54), 2.0)
			return
		var time_left := 1.0 - _age / dur
		var opening := smoothstep(0.0, 0.16, _age)
		var fill := PackedVector2Array()
		for i in 48:
			fill.append(_point(i * TAU / 48.0, RADIUS))
		_floor.draw_colored_polygon(fill, Color(ChaosFx.VOID, 0.25))
		_floor.draw_polyline(fill + PackedVector2Array([fill[0]]), Color(ChaosFx.RIFT_BLUE, 0.54), 2.0)
		for i in SECTORS:
			var angle := START + i * STEP
			var rail := _arc(angle + 0.055, angle + STEP - 0.055, RADIUS - 8.0)
			var tint := ChaosFx.RIFT_PINK if i % 3 == 0 else ChaosFx.RIFT_BLUE
			var lit := clampf(time_left * SECTORS - i, 0.0, 1.0)
			_floor.draw_polyline(rail, Color(ChaosFx.VOID, 0.9), 7.0)
			if lit > 0.0:
				var end := lerpf(angle + 0.055, angle + STEP - 0.055, maxf(0.025, lit))
				_floor.draw_polyline(_arc(angle + 0.055, end, RADIUS - 8.0), Color(tint, 0.95), 3.0)
			var at := _point(angle, RADIUS * lerpf(0.18, 0.95, opening))
			ChaosFx.draw_shard(_floor, at, Vector2.RIGHT, 5.0, 2.5, tint, 0.76)
		# A split hourglass at the centre marks the exact cast location.
		var sigil := PackedVector2Array([Vector2(-11,-7), Vector2(11,-7), Vector2(-11,7), Vector2(11,7), Vector2(-11,-7)])
		_floor.draw_polyline(sigil, Color(ChaosFx.LIGHT, 0.72), 2.0)
		_draw_panes(_floor, false, lerpf(12.0, 99.0, opening), 0.68)

	func _draw_panes(canvas: CanvasItem, front: bool, height: float, alpha: float) -> void:
		for i in SECTORS:
			var angle := START + (i + 0.5) * STEP
			if (sin(angle) > 0.0) != front:
				continue
			var bottom := _point(angle, RADIUS - 4.0)
			var top := _point(angle, RADIUS * 0.84) - Vector2(0, height * (0.72 + 0.14 * (i % 3)))
			var axis := (top - bottom).normalized()
			var tint := ChaosFx.RIFT_PINK if i % 3 == 0 else ChaosFx.RIFT_BLUE
			var cross := axis.orthogonal() * (11.0 if i % 3 == 0 else 8.0)
			var mid := bottom.lerp(top, 0.64)
			var pane := PackedVector2Array([bottom, mid + cross, top, mid - cross])
			canvas.draw_colored_polygon(pane, Color(ChaosFx.VOID if front else ChaosFx.ECHO, alpha * 0.24))
			canvas.draw_polyline(PackedVector2Array([bottom, mid - cross, top]), Color(tint, alpha * 0.67), 2.0)
			canvas.draw_line(top, mid + cross, Color(ChaosFx.LIGHT, alpha * 0.87), 1.5)
			ChaosFx.draw_shard(canvas, top + axis * 7.0, axis, 8.0, 3.0, tint, alpha)

	func _draw() -> void:
		if _age >= dur:
			var t := clampf((_age - dur) / RELEASE_TIME, 0.0, 1.0)
			for i in SECTORS * 2:
				var angle := START + i * STEP * 0.5
				var at := _point(angle, RADIUS - 8.0 + t * (30.0 + 8.0 * (i % 3)))
				at.y -= (38.0 + 14.0 * (i % 3)) * (1.0 - t * t)
				ChaosFx.draw_shard(self, at, Vector2.UP.rotated(t * (1.0 - i % 3)),
					7.0, 2.8, ChaosFx.RIFT_BLUE if i % 2 == 0 else ChaosFx.RIFT_PINK, 1.0 - t)
			return
		var opening := smoothstep(0.0, 0.16, _age)
		_draw_panes(self, true, lerpf(12.0, 99.0, opening), 0.85)
		for fighter in _held:
			if is_instance_valid(fighter) and fighter.time_stopped() and not fighter.down:
				var at := to_local(fighter.global_position) + Vector2(0, -24)
				for side: float in [-1.0, 1.0]:
					var dx := Vector2(17.0 * side, 0)
					var bracket := PackedVector2Array([at + dx * 0.43 + Vector2.UP * 17.0,
						at + dx + Vector2.UP * 9.0, at + dx + Vector2.DOWN * 11.0,
						at + dx * 0.43 + Vector2.DOWN * 17.0])
					draw_polyline(bracket, Color(ChaosFx.VOID, 0.85), 5.0)
					draw_polyline(bracket, Color(ChaosFx.RIFT_BLUE, 0.9), 2.0)
				ChaosFx.draw_shard(self, at + Vector2.UP * 41.0, Vector2.UP, 6.0, 3.0, ChaosFx.RIFT_PINK, 0.9)

func _init() -> void:
	display_name = "Time Sphere"
	cooldown = 0.6     # the charge is the real gate; this only covers the cast lock
	damage = 0
	sfx = "ult"
	cast_pitch = 0.6

func ult_lock() -> float:
	return BASE * Chaos.HI + 0.5

func worth_casting(caster: Node2D, aim_pos: Vector2) -> bool:
	var at := spot(caster.global_position, aim_pos)
	for e in Spell.foes(caster):
		if ChaosFx.ground_distance(e.global_position - at) <= RADIUS * 0.8:
			return true
	return false

func cast(caster: Node2D, _aim_dir: Vector2, aim_pos: Vector2) -> float:
	var f := Field.new()
	f.caster = caster
	f.dur = BASE * Chaos.roll(caster)
	f.z_index = 3
	caster.get_parent().add_child(f)
	f.global_position = spot(caster.global_position, aim_pos)
	return cooldown
