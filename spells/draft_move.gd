class_name DraftMove extends Spell
## Chita's Draft-only moves. Hit shapes and their cues use the same world-space geometry.

const DEFS := {
	"crosscut": {"name": "Crosscut", "text": "Throw two blades that curve out and sweep back. Each blade can hit once per pass.", "role": "Returning shot", "tier": 1, "cd": 7.0, "damage": 12, "reach": 300.0, "radius": 22.0, "duration": 1.1, "color": "#ffc482"},
	"scrap_ring": {"name": "Scrap Ring", "text": "Cut in a circle around you and briefly slow enemies hit.", "role": "Wide sweep", "tier": 0, "cd": 6.0, "damage": 19, "radius": 108.0, "color": "#ffaf7e"},
	"echo_step": {"name": "Echo Step", "text": "Blink away and leave an uncontrollable echo that auto-attacks nearby enemies.", "role": "Blink and decoy", "tier": 1, "cd": 9.0, "damage": 7, "reach": 215.0, "radius": 115.0, "duration": 4.0, "color": "#c2a5ff"},
	"stone_ridge": {"name": "Stone Ridge", "text": "Slam a line that stuns and leaves a temporary wall.", "role": "Wall and stun", "tier": 2, "cd": 10.0, "damage": 18, "reach": 240.0, "radius": 23.0, "duration": 1.7, "color": "#ffc973"},
	"hush_wave": {"name": "Hush Wave", "text": "Silence nearby players' RMB and F. Basic attacks and dashes still work.", "role": "Silence", "tier": 1, "cd": 9.0, "damage": 8, "radius": 122.0, "duration": 1.4, "color": "#caa8ff"},
	"caustic_cloud": {"name": "Caustic Cloud", "text": "Spend 6% current HP to carry a damaging, slowing cloud for 3 seconds.", "role": "Moving zone", "tier": 0, "cd": 8.0, "damage": 6, "radius": 92.0, "duration": 3.0, "color": "#b9ed6c"},
	"cinderheart": {"name": "Cinderheart", "text": "Root inside a 35% max HP shell. If it survives for 2 seconds, erupt and stun nearby enemies.", "role": "Shell and burst", "tier": 2, "cd": 0.6, "damage": 40, "radius": 170.0, "duration": 2.0, "charge": 105.0, "color": "#ffad5a"},
	"whiteout": {"name": "Whiteout", "text": "Stand still and channel six slowing frost pulses. A stun or dash ends the storm.", "role": "Channeled zone", "tier": 2, "cd": 0.6, "damage": 9, "radius": 155.0, "duration": 3.0, "charge": 105.0, "color": "#9ce9ff"},
	"power_leech": {"name": "Power Leech", "text": "Tether to a foe and steal 6% damage per pulse, up to 24%. Leave tether range to break the link.", "role": "Damage siphon", "tier": 2, "cd": 0.6, "damage": 4, "reach": 250.0, "duration": 4.0, "charge": 100.0, "color": "#6ce8dd"},
}

var move_id: String
var cast_range: float
var hit_radius: float
var duration: float
var tint: Color

func _init(id: String) -> void:
	move_id = id
	var data: Dictionary = DEFS[id]
	display_name = data.name
	cooldown = data.cd
	damage = data.damage
	cast_range = data.get("reach", 0.0)
	hit_radius = data.get("radius", 0.0)
	duration = data.get("duration", 0.0)
	tint = Color(data.color)
	sfx = "slam" if id == "stone_ridge" or id == "cinderheart" else "swing"

func ult_lock() -> float:
	return duration + 0.25

func target(caster: Node2D, aim_pos: Vector2, dir: Vector2) -> Node2D:
	if move_id != "power_leech":
		return null
	return Spell.pick_foe(caster, aim_pos, dir, 65.0, 0.6, cast_range)

func can_cast(caster: Node2D, aim_pos: Vector2) -> bool:
	return move_id != "power_leech" or target(caster, aim_pos, aim_pos - caster.global_position) != null

