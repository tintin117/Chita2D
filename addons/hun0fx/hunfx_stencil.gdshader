// hun0fx — port of SH_HunFX_Stencil (ground cracks).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "hunfx_inc.gdshaderinc"
uniform sampler2D tex_main : repeat_enable, filter_linear_mipmap;
uniform float srgb_main = 0.0;
uniform vec4 st = vec4(1.0, 1.0, 0.0, 0.0);
uniform vec4 main_color = vec4(1.0);
uniform vec4 bg_color = vec4(0.0);
uniform float sharpness = 1.0;
float s2l(float x) { return x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4); }
void fragment() {
	vec4 cd = hunfx_custom();
	vec2 uv = v_uv * st.xy + st.zw;
	vec4 m = texture(tex_main, vec2(uv.x, 1.0 - uv.y));
	if (srgb_main > 0.5) m.rgb = vec3(s2l(m.r), s2l(m.g), s2l(m.b));
	float t = sharpness > 1e-5 ? clamp((m.r - cd.x) / sharpness, 0.0, 1.0) : (m.r > cd.x ? 1.0 : 0.0);   // strict: at age 0 (dissolve 0) the empty background must stay hidden
	ALBEDO = hunfx_grade(mix(bg_color.rgb, main_color.rgb, m.rgb));
	if (OUTPUT_IS_SRGB) ALBEDO = hunfx_l2s(ALBEDO);
	ALPHA = t * t * (3.0 - 2.0 * t);
}
