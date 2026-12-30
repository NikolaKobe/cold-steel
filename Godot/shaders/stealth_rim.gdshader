shader_type canvas_item;
// 隐身烟雾：沿人物轮廓采样外圈，只画人物外侧的一圈描边 + 可选外柔晕（不覆盖人物内部）
// 方案 A：冷蓝反光细描边 + 淡外晕（替代旧版纯黑框）
uniform vec3 rim_color = vec3(0.62, 0.85, 1.0);
uniform float radius_px = 1.15;
uniform float rim_alpha = 0.58;
uniform float glow_alpha = 0.20;
uniform float glow_radius_px = 3.0;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float max_a = 0.0;
	vec2 px = TEXTURE_PIXEL_SIZE * radius_px;
	for (int i = 0; i < 8; i++) {
		float ang = float(i) * 0.78539816;
		vec2 off = vec2(cos(ang), sin(ang)) * px;
		max_a = max(max_a, texture(TEXTURE, UV + off).a);
	}
	float ring = clamp(max_a - c.a, 0.0, 1.0);
	float halo = 0.0;
	if (glow_alpha > 0.0001) {
		float max_g = 0.0;
		vec2 gpx = TEXTURE_PIXEL_SIZE * glow_radius_px;
		for (int i = 0; i < 12; i++) {
			float ang = float(i) * 0.52359878;
			vec2 off = vec2(cos(ang), sin(ang)) * gpx;
			max_g = max(max_g, texture(TEXTURE, UV + off).a);
		}
		halo = clamp(max_g - max(max_a, c.a), 0.0, 1.0);
	}
	float a = clamp(ring * rim_alpha + halo * glow_alpha, 0.0, 1.0);
	COLOR = vec4(rim_color, a);
}
