// P4 水渠水面：按 20 纹素/米量化的世界坐标画波纹色带和横向闪光点，保持和像素贴图同一网格。
shader_type spatial;
render_mode specular_schlick_ggx;

uniform vec4 deep : source_color = vec4(0.06, 0.16, 0.18, 1.0);
uniform vec4 shallow : source_color = vec4(0.16, 0.35, 0.34, 1.0);
uniform vec4 glint : source_color = vec4(0.62, 0.95, 1.0, 1.0);
uniform float glint_rate = 0.06;
uniform float ripple = 0.6;
uniform float texels_per_m = 20.0;

varying vec3 wpos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 px = floor(wpos.xz * texels_per_m);
	float w = sin(px.x * 0.11 + TIME * 1.2 + sin(px.y * 0.45 + TIME * 0.7) * 1.6) * 0.5 + 0.5;
	w = floor(w * 4.0) / 4.0;  // 四级色阶，像素画的水纹
	vec3 c = mix(deep.rgb, shallow.rgb, w * ripple);
	// 横向 4 纹素的闪光短线，各自按随机相位明灭
	vec2 cell = floor(px / vec2(4.0, 1.0));
	float phase = floor(TIME * 1.5 + hash(cell) * 8.0);
	float g = step(1.0 - glint_rate, hash(cell + phase * 0.37));
	ALBEDO = c;
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
	EMISSION = glint.rgb * g * 0.9;
}