func worth_casting(caster: Node2D, aim_pos: Vector2) -> bool:
	if move_id == "power_leech":
		return can_cast(caster, aim_pos)
	var range_limit := maxf(hit_radius, cast_range)
	return Spell.foes(caster).any(func(foe: Node2D) -> bool:
		return caster.global_position.distance_to(foe.global_position) <= range_limit)

func cast(caster: Node2D, dir: Vector2, aim_pos: Vector2) -> float:
	var actor := caster as Player
	var fx := Effect.new()
	fx.caster = actor
	fx.anchor = caster.global_position
	fx.dir = dir.normalized() if dir != Vector2.ZERO else Vector2.RIGHT
	fx.id = move_id
	fx.damage = damage
	fx.radius = hit_radius
	fx.distance = cast_range
	fx.duration = duration
	fx.tint = tint
	fx.victim = lock
	match move_id:
		"echo_step":
			fx.echo_art = actor.draft_echo_frame()
			var offset := (aim_pos - caster.global_position).limit_length(cast_range)
			actor.blink_to(caster.global_position + offset)
		"stone_ridge":
			fx.distance = fx.clear_line()
		"caustic_cloud":
			if actor.owns():
				actor.take_damage(maxi(1, roundi(actor.hp * 0.06)), actor.global_position, true, actor, "draft_hp_cost")
		"cinderheart", "whiteout":
			actor.start_draft_hold(move_id, duration)
	Spell.spawn(caster, caster.get_parent(), fx)
	fx.global_position = fx.anchor
	return cooldown

## Boss relics use a fixed ground telegraph and resolve against the same radius they draw.
class RelicPulse extends Node2D:
	const ECHO_INK := Color("#f5b4ff")
	const GRAVITY_INK := Color("#83e3ff")
	var caster: Player
	var radius := 78.0
	var delay := 0.8
	var ink := ECHO_INK
	var damage := 0
	var pull := 0.0
	var age := 0.0
	var fired := false

	func _ready() -> void:
		z_index = -1
		add_to_group("zones")

	func _physics_process(delta: float) -> void:
		if not is_instance_valid(caster) or caster.down or caster.peaceful:
			queue_free()
			return
		age += delta
		if not fired and age >= delay:
			fired = true
			Sfx.play("slam", global_position, -7.0, 1.4)
			for foe in Spell.foes(caster):
				var offset := global_position - foe.global_position
				if offset.length_squared() > radius * radius:
					continue
				if damage > 0:
					Spell.hit(self, foe, damage, global_position, true, caster, "draft_relic")
				elif not (foe is Player and foe.dodging()):
					var distance := minf(pull, maxf(offset.length() - 18.0, 0.0))
					Spell.shove(foe, offset.normalized() * sqrt(2.0 * Player.KNOCK_DECEL * distance))
		if age >= delay + 0.25:
			queue_free()
		queue_redraw()

	func bot_avoid(pos: Vector2) -> Vector2:
		var offset := pos - global_position
		if fired or offset.length_squared() >= radius * radius:
			return Vector2.ZERO
		return Vector2.UP if offset.is_zero_approx() else offset.normalized()

	func _draw() -> void:
		var progress := clampf(age / delay, 0.0, 1.0)
		var strength := 1.0 - clampf((age - delay) / 0.25, 0.0, 1.0) if fired else 0.45
		draw_circle(Vector2.ZERO, radius, Color(ink, strength * (0.42 if fired else 0.22)))
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(ink, strength), 3.0, true)
		if not fired and progress > 0.0:
			draw_arc(Vector2.ZERO, radius, -PI / 2.0, -PI / 2.0 + TAU * progress, 48, ink, 4.0, true)
		if pull > 0.0:
			for i in 4:
				var outward := Vector2.from_angle((i + 0.5) * TAU / 4.0)
				var tip := outward * radius * lerpf(0.82, 0.34, progress)
				draw_polyline(PackedVector2Array([tip + outward.rotated(-0.65) * 12.0, tip,
					tip + outward.rotated(0.65) * 12.0]), Color(ink, strength), 3.0, true)

