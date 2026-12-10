shader_type canvas_item;
// The sub-screens' backdrop: the Diorama, blurred ~5px and dimmed to 30% (prototype: blur(5px) brightness(.3)).
uniform float radius = 5.0;
uniform float bright = 0.36;
void fragment() {
	vec2 px = radius / vec2(textureSize(TEXTURE, 0)) * 3.0;
	vec3 sum = vec3(0.0);
	float wsum = 0.0;
	for (int x = -2; x <= 2; x++) {
		for (int y = -2; y <= 2; y++) {
			float w = exp(-float(x * x + y * y) / 4.0);
			sum += texture(TEXTURE, UV + vec2(float(x), float(y)) * px * 0.5).rgb * w;
			wsum += w;
		}
	}
	COLOR = vec4(sum / wsum * bright, 1.0);
}
