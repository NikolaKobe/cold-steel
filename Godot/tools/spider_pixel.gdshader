shader_type canvas_item;
render_mode unshaded;

// 蜘蛛三渲二烘焙用降采样着色器：把 3D 渲染视口（4x 超采样）压成像素画。
// 与主角 armed_idle.gdshader 保持同一套像素密度和墨线色，但保留蜘蛛自身的配色，
// 不做强制调色板映射，避免卵囊母蛛的卵和背纹颜色丢失。
uniform sampler2D model_tex : filter_nearest, repeat_disable;
uniform float ratio = 4.0;          // 3D 渲染边长 / 输出边长，必须为整数
uniform float alpha_cut = 0.40;     // 覆盖率低于该值视为透明
uniform float outline_alpha = 0.16; // 邻格 alpha 高于该值时勾一圈墨线
uniform vec3 ink = vec3(0.055, 0.060, 0.098);
uniform int shade_levels = 8;       // 每个颜色通道的色阶数（三渲二硬边分层）

vec4 block(vec2 center_uv, float texel) {
	vec4 sum = vec4(0.0);
	int n = int(ratio);
	float r = float(n);
	for (int y = 0; y < n; y++) {
		for (int x = 0; x < n; x++) {
			vec2 off = (vec2(float(x) + 0.5, float(y) + 0.5) / r - 0.5) * r * texel;
			vec4 s = texture(model_tex, center_uv + off);
			// 按 alpha 加权平均，避免透明背景把边缘颜色拉黑
			sum.rgb += s.rgb * s.a;
			sum.a += s.a;
		}
	}
	if (sum.a > 0.0001) {
		sum.rgb /= sum.a;
	}
	sum.a /= r * r;
	return sum;
}

float coverage(vec2 center_uv, float texel) {
	return block(center_uv, texel).a;
}

vec3 posterize(vec3 c, int levels) {
	// 色阶取每档中点，避免向下取整把颜色压偏色（例如橄榄绿偏成荧光绿）
	float l = float(levels);
	vec3 q = floor(min(c * l, vec3(l - 0.001)));
	return (q + 0.5) / l;
}

void fragment() {
	vec2 tex_size = vec2(textureSize(model_tex, 0));
	vec2 grid = floor(tex_size / ratio);
	vec2 cell = floor(UV * grid);
	vec2 center_uv = (cell + 0.5) / grid;
	float texel = 1.0 / tex_size.x;

	vec4 c = block(center_uv, texel);
	// 透明格：如果紧邻的上下左右格有实体，就补一圈墨线描边
	float around = max(
		max(coverage(center_uv + vec2(texel * ratio, 0.0), texel),
			coverage(center_uv - vec2(texel * ratio, 0.0), texel)),
		max(coverage(center_uv + vec2(0.0, texel * ratio), texel),
			coverage(center_uv - vec2(0.0, texel * ratio), texel)));
	vec4 solid = vec4(posterize(clamp(c.rgb, 0.0, 1.0), shade_levels), 1.0);
	vec4 outline = around >= outline_alpha ? vec4(ink, 1.0) : vec4(0.0);
	COLOR = c.a >= alpha_cut ? solid : outline;
}