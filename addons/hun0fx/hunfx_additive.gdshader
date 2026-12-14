// hun0fx — Unity legacy Particles/Additive.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "hunfx_inc.gdshaderinc"
uniform sampler2D tex_main : repeat_enable, filter_linear_mipmap;
uniform float srgb_main = 0.0;
uniform vec4 st = vec4(1.0, 1.0, 0.0, 0.0);
uniform vec4 tint = vec4(0.5);
float s2l(float x) { return x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4); }
void fragment() {
	vec2 uv = v_uv * st.xy + st.zw;
	vec4 m = texture(tex_main, vec2(uv.x, 1.0 - uv.y));
	if (srgb_main > 0.5) m.rgb = vec3(s2l(m.r), s2l(m.g), s2l(m.b));
	vec4 c = 2.0 * tint * v_color * m;
	ALBEDO = hunfx_grade(c.rgb * c.a);
	if (OUTPUT_IS_SRGB) ALBEDO = hunfx_l2s(ALBEDO);
	ALPHA = 0.0;   // premultiplied with alpha 0 = purely additive in colour and leaves the render alpha alone (blend_add wrote alpha 1: an opaque black square in HunFX2D)
}
