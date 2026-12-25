// 水面涟漪：向外扩的圆环，按 32 纹素/米取整，和水面同一套像素。
// 必须关雾：叠加混合的面片若吃到雾，整张方片都会发亮，露出方块；水洼外的部分也裁掉
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D ctrl : filter_linear, repeat_disable;   // 水洼控制图，R 为离岸距离 / 2
uniform vec4 pool_area = vec4(0.0, 0.0, 1.0, 1.0);
instance uniform float age = 1.0;
varying vec3 wp;
varying flat vec4 mid;      // 圆心 xz、半径

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	mid = vec4(MODEL_MATRIX[3].xz, length(MODEL_MATRIX[0].xyz) * 0.5, 0.0);
}

void fragment() {
	vec2 q = (floor(wp.xz * 32.0) + 0.5) / 32.0;
	float d = length(q - mid.xy);
	float r = mix(0.08, mid.z - 0.08, sqrt(age));
	float ring = max(step(abs(d - r), 0.035), 0.5 * step(abs(d - r * 0.55), 0.025));
	float wet = step(0.04, textureLod(ctrl, (q - pool_area.xy) / pool_area.zw, 0.0).r);
	float a = ring * wet * floor((1.0 - age) * 5.0 + 0.5) / 5.0;
	if (a <= 0.0) {
		discard;
	}
	ALBEDO = vec3(0.09, 0.19, 0.21) * a;
}
