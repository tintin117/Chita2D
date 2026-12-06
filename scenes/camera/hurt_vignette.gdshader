shader_type canvas_item;
// Red edges, clear centre: the "you got hit" flash (GameCamera.hurt_flash drives the alpha).

void fragment() {
	vec2 d = UV - vec2(0.5);
	float v = smoothstep(0.45, 0.8, length(d * vec2(1.0, 1.25)));
	COLOR = vec4(0.8, 0.05, 0.05, v * 0.55);
}
