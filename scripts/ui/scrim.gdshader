shader_type canvas_item;
// The countdown scrim: the whole screen goes dark, and the blur is strongest in the middle, easing off towards the edges
// (the prototype's backdrop blur with a radial mask).
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(0.02, 0.047, 0.07, 0.5);
uniform float blur_px = 14.0;
uniform float inner = 0.25;   // fully blurred inside this radius
uniform float outer = 1.2;    // fully sharp beyond it

void fragment() {
	vec2 d = (UV - 0.5) * 2.0;
	float m = 1.0 - smoothstep(inner, outer, length(d));
	vec2 px = SCREEN_PIXEL_SIZE * blur_px;
	vec3 sum = vec3(0.0);
	float n = 0.0;
	for (int i = -3; i <= 3; i++) {
		for (int j = -3; j <= 3; j++) {
			sum += textureLod(screen_tex, SCREEN_UV + vec2(float(i), float(j)) * px * 0.5, 2.0).rgb;
			n += 1.0;
		}
	}
	vec3 sharp = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	vec3 base = mix(sharp, sum / n, m);
	COLOR = vec4(mix(base, tint.rgb, tint.a * (0.7 + 0.3 * m)), 1.0);
}
