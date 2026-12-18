shader_type spatial;
// 主角投影：取当前精灵帧的剪影，铺在地面上（几何在 hub_city.gd 按主光方向斜切），只输出半透明黑色
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

uniform sampler2D sheet : filter_nearest, repeat_disable;
uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);  // 当前帧在整张表里的 uv（x, y, w, h）
uniform float alpha = 0.4;

void fragment() {
	float a = texture(sheet, region.xy + UV * region.zw).a;
	if (a < 0.5) {
		discard;
	}
	ALBEDO = vec3(0.0);
	ALPHA = alpha;
}
