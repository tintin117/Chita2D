extends TileMapLayer
## Water drawn with desert_water.gdshader. Bakes a land mask, one pixel per cell of the sibling Ground layer, and hands
## the shader the world -> mask transform so it can light the shallows along every shore. Repaint the Ground and the
## shallows follow at the next run.

func _ready() -> void:
	var ground := get_node_or_null("../Ground") as TileMapLayer
	var mat := material as ShaderMaterial
	if ground == null or mat == null:
		return
	var rect := ground.get_used_rect().grow(2)
	var img := Image.create(rect.size.x, rect.size.y, false, Image.FORMAT_L8)
	for c in ground.get_used_cells():
		img.set_pixelv(c - rect.position, Color.WHITE)
	var at := func(c: Vector2i) -> Vector2: return ground.to_global(ground.map_to_local(c))
	var to_cell := Transform2D(at.call(Vector2i(1, 0)) - at.call(Vector2i.ZERO), at.call(Vector2i(0, 1)) - at.call(Vector2i.ZERO),
			at.call(Vector2i.ZERO)).affine_inverse()
	var texel := Vector2.ONE / Vector2(rect.size)
	# mask uv = (cell - rect corner + half a pixel) / mask size
	mat.set_shader_parameter("land", ImageTexture.create_from_image(img))
	mat.set_shader_parameter("land_u", Vector3(to_cell.x.x, to_cell.y.x, to_cell.origin.x - rect.position.x + 0.5) * texel.x)
	mat.set_shader_parameter("land_v", Vector3(to_cell.x.y, to_cell.y.y, to_cell.origin.y - rect.position.y + 0.5) * texel.y)
	mat.set_shader_parameter("land_texel", texel)
