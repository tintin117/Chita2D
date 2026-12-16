shader_type canvas_item;
// The hit flash: `flash` 1 turns the sprite into a solid white silhouette (ImpactFx.flash_white).
uniform float flash : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	COLOR = vec4(mix(c.rgb, vec3(1.0), flash), c.a);
}
