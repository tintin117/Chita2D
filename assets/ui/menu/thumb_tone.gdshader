shader_type canvas_item;
uniform float sat = 0.55;
uniform float bright = 0.6;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float g = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	c.rgb = mix(vec3(g), c.rgb, sat) * bright;
	COLOR = c;
}
