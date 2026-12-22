// 小镇地面：遮罩 R = 石板路、G = 土边、B = 河（镂空，露出下面的水面）。边界按 32 纹素/米取整并加噪声，不会是光滑的弧线。
shader_type spatial;
#include "res://town/lawn.gdshaderinc"
uniform sampler2D cobble : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cobble_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 q = (floor(wp.xz * 32.0) + 0.5) / 32.0;
	vec3 m = mask_at(q);
	if (m.b > 0.5) {
		discard;
	}
	float n = edge_noise(q);
	vec2 uv = wp.xz / 3.2;
	float big = noise(q * 0.21) * 0.6 + noise(q * 0.7) * 0.4;     // 大片明暗，草地不会一个颜色铺满
	vec3 g = lawn_color(q) * mix(0.7, 0.86, hash(q));              // 草坪只铺底色，草叶由 lawn.gdshader 长出来
	vec3 nm = vec3(0.5, 0.5, 1.0);
	if (m.g + n * 0.5 > 0.5) {
		g = texture(dirt, uv).rgb * vec3(0.46, 0.44, 0.42);
		nm = texture(dirt_n, uv).rgb;
	}
	if (m.r + n * 0.28 > 0.5) {
		g = texture(cobble, uv).rgb * mix(0.86, 1.08, big);
		nm = texture(cobble_n, uv).rgb;
	}
	ALBEDO = g;
	NORMAL_MAP = nm;
	ROUGHNESS = 0.92;
	SPECULAR = 0.25;
}
