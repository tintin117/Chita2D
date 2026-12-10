shader_type canvas_item;
// Frosted glass for the combat HUD bar: blurs what is behind it, then lays the slate tint on top.
// The corners are notched like the HUD plates (6px, stepped), so the blur stops at the frame.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec2 rect_size = vec2(400.0, 170.0);
uniform vec4 tint : source_color = vec4(0.102, 0.173, 0.227, 0.58);
uniform float blur_px = 9.0;
uniform bool notch = true;

bool notched(vec2 p) {
	vec2 q = min(p, rect_size - p);
	return (q.x < 6.0 && q.y < 3.0) || (q.x < 3.0 && q.y < 6.0);
}

void fragment() {
	if (notch && notched(UV * rect_size)) {
		discard;
	}
	vec2 px = SCREEN_PIXEL_SIZE * blur_px;
	vec3 sum = vec3(0.0);
	float n = 0.0;
	for (int i = -2; i <= 2; i++) {
		for (int j = -2; j <= 2; j++) {
			sum += textureLod(screen_tex, SCREEN_UV + vec2(float(i), float(j)) * px * 0.5, 1.5).rgb;
			n += 1.0;
		}
	}
	vec3 blurred = sum / n;
	COLOR = vec4(mix(blurred, tint.rgb, tint.a), 1.0);
}
