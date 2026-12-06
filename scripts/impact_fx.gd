class_name ImpactFx extends RefCounted
## Fire-and-forget hit juice that the sprite sheets do not cover: a directional spark spray and a shockwave ring.

static var _dot: Texture2D

## A spray of sparks flying along `dir` (away from the attacker). `heavy` = more, faster, bigger.
static func sparks(parent: Node, pos: Vector2, dir: Vector2, color: Color, heavy := false) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var p := CPUParticles2D.new()
	p.position = pos
	p.z_index = 21
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 16 if heavy else 9
	p.lifetime = 0.32 if heavy else 0.24
	p.texture = _spark_texture()
	p.direction = dir if dir != Vector2.ZERO else Vector2.UP
	p.spread = 30.0 if dir != Vector2.ZERO else 180.0
	p.gravity = Vector2(0, 500)
	p.initial_velocity_min = 260.0 if heavy else 200.0
	p.initial_velocity_max = 620.0 if heavy else 420.0
	p.damping_min = 600.0
	p.damping_max = 900.0
	p.scale_amount_min = 0.5 if heavy else 0.35
	p.scale_amount_max = 1.0 if heavy else 0.7
	p.particle_flag_align_y = true   # streaks point the way they fly
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1))
	ramp.set_color(1, Color(color, 0.0))
	ramp.add_point(0.35, color.lightened(0.3))
	p.color_ramp = ramp
	parent.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)

## An expanding ring on the ground (a launch, a heavy slam): flattened for the isometric floor.
static func ring(parent: Node, pos: Vector2, color: Color, radius := 70.0) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var n := Node2D.new()
	n.position = pos
	n.z_index = 5
	n.scale = Vector2(0.3, 0.3 * 0.55)
	n.draw.connect(func() -> void: n.draw_arc(Vector2.ZERO, radius, 0.0, TAU, 40, color, 10.0))
	parent.add_child(n)
	var t := n.create_tween().set_parallel()
	t.tween_property(n, "scale", Vector2(1.0, 0.55), 0.3).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	t.tween_property(n, "modulate:a", 0.0, 0.3).set_ease(Tween.EASE_IN)
	t.chain().tween_callback(n.queue_free)

## A crit / backstab: a sharp star flashes behind the body and snaps away. Reads as "that one hurt" without a word.
static func crit(target: Node2D, color: Color) -> void:
	if target == null or not target.is_inside_tree():
		return
	var n := Node2D.new()
	n.position = Vector2(0, -30)
	n.z_index = -1
	n.rotation = randf() * TAU
	n.draw.connect(func() -> void:
		var pts := PackedVector2Array()
		for i in 16:
			var a := i * TAU / 16.0
			pts.append(Vector2(cos(a), sin(a)) * (54.0 if i % 2 == 0 else 14.0))
		n.draw_colored_polygon(pts, color)
		n.draw_circle(Vector2.ZERO, 12.0, Color(1, 1, 1, 0.9)))
	n.scale = Vector2.ONE * 0.4
	target.add_child(n)
	var t := n.create_tween().set_parallel()
	t.tween_property(n, "scale", Vector2.ONE * 1.15, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(n, "modulate:a", 0.0, 0.22).set_delay(0.08)
	t.chain().tween_callback(n.queue_free)

## A soft-ended streak (8 x 24), white, tinted by the ramp.
static func _spark_texture() -> Texture2D:
	if _dot == null:
		var img := Image.create(8, 24, false, Image.FORMAT_RGBA8)
		for y in 24:
			for x in 8:
				var dx := absf(x - 3.5) / 4.0
				var dy := absf(y - 11.5) / 12.0
				img.set_pixel(x, y, Color(1, 1, 1, clampf(1.0 - maxf(dx * dx * 1.6, dy * dy), 0.0, 1.0)))
		_dot = ImageTexture.create_from_image(img)
	return _dot
