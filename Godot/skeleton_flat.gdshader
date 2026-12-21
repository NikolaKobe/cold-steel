shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// 骷髅兵的块面明暗：贴图只存中间色，亮/中/暗三档硬切，画面里不会出现渐变色。
uniform sampler2D paint_tex : filter_nearest, repeat_disable, hint_default_white;
uniform vec3 base = vec3(1.0);
uniform bool glow = false;
uniform vec3 light_dir = vec3(-0.42, 0.74, 0.52);
uniform float light_edge = 0.62;
uniform float dark_edge = 0.02;

void fragment() {
	vec3 c = texture(paint_tex, UV).rgb * base;
	if (!glow) {
		vec3 n = normalize(FRONT_FACING ? NORMAL : -NORMAL);
		float lit = dot(n, normalize(light_dir));
		if (lit > light_edge) {
			c = min(c * vec3(1.18, 1.20, 1.22) + 0.015, vec3(1.0));
		} else if (lit < dark_edge) {
			c *= vec3(0.62, 0.56, 0.66);
		}
	}
	// 贴图按 sRGB 数值取色并分档，输出前转回线性
	ALBEDO = mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}
