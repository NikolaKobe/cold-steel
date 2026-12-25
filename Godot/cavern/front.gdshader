// 画面最前面的一层：洞顶垂下来的钟乳石、树根和蛛丝。离镜头近，所以整层虚化；顶上再压一道暗，像头顶的岩石
shader_type canvas_item;
uniform sampler2D front : filter_linear, repeat_disable;
uniform float blur_px = 5.0;
uniform float roof = 0.6;

void fragment() {
	vec4 acc = vec4(0.0);
	for (int i = 0; i < 14; i++) {
		float a = float(i) * 2.39996323;
		vec2 o = vec2(cos(a), sin(a)) * sqrt((float(i) + 0.5) / 14.0) * blur_px * SCREEN_PIXEL_SIZE;
		vec4 c = texture(front, UV + o);
		acc += vec4(c.rgb * c.a, c.a);
	}
	acc /= 14.0;
	vec3 rgb = acc.rgb / max(acc.a, 0.001);
	float edge = 0.13 + 0.03 * sin(UV.x * 17.0) + 0.02 * sin(UV.x * 41.0 + 1.3);
	float shade = roof * smoothstep(edge, 0.0, UV.y);
	float a = acc.a + shade * (1.0 - acc.a);
	COLOR = vec4(mix(vec3(0.008, 0.012, 0.02), rgb, acc.a / max(a, 0.001)), a);
}
