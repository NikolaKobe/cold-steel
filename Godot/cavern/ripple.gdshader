// 水面涟漪：一圈向外扩的亮环
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
instance uniform float age = 1.0;

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float r = mix(0.12, 0.92, sqrt(age));
	float ring = smoothstep(0.10, 0.0, abs(d - r)) + 0.5 * smoothstep(0.07, 0.0, abs(d - r * 0.6));
	ALBEDO = vec3(0.45, 0.72, 0.78) * ring * (1.0 - age) * (1.0 - age) * 0.7;
}
