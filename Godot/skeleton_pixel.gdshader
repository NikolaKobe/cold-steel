shader_type canvas_item;
render_mode unshaded;

// 骷髅兵图集：每个像素块取 4×4 采样里出现最多的颜色（不取平均，色块不会混灰），外加 1 像素墨线。
uniform sampler2D model_tex : filter_nearest, repeat_disable;
uniform float alpha_cut = 0.42;
uniform vec3 ink = vec3(0.055, 0.060, 0.098);
const int RATIO = 4;
const int COUNT = 16;

float coverage(ivec2 cell) {
	ivec2 size = textureSize(model_tex, 0);
	float sum = 0.0;
	for (int i = 0; i < COUNT; i++) {
		ivec2 p = cell * RATIO + ivec2(i % RATIO, i / RATIO);
		if (p.x >= 0 && p.y >= 0 && p.x < size.x && p.y < size.y) {
			sum += texelFetch(model_tex, p, 0).a;
		}
	}
	return sum / float(COUNT);
}

vec3 dominant(ivec2 cell) {
	vec4 s[COUNT];
	for (int i = 0; i < COUNT; i++) {
		s[i] = texelFetch(model_tex, cell * RATIO + ivec2(i % RATIO, i / RATIO), 0);
	}
	vec3 best = ink;
	float most = 0.0;
	for (int i = 0; i < COUNT; i++) {
		if (s[i].a < 0.5) {
			continue;
		}
		float votes = 0.0;
		for (int j = 0; j < COUNT; j++) {
			vec3 d = abs(s[i].rgb - s[j].rgb);
			votes += s[j].a * step(max(d.r, max(d.g, d.b)), 0.02);
		}
		// 眼睛红光只有一两个像素，多给票数才不会闪没
		votes *= s[i].r > 0.9 && s[i].g < 0.35 ? 2.0 : 1.0;
		if (votes > most) {
			most = votes;
			best = s[i].rgb;
		}
	}
	return best;
}

void fragment() {
	ivec2 cell = ivec2(floor(UV * vec2(textureSize(model_tex, 0) / RATIO)));
	if (coverage(cell) >= alpha_cut) {
		COLOR = vec4(dominant(cell), 1.0);
	} else {
		float around = max(max(coverage(cell + ivec2(1, 0)), coverage(cell - ivec2(1, 0))),
			max(coverage(cell + ivec2(0, 1)), coverage(cell - ivec2(0, 1))));
		COLOR = around >= alpha_cut ? vec4(ink, 1.0) : vec4(0.0);
	}
}
