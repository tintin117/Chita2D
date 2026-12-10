shader_type canvas_item;
// A round edge glow for the combat HUD (red when you are low, green on a heal): clear in the middle, rising along an ellipse
// that follows the screen, strongest in the corners.
uniform vec4 col : source_color = vec4(1.0, 0.16, 0.24, 0.35);
uniform float start = 0.6;    // radius (1 = the middle of each edge) where the glow begins
uniform float stop = 1.35;    // radius where it is full (the corners are 1.41)
uniform float intensity = 0.0;

void fragment() {
	vec2 d = (UV - 0.5) * 2.0;
	float a = smoothstep(start, stop, length(d));
	COLOR = vec4(col.rgb, a * col.a * intensity);
}
