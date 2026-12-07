shader_type canvas_item;
// Open water in the style of the desert pack's showcase (whose water shader is not in the pack): deep royal blue under
// fine drifting ripple lines, with a lighter band of shallows hugging every shore. The shore comes from a land mask,
// one pixel per Ground cell, that desert_water.gd bakes and hands over with the world -> mask transform. Only the
// tile's alpha is used, so any water tile works.
uniform vec4 deep : source_color = vec4(0.07, 0.21, 0.56, 1.0);
uniform vec4 mid : source_color = vec4(0.09, 0.29, 0.66, 1.0);       // slow lighter patches drift through the deep
uniform vec4 shallow : source_color = vec4(0.33, 0.48, 0.80, 1.0);   // the band along the shore
uniform vec4 ripple : source_color = vec4(0.62, 0.74, 1.0, 1.0);     // the glints on the ripple crests
uniform float ripple_spacing = 9.0;   // world px between ripple lines
uniform float ripple_amount = 0.22;   // how bright the crests get
uniform float shallow_width = 0.9;    // in cells: how far the shallows reach out from the sand
uniform float speed = 1.0;
uniform sampler2D land : filter_linear;   // set by desert_water.gd
uniform vec3 land_u = vec3(0.0);          // mask uv.x = dot(land_u.xy, world) + land_u.z
uniform vec3 land_v = vec3(0.0);
uniform vec2 land_texel = vec2(0.0);      // 1 / mask size

varying vec2 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

// No sin(): at world-sized coordinates the usual sin hash loses precision and the noise breaks into hard rectangles.
float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

// How much land is near: the mask blurred over a ring a little under a cell wide (in mask pixels = cells).
float near_land(vec2 uv) {
	float r = shallow_width;
	float s = texture(land, uv).r * 2.0;
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.7854;
		s += texture(land, uv + vec2(cos(a), sin(a)) * r * land_texel).r;
	}
	return s / 10.0;
}

void fragment() {
	float t = TIME * speed;
	vec4 col = mix(deep, mid, smoothstep(0.35, 0.8, noise(world * 0.004 + vec2(t * 0.02, t * 0.013))));
	// Ripple lines: horizontal waves bent by slow noise, broken into short dashes by faster noise, drifting with the wind.
	float bend = noise(world * vec2(0.010, 0.025) + vec2(t * 0.05, 0.0)) * 8.0;
	float wave = sin(world.y * 6.2832 / ripple_spacing + bend + t * 1.4);
	float dash = smoothstep(0.45, 0.8, noise(world * vec2(0.035, 0.11) + vec2(-t * 0.25, t * 0.04)));
	col = mix(col, ripple, smoothstep(0.7, 1.0, wave) * dash * ripple_amount);
	col.rgb *= 1.0 - smoothstep(0.7, 1.0, -wave) * (1.0 - dash) * 0.12;
	// Shallows: lighter near the sand, the edge wobbling a little so it is not a ruler line.
	if (land_texel.x > 0.0) {
		vec2 uv = vec2(dot(land_u.xy, world) + land_u.z, dot(land_v.xy, world) + land_v.z);
		float wob = (noise(world * 0.03 + vec2(t * 0.15, 0.0)) - 0.5) * 0.12;
		float near = near_land(uv) + wob;
		col = mix(col, shallow, smoothstep(0.08, 0.32, near));
	}
	// Tiles overlap by their soft diamond edges; drawing those edges solid hides the seams between cells.
	COLOR = vec4(col.rgb, smoothstep(0.0, 0.4, texture(TEXTURE, UV).a) * COLOR.a);
}
