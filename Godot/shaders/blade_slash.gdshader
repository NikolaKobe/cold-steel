// 普攻刀光（双插槽真实挥砍斜面逐帧挤出扇形拖尾，动作原速）
// UV.x：采样点序号（固定步进，纹理不随拖尾变长而滑动）；UV.y：0=剑柄(内缘) → 1=剑尖(外缘白热刃口)
// u_start/u_end：把 UV.x 归一化为 0(起手端)..1(刃端)，用于收招后的蚀刻淡出；fade 0→1。
shader_type canvas_item;
render_mode blend_mix, unshaded;

uniform vec4 col_dim : source_color = vec4(0.52, 0.70, 0.86, 1.0);
uniform vec4 col_mid : source_color = vec4(0.80, 0.94, 0.97, 1.0);
uniform vec4 col_hot : source_color = vec4(1.0, 0.995, 0.97, 1.0);
uniform float u_start : hint_range(0.0, 1.0) = 0.0;
uniform float u_end : hint_range(0.0, 1.0) = 1.0;
uniform float fade : hint_range(0.0, 1.0) = 0.0;
uniform float intensity : hint_range(0.0, 1.5) = 1.0;
uniform float max_alpha : hint_range(0.0, 1.0) = 1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	float v = UV.y;
	float u = clamp((UV.x - u_start) / max(u_end - u_start, 0.0001), 0.0, 1.0);
	float a = UV.x * 34.0;                       // 稳定纹理坐标（不随拖尾变长滑动）

	// 沿弧柔丝（低频顺弧丝理 + 少量细丝，低对比，避免线条毛糙）
	float s1 = vnoise(vec2(a * 0.50 + 2.3, v * 14.0));
	float s2 = vnoise(vec2(a * 1.05 - 1.7, v * 32.0 + 4.0));
	float streak = s1 * 0.70 + s2 * 0.30;
	float tailness = 1.0 - smoothstep(0.08, 0.75, u);

	// 收招后：从起手端（u=0）向刃端（u=1）颗粒蚀刻
	float n_fade = fbm(vec2(a * 1.2, v * 9.0));
	float fade_mask = 1.0;
	if (fade > 0.0001) {
		float fade_edge = u + (n_fade - 0.5) * 0.22 - fade * 1.12;
		fade_mask = smoothstep(-0.07, 0.15, fade_edge);
	}

	// 外缘：高斯白热刃线 + 外柔晕（无硬阶梯）；内缘（剑柄侧）柔化透明
	float inner_fade = smoothstep(0.0, 0.36, v);
	float outer_cut = 1.0 - smoothstep(0.955, 1.0, v);
	float rim = exp(-pow((v - 0.865) / 0.080, 2.0));
	float rim_core = exp(-pow((v - 0.880) / 0.040, 2.0));
	float edge = exp(-pow((v - 0.930) / 0.032, 2.0));
	float halo = exp(-pow((v - 0.84) / 0.17, 2.0)) * 0.45;
	float lead = smoothstep(0.86, 0.99, u) * smoothstep(0.18, 0.62, v);   // 刃端（最新姿态刀线）柔和白热前沿

	float fibre = mix(1.0, 0.58 + 0.42 * smoothstep(0.15, 0.85, streak), 0.28 + 0.20 * tailness);
	float body_density = mix(0.30, 0.92, smoothstep(0.0, 0.85, v));
	float a_body = inner_fade * outer_cut * body_density * fibre * (1.0 - rim * 0.80);

	// 起手端羽化拉丝（低对比）
	float hair_mod = mix(1.0, 0.40 + 0.60 * smoothstep(0.20, 0.82, streak), tailness * 0.45);
	float tips = smoothstep(0.0, 0.04, u) * smoothstep(1.0, 0.965, u);

	float alpha = max(max(a_body * hair_mod, rim * 0.92), max(edge * 0.90, lead * 0.82));
	alpha = max(alpha, halo * outer_cut);
	alpha *= tips;
	alpha *= mix(1.0, fade_mask, 0.90);
	alpha *= outer_cut;
	alpha *= 1.0 - 0.30 * smoothstep(0.75, 1.0, fade);

	vec3 body_col = mix(col_dim.rgb, col_mid.rgb, smoothstep(0.02, 0.78, v));
	vec3 col = mix(body_col, col_hot.rgb, clamp(max(max(rim_core, edge), max(lead * 0.88, rim * 0.45)), 0.0, 1.0));
	COLOR = vec4(col * intensity, clamp(alpha, 0.0, 1.0) * max_alpha);
}
