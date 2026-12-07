shader_type canvas_item;
// Full-screen look matched to the desert pack's showcase: a warm, slightly faded grade, a soft vignette, and toward the
// screen edges a touch of blur and colour fringing, plus fine grain. Put it on a ColorRect that fills a CanvasLayer
// above the world and below the HUD (see oasis_camp.tscn's Grade); the HUD stays crisp.
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform vec4 warm : source_color = vec4(1.05, 0.98, 0.86, 1.0);   // multiplies the image: the sunlit cast
uniform vec4 lift : source_color = vec4(0.06, 0.04, 0.02, 1.0);   // added to the darks: the faded, filmic floor
uniform float saturation = 0.95;
uniform float contrast = 1.04;
uniform float vignette = 0.35;       // how dark the corners get
uniform float edge_blur = 1.0;       // mip level reached in the corners
uniform float fringe = 2.0;          // px of red/blue split in the corners
uniform float grain = 0.025;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	float r = length(c * vec2(1.0, 0.8)) * 1.4;   // 0 in the middle, about 0.7 at the sides, 0.9 in the corners
	float edge = smoothstep(0.3, 0.95, r);        // vignette
	float rim = smoothstep(0.6, 0.95, r);         // blur and fringing, only near the corners
	float lod = rim * edge_blur;
	vec2 split = c * SCREEN_PIXEL_SIZE * fringe * rim * 2.0;
	vec3 col = vec3(textureLod(screen, uv + split, lod).r, textureLod(screen, uv, lod).g, textureLod(screen, uv - split, lod).b);
	col = (col - 0.5) * contrast + 0.5;
	col = mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, saturation);
	col = col * warm.rgb;
	col = lift.rgb + col * (1.0 - lift.rgb);
	col *= 1.0 - vignette * edge * edge;
	col += (fract(sin(dot(FRAGCOORD.xy + fract(TIME) * 97.0, vec2(12.9898, 78.233))) * 43758.5453) - 0.5) * grain;
	COLOR = vec4(col, 1.0);
}
