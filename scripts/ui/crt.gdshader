shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D frame : hint_screen_texture, repeat_disable, filter_linear;
uniform float scanline_strength : hint_range(0.0, 0.5) = 0.22;
uniform float grille_strength : hint_range(0.0, 0.3) = 0.10;
uniform float glow_strength : hint_range(0.0, 0.5) = 0.16;
uniform float vignette_strength : hint_range(0.0, 0.5) = 0.03;

void fragment() {
	vec3 color = textureLod(frame, SCREEN_UV, 0.0).rgb;

	// Bright phosphors spill a little light into their horizontal neighbours.
	float height_px = 1.0 / SCREEN_PIXEL_SIZE.y;
	vec2 spread = vec2(SCREEN_PIXEL_SIZE.x * max(1.0, height_px / 720.0), 0.0);
	vec3 left = textureLod(frame, SCREEN_UV - spread, 0.0).rgb;
	vec3 right = textureLod(frame, SCREEN_UV + spread, 0.0).rgb;
	vec3 glow = max(max(left, right) - max(color, vec3(0.45)), vec3(0.0));
	color += glow * glow_strength;

	// Whole output pixels keep the raster stationary as the camera moves or the window resizes.
	float line_pitch = max(3.0, round(height_px / 240.0));
	float scanline = 0.5 * scanline_strength * cos(TAU * floor(FRAGCOORD.y) / line_pitch);

	float stripe_width = max(1.0, round(height_px / 1080.0));
	float stripe = mod(floor(FRAGCOORD.x / stripe_width), 3.0);
	vec3 phosphor = vec3(1.0) - abs(sign(vec3(stripe) - vec3(0.0, 1.0, 2.0)));
	// Each channel lights one stripe in three. Center both patterns on the source brightness.
	vec3 grille = grille_strength * (phosphor - vec3(1.0 / 3.0));
	// Taper the modulation near black and white to preserve shadow and highlight detail.
	vec3 amplitude = min(color, 1.0 - color);
	color += amplitude * (scanline + grille);

	vec2 glass = SCREEN_UV * 2.0 - 1.0;
	float corner = smoothstep(0.25, 2.0, dot(glass, glass));
	COLOR = vec4(color * (1.0 - vignette_strength * corner), 1.0);
}
