// hun0fx — shared particle vertex code for the ported Unity shaders.
// render_kind: 0 billboard, 1 stretched billboard (needs particle_flag_align_y), 2 mesh / oriented quad (local), 3 mesh facing the camera
uniform int render_kind = 0;
uniform vec3 pivot = vec3(0.0);
uniform vec3 axis_scale = vec3(1.0);     // Unity 3D start size ratio (y/x, z/x)
uniform float stretch_len = 1.0;         // Unity lengthScale
uniform vec2 mesh_euler = vec2(0.0);    // Unity 3D start rotation x, y (radians); z comes from the particle angle
uniform vec2 mesh_spin = vec2(0.0);     // Unity rotation over lifetime x, y (radians / s)
uniform vec2 mesh_euler_rng = vec2(0.0); // random range (max - min) of the 3D start rotation x, y; picked per particle
uniform vec2 mesh_spin_rng = vec2(0.0);  // random range of the rotation over lifetime x, y
uniform float depth_fade = 0.0;          // Unity soft particles (_USEDEPTHFADE): fade near the ground plane y = 0 over this distance
uniform float life = 1.0;               // lifetime used to turn the age ratio into seconds
uniform vec2 flip_uv = vec2(0.0);      // Unity renderer Flip (applied when the flip chance is 50% or more)
uniform vec2 anim_frames = vec2(1.0);    // texture sheet columns, rows
uniform float anim_row = -1.0;           // >= 0: Unity "single row" mode with this row
uniform sampler2D custom_tex : repeat_disable, filter_linear; // Unity Custom Data 1 (x dissolve, y scroll, z intensity) over lifetime
uniform bool use_custom = false;
uniform float ground_bias = 0.02;     // metres pulled toward the camera (mesh / oriented quads only)
// Unity _VOTex vertex offset (mesh layers): push vertices along the normal by the texture's red channel
uniform sampler2D vo_tex : repeat_enable, filter_linear;
uniform vec4 vo_uv = vec4(0.0, 0.0, 1.0, 1.0);   // offset xy, tiling zw
uniform vec2 vo_speed = vec2(0.0);
uniform float vo_intensity = 0.0;                 // metres
// Tuning (HunFXEffect sets these on per-instance copies of the materials; instance uniforms are not available in Compatibility)
uniform float hunfx_intensity = 1.0;
uniform float hunfx_hue = 0.0;        // degrees
uniform float hunfx_saturation = 1.0;

varying vec2 v_uv;
varying vec4 v_color;
varying float v_life;
varying vec3 v_world;