class Effect extends Node2D:
	const RIDGE_DELAY := 0.28
	var caster: Player
	var victim: Node2D
	var id: String
	var anchor: Vector2
	var dir: Vector2
	var tint: Color
	var radius: float
	var distance: float
	var duration: float
	var damage: int
	var echo_art: Texture2D
	var age := 0.0
	var pulse := 0
	var stolen := 0
	var last_hit := Vector2.INF
	var blade_hits := [{}, {}]
	var affected := false

	func _ready() -> void:
		z_index = 2
		add_to_group("zones")

	func clear_line() -> float:
		var start := anchor + dir * 28.0
		var query := PhysicsRayQueryParameters2D.create(start, start + dir * distance, Player.WALL_MASK | Player.SOLID_MASK)
		var hit := caster.get_world_2d().direct_space_state.intersect_ray(query)
		return distance if hit.is_empty() else maxf(0.0, start.distance_to(hit.position) - 6.0)

	func _physics_process(delta: float) -> void:
		if not is_instance_valid(caster) or caster.down or caster.peaceful:
			queue_free()
			return
		var previous := age
		age += delta
		match id:
			"crosscut":
				_blades(previous)
			"scrap_ring", "hush_wave":
				global_position = caster.global_position
				if not affected and age >= 0.18:
					affected = true
					_burst()
				if age >= 0.48:
					queue_free()
			"stone_ridge":
				if not affected and age >= RIDGE_DELAY:
					affected = true
					_raise_ridge()
				if age >= RIDGE_DELAY + duration:
					queue_free()
			"echo_step":
				if age >= duration:
					queue_free()
				elif age >= 0.38 + pulse * 0.8:
					pulse += 1
					_echo_attack()
			"caustic_cloud", "whiteout":
				if id == "whiteout":
					if caster.owns() and (caster.stunned() or caster.dodging() or age >= duration):
						caster._net_end_draft_hold.rpc(id, anchor, radius, 0)
					if caster.draft_hold_move != id:
						queue_free()
						return
				global_position = caster.global_position
				if age >= 0.38 + pulse * 0.5 and age <= duration:
					pulse += 1
					_burst()
				if age >= duration:
					queue_free()
			"cinderheart":
				if not affected:
					if caster.owns() and (age >= duration or caster.draft_shell_hp <= 0):
						var burst := damage if caster.draft_shell_hp > 0 else 0
						caster._net_end_draft_hold.rpc(id, anchor, radius, burst)
					affected = caster.draft_hold_move != id
				if age >= duration + 0.35:
					queue_free()
			"power_leech":
				if not is_instance_valid(victim) or victim.down or age >= duration \
						or caster.global_position.distance_to(victim.global_position) > distance:
					queue_free()
					return
				if pulse < 4 and age >= 0.2 + pulse * 0.85:
					pulse += 1
					if Spell.hit(self, victim, damage, caster.global_position, false, caster):
						stolen += 1
						caster.draft_tether_power(stolen * 0.06, duration - age, caster)
						if victim.has_method("draft_tether_power"):
							victim.draft_tether_power(-stolen * 0.06, duration - age, caster)
		queue_redraw()

	func _burst() -> void:
		for foe in Spell.foes(caster):
			if global_position.distance_to(foe.global_position) > radius:
				continue
			if not Spell.hit(self, foe, damage, global_position, false, caster):
				continue
			match id:
				"hush_wave":
					if foe is Player:
						foe.silence_draft(duration)
				"scrap_ring", "caustic_cloud", "whiteout":
					foe.apply_slow(0.72, 0.6)

	func _blade_pos(index: int, t: float) -> Vector2:
		var p := clampf(t / duration, 0.0, 1.0)
		return dir * (sin(PI * p) * distance) + dir.orthogonal() * (sin(TAU * p) * 85.0 * (1 if index == 0 else -1))

	func _blades(previous: float) -> void:
		var pass_index := 0 if age < duration * 0.5 else 1
		var targets := Spell.foes(caster)
		for i in 2:
			var start := anchor + _blade_pos(i, previous)
			var end := anchor + _blade_pos(i, age)
			if start.is_equal_approx(end):
				continue
			for foe in targets:
				var hit_key := foe.get_instance_id() * 2 + pass_index
				if not blade_hits[i].has(hit_key) and Geometry2D.get_closest_point_to_segment(foe.global_position, start, end).distance_to(foe.global_position) <= radius:
					blade_hits[i][hit_key] = true
					Spell.hit(self, foe, damage, start, false, caster)
		if age >= duration:
			queue_free()

	func _raise_ridge() -> void:
		if distance < 24.0:
			return
		var start := anchor + dir * 28.0
		for foe in Spell.foes(caster):
			if Geometry2D.get_closest_point_to_segment(foe.global_position, start, start + dir * distance).distance_to(foe.global_position) <= radius:
				if Spell.hit(self, foe, damage, anchor, false, caster):
					Spell.stun(foe, 0.65)
		var wall := StaticBody2D.new()
		wall.collision_layer = Player.WALL_MASK
		wall.collision_mask = 0
		wall.position = dir * (28.0 + distance * 0.5)
		wall.rotation = dir.angle()
		var collision := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = Vector2(distance, 14.0)
		collision.shape = shape
		wall.add_child(collision)
		add_child(wall)

	func _echo_attack() -> void:
		var nearest: Node2D
		var best := radius
		last_hit = Vector2.INF
		for foe in Spell.foes(caster):
			var dist := foe.global_position.distance_to(anchor)
			if dist <= best and not Spell.solid_ahead(caster, anchor, foe.global_position - anchor, dist):
				nearest = foe
				best = dist
		if nearest:
			last_hit = nearest.global_position - anchor
			Spell.hit(self, nearest, damage, anchor, false, caster)

	func bot_avoid(pos: Vector2) -> Vector2:
		if id in ["cinderheart", "whiteout", "caustic_cloud", "scrap_ring", "hush_wave"]:
			var offset := pos - global_position
			if offset.length() < radius:
				return offset.normalized()
		if id == "stone_ridge" and distance > 24.0:
			var start := anchor + dir * 28.0
			var off := pos - Geometry2D.get_closest_point_to_segment(pos, start, start + dir * distance)
			if off.length() < radius:
				return off.normalized()
		return Vector2.ZERO

	func _draw() -> void:
		match id:
			"crosscut":
				for i in 2:
					var point := _blade_pos(i, age)
					draw_line(_blade_pos(i, age - 0.055), point, Color(tint, 0.55), 5.0, true)
					draw_arc(point, radius, age * 22.0, age * 22.0 + PI * 1.4, 21, tint, 4.0, true)
			"stone_ridge":
				var start := dir * 28.0
				var stop := start + dir * distance
				draw_line(start, stop, Color(tint, 0.17), radius * 2.0, true)
				if affected:
					draw_line(start, stop, Color("#59422f"), 14.0, true)
				draw_line(start, stop, tint, 3.0, true)
			"echo_step":
				draw_arc(Vector2.ZERO, radius, 0, TAU, 48, Color(tint, 0.26), 2.0, true)
				if echo_art:
					var size := echo_art.get_size()
					draw_texture(echo_art, Vector2(-size.x * 0.5, -size.y * 0.58), Color(tint, 0.58))
				else:
					draw_circle(Vector2(0, -13), 15.0, Color(tint, 0.5))
				if last_hit != Vector2.INF and age - (0.38 + (pulse - 1) * 0.8) < 0.14:
					draw_line(Vector2.ZERO, last_hit, tint, 3.0, true)
			"power_leech":
				if is_instance_valid(victim):
					var from := to_local(caster.global_position) + Vector2(0, -13)
					var to := to_local(victim.global_position) + Vector2(0, -13)
					draw_line(from, to, Color(tint, 0.4), 7.0, true)
					draw_line(from, to, tint, 2.0, true)
					draw_circle(to.lerp(from, fposmod(age * 2.0, 1.0)), 6.0, tint)
			_:
				var strength := 0.24 if affected else 0.1 + 0.09 * sin(age * 19.0)
				draw_circle(Vector2.ZERO, radius, Color(tint, strength))
				draw_arc(Vector2.ZERO, radius, 0, TAU, 64, Color(tint, 0.85), 3.0, true)
				if id == "cinderheart" and not affected:
					draw_circle(Vector2(0, -16), 23.0, Color(tint, 0.7))
