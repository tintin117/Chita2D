// hun0fx — port of SH_HunFX_simple.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "hunfx_inc.gdshaderinc"
uniform sampler2D tex_main : repeat_enable, filter_linear_mipmap;
uniform float srgb_main = 0.0;
uniform vec4 tint = vec4(1.0);
uniform vec4 uvs = vec4(1.0, 1.0, 0.0, 0.0);
uniform vec2 pan = vec2(0.0);
uniform bool use_color = false;
uniform bool gas_alpha = false;
float s2l(float x) { return x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4); }
void fragment() {
	vec2 uv = v_uv * uvs.xy + uvs.zw + TIME * pan;
	vec4 m = texture(tex_main, vec2(uv.x, 1.0 - uv.y));
	if (srgb_main > 0.5) m.rgb = vec3(s2l(m.r), s2l(m.g), s2l(m.b));
	vec4 c = use_color ? m * v_color : v_color;
	float al = gas_alpha ? m.g : m.a;
	ALBEDO = hunfx_grade(tint.rgb * c.rgb);
	if (OUTPUT_IS_SRGB) ALBEDO = hunfx_l2s(ALBEDO);
	ALPHA = clamp(al * v_color.a, 0.0, 1.0);
}