// analytic soft intersection with the ground plane (y = 0), like the three.js port (no depth texture needed)
float hunfx_floor_fade(vec3 cam, float eye) {
	if (depth_fade <= 0.0) return 1.0;
	vec3 r = v_world - cam; float l = length(r);
	if (r.y > -1e-5 || cam.y <= 0.0) return 1.0;
	float tf = -cam.y / (r.y / l);
	return clamp(abs(eye * tf / l - eye) / max(depth_fade, 1e-4), 0.0, 1.0);
}
// Compatibility renders in sRGB space (OUTPUT_IS_SRGB): our colors are linear, so encode them there (Forward+ / Mobile do it themselves)
vec3 hunfx_l2s(vec3 c) { return mix(c * 12.92, 1.055 * pow(max(c, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c)); }
float hunfx_hash(float n) { return fract(sin(n * 12.9898 + 78.233) * 43758.5453); }

vec4 hunfx_custom() { return use_custom ? texture(custom_tex, vec2(clamp(v_life, 0.0, 1.0), 0.5)) : vec4(0.0); }

vec3 hunfx_grade(vec3 c) {
	float a = radians(hunfx_hue), co = cos(a), si = sin(a), s = hunfx_saturation;
	mat3 H = mat3(vec3(.213 + co * .787 - si * .213, .213 - co * .213 + si * .143, .213 - co * .213 - si * .787),
		vec3(.715 - co * .715 - si * .715, .715 + co * .285 + si * .140, .715 - co * .715 + si * .715),
		vec3(.072 - co * .072 + si * .928, .072 - co * .072 - si * .283, .072 + co * .928 + si * .072));
	mat3 S = mat3(vec3(.213 + .787 * s, .213 - .213 * s, .213 - .213 * s), vec3(.715 - .715 * s, .715 + .285 * s, .715 - .715 * s), vec3(.072 - .072 * s, .072 - .072 * s, .072 + .928 * s));
	return S * (H * c) * hunfx_intensity;
}

void vertex() {
	v_color = COLOR;
	v_life = INSTANCE_CUSTOM.y;
	vec2 uv = vec2(UV.x, 1.0 - UV.y);                 // Unity convention: v up
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	vec3 pos = MODEL_MATRIX[3].xyz;
	if (render_kind == 1) {
		vec3 yv = normalize(MODEL_MATRIX[1].xyz);
		vec3 cam = INV_VIEW_MATRIX[3].xyz;
		vec3 xv = normalize(cross(yv, normalize(cam - pos)));
		float sy = sc.x * axis_scale.y;           // Unity 3D start size: the streak's length uses size Y, its width size X
		float L = sy * stretch_len, W = sc.x * axis_scale.x;
		vec3 w = pos + yv * (VERTEX.y * L + pivot.y * sy) + xv * (VERTEX.x * W);   // Unity: pivot in particle sizes, not stretched lengths
		uv = vec2(0.5 - VERTEX.y, VERTEX.x + 0.5);       // Unity: the texture's left edge faces the travel direction
		MODELVIEW_MATRIX = VIEW_MATRIX;
		VERTEX = w;
	} else if (render_kind == 0) {
		vec3 v = vec3((VERTEX.xy + pivot.xy) * axis_scale.xy, 0.0);
		float a = INSTANCE_CUSTOM.x;
		v.xy = vec2(v.x * cos(a) - v.y * sin(a), v.x * sin(a) + v.y * cos(a));
		mat4 world = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), vec4(pos, 1.0));
		MODELVIEW_MATRIX = VIEW_MATRIX * world;
		VERTEX = v * sc.x;
	} else {
		// Unity Euler order: z, then x, then y (three.js 'YXZ' with x, y negated for the handedness flip)
		float age = INSTANCE_CUSTOM.y * life;
		float id = float(INSTANCE_ID);   // per-particle random 3D rotation (Unity "random between two constants")
		float ex = mesh_euler.x + (hunfx_hash(id) - 0.5) * mesh_euler_rng.x, ey = mesh_euler.y + (hunfx_hash(id + 17.0) - 0.5) * mesh_euler_rng.y;
		float sx = mesh_spin.x + (hunfx_hash(id + 31.0) - 0.5) * mesh_spin_rng.x, sy = mesh_spin.y + (hunfx_hash(id + 47.0) - 0.5) * mesh_spin_rng.y;
		float rx = -(ex + sx * age), ry = -(ey + sy * age), rz = INSTANCE_CUSTOM.x;
		mat3 Rx = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(rx), sin(rx)), vec3(0.0, -sin(rx), cos(rx)));
		mat3 Ry = mat3(vec3(cos(ry), 0.0, -sin(ry)), vec3(0.0, 1.0, 0.0), vec3(sin(ry), 0.0, cos(ry)));
		mat3 Rz = mat3(vec3(cos(rz), sin(rz), 0.0), vec3(-sin(rz), cos(rz), 0.0), vec3(0.0, 0.0, 1.0));
		mat3 R = Ry * Rx * Rz;
		vec3 fl = vec3(flip_uv.x > 0.5 ? -1.0 : 1.0, flip_uv.y > 0.5 ? -1.0 : 1.0, 1.0);   // Unity renderer Flip mirrors mesh particles on their local axes
		vec3 v = R * ((VERTEX * fl + pivot) * axis_scale);
		NORMAL = R * (NORMAL * fl);
		vec3 vo = vec3(0.0);
		if (vo_intensity != 0.0) {   // same as Unity: offset in world units, after the particle size
			vec2 p = (uv + vo_uv.xy) * vo_uv.zw + TIME * vo_speed;
			vo = normalize(NORMAL) * texture(vo_tex, vec2(p.x, 1.0 - p.y)).r * vo_intensity;
		}
		if (render_kind == 3) {   // mesh aligned to the view
			mat4 world = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), vec4(pos, 1.0));
			MODELVIEW_MATRIX = VIEW_MATRIX * world;
			VERTEX = v * sc + vo;
		} else {
			// undo the particle's own basis (PPM leaves it unrotated) and keep its scale
			mat4 world = mat4(vec4(normalize(MODEL_MATRIX[0].xyz), 0.0), vec4(normalize(MODEL_MATRIX[1].xyz), 0.0), vec4(normalize(MODEL_MATRIX[2].xyz), 0.0), vec4(pos, 1.0));
			MODELVIEW_MATRIX = VIEW_MATRIX * world;
			VERTEX = v * sc + vo;
			// small pull toward the camera so quads / rings lying exactly on the ground (y = 0) do not z-fight with the floor
			vec3 wv = (world * vec4(VERTEX, 1.0)).xyz;
			VERTEX += transpose(mat3(world)) * normalize(INV_VIEW_MATRIX[3].xyz - wv) * ground_bias;
		}
	}
	if (render_kind < 2) {   // billboards: Flip mirrors the texture; meshes were mirrored above
		if (flip_uv.x > 0.5) uv.x = 1.0 - uv.x;
		if (flip_uv.y > 0.5) uv.y = 1.0 - uv.y;
	}
	if (anim_frames.x * anim_frames.y > 1.0) {
		float n = anim_row >= 0.0 ? anim_frames.x : anim_frames.x * anim_frames.y;
		float f = floor(fract(INSTANCE_CUSTOM.z) * n);
		float col = anim_row >= 0.0 ? f : mod(f, anim_frames.x);
		float row = anim_row >= 0.0 ? anim_row : floor(f / anim_frames.x);
		uv = vec2(col / anim_frames.x, 1.0 - (row + 1.0) / anim_frames.y) + uv / anim_frames;
	}
	v_uv = uv;
	v_world = (INV_VIEW_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0))).xyz;
}
