// hun0fx — port of SH_HunFX_common / common_front / common_back (Unity, Amplify) for GPUParticles3D.
// Colors arrive linear. UVs are handled in Unity convention (v up) and flipped only when sampling.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "hunfx_inc.gdshaderinc"

uniform sampler2D tex_main : repeat_enable, filter_linear_mipmap;
uniform sampler2D tex_diss : repeat_enable, filter_linear_mipmap;
uniform sampler2D tex_mask : repeat_enable, filter_linear_mipmap;
uniform sampler2D tex_dist : repeat_enable, filter_linear_mipmap;
uniform sampler2D tex_sub : repeat_enable, filter_linear_mipmap;
uniform vec4 srgb = vec4(0.0);          // main, diss, mask, dist: decode sRGB in the shader
uniform vec4 clamp_uv = vec4(0.0);      // same order: clamp instead of repeat
uniform vec4 main_uv = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 diss_uv = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 dist_uvs = vec4(1.0, 1.0, 0.0, 0.0);
uniform vec4 color1 = vec4(1.0);
uniform vec4 color2 = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 udrl = vec4(0.0);
uniform vec4 flags = vec4(0.0);         // main uv swap, diss uv swap, mask uv swap, invert fresnel
uniform vec4 sub = vec4(0.0, 1.0, 0.0, 0.0);
uniform vec2 main_spd = vec2(0.0);
uniform vec2 diss_spd = vec2(0.0);
uniform vec2 smooth_step = vec2(0.0, 1.0);
uniform vec2 dcs = vec2(0.0, 1.0);
uniform vec2 mask_tile = vec2(1.0);
uniform vec2 mask_off = vec2(0.0);
uniform vec2 mask_spd = vec2(0.0);
uniform float color_intensity = 1.0;
uniform float mask_mult = 1.0;
uniform float dist_intensity = 0.0;
uniform float fresnel_pow = 5.0;
uniform bool use_color = false;
uniform bool diss_color = false;
uniform bool posx_scroll = false;
uniform bool use_fresnel = false;
uniform bool legacy = false;            // common_front / common_back

float s2l(float x) { return x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4); }
vec3 s2l3(vec3 c) { return vec3(s2l(c.r), s2l(c.g), s2l(c.b)); }
float sstep(float a, float b, float x) { float d = b - a; if (abs(d) < 1e-6) return x > a ? 1.0 : 0.0; float t = clamp((x - a) / d, 0.0, 1.0); return t * t * (3.0 - 2.0 * t); }
// Clamp-to-edge on a repeating sampler: stay half a texel inside, or bilinear filtering blends in the opposite edge.
vec4 tex(sampler2D t, vec2 uv, float clampit) { if (clampit > 0.5) { vec2 h = 0.5 / vec2(textureSize(t, 0)); uv = clamp(uv, h, 1.0 - h); } return texture(t, vec2(uv.x, 1.0 - uv.y)); }



void fragment() {
	vec4 cd = hunfx_custom();
	vec2 uv = v_uv;
	float t = TIME;
	float dist = tex(tex_dist, uv * dist_uvs.xy + t * dist_uvs.zw, clamp_uv.w).r; if (srgb.w > 0.5) dist = s2l(dist); dist *= legacy ? 0.0 : dist_intensity;
	vec2 scroll = posx_scroll ? vec2(cd.y, 0.0) : vec2(0.0, cd.y);
	vec2 muv = ((uv + dist + scroll) + main_uv.xy) * main_uv.zw + t * main_spd; if (flags.x > 0.5) muv = muv.yx;
	vec4 m = tex(tex_main, muv, clamp_uv.x); if (srgb.x > 0.5) m.rgb = s2l3(m.rgb);
	vec2 duv = ((scroll + uv + dist) + diss_uv.xy) * diss_uv.zw + t * diss_spd; if (flags.y > 0.5) duv = duv.yx;
	float dg = tex(tex_diss, duv, clamp_uv.y).g; if (srgb.y > 0.5) dg = s2l(dg);
	if (sub.x > 0.5) dg -= texture(tex_sub, vec2(uv.x, 1.0 - uv.y)).r * sub.y + sub.z;
	float cm = legacy ? m.r : (diss_color ? sstep(dcs.x, dcs.y, dg) : sstep(dcs.x, dcs.y, m.r));
	vec4 col = (use_color || legacy) ? mix(color2, color1, cm) : m;
	vec3 rgb = col.rgb * (color_intensity + cd.z) * v_color.rgb;
	float a = m.a * v_color.a * sstep(smooth_step.x, smooth_step.y, dg - cd.x);
	if (use_fresnel) { float fr = clamp(pow(max(0.0, 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)))), legacy ? 5.0 : fresnel_pow), 0.0, 1.0); if (flags.w > 0.5) fr = 1.0 - fr; a *= fr; }
	if (legacy) { float mb = tex(tex_mask, uv * mask_tile + mask_off, clamp_uv.z).r; if (srgb.z > 0.5) mb = s2l(mb); a *= mb; }
	else { vec2 kuv = uv * mask_tile + mask_off + t * mask_spd + dist; if (flags.z > 0.5) kuv = kuv.yx; float mb = tex(tex_mask, kuv, clamp_uv.z).b; if (srgb.z > 0.5) mb = s2l(mb); a *= clamp(mb * mask_mult, 0.0, 1.0); }
	a *= sstep(0.0, udrl.y, uv.y) * sstep(0.0, udrl.x, 1.0 - uv.y) * sstep(0.0, udrl.w, uv.x) * sstep(0.0, udrl.z, 1.0 - uv.x);
	ALBEDO = hunfx_grade(rgb);
	if (OUTPUT_IS_SRGB) ALBEDO = hunfx_l2s(ALBEDO);
	a *= hunfx_floor_fade(CAMERA_POSITION_WORLD, -VERTEX.z);
	ALPHA = clamp(a, 0.0, 1.0);
}
