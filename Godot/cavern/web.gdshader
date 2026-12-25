// 蛛丝：半透明，受光；seal 为封门时的亮度，open 为门开后的消散程度
shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 tint : source_color = vec4(0.82, 0.88, 0.92, 0.75);
uniform float seal = 0.0;
instance uniform float open = 0.0;
instance uniform float phase = 0.0;

void vertex() {
	VERTEX += NORMAL * sin(TIME * 0.9 + phase * 6.28 + UV.x * 3.0) * 0.03;
}

void fragment() {
	float a = texture(tex, UV).a;
	float burn = fract(sin(dot(floor(UV * 48.0), vec2(12.9898, 78.233))) * 43758.5453);
	a *= smoothstep(open - 0.12, open + 0.02, burn * 0.86 + UV.y * 0.14 + 0.02) ;
	ALBEDO = tint.rgb;
	ALPHA = clamp(a * tint.a * (1.0 + seal), 0.0, 1.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 0.8, 0.6, 0.0)).xyz);
	ROUGHNESS = 0.7;
	EMISSION = tint.rgb * (0.05 + seal * (0.32 + 0.08 * sin(TIME * 2.2)));
}
