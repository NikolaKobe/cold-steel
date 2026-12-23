shader_type spatial;
// 主角投影：画一个罩住影子范围的盒子，按深度取出盒子后面的表面点，朝太阳方向反查是否被当前帧剪影挡住。
// 这样影子自然贴着拱桥、栏杆、台阶走。盒子和参数由 hub_city.gd 按主光方向给，只输出半透明黑色
render_mode unshaded, cull_front, depth_test_disabled, depth_draw_never, blend_mix;

uniform sampler2D sheet : filter_nearest, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);  // 当前帧在整张表里的 uv（x, y, w, h）
uniform float alpha = 0.4;
uniform vec2 along = vec2(0.0, -1.0);  // 影子伸出去的水平方向
uniform vec2 size = vec2(1.0, 1.5);    // 剪影宽、高（米）
uniform float stretch = 1.0;           // 影长 / 身高
const float MAX_DROP = 0.9;            // 比脚底低这么多的表面不接影子（桥下水面、河岸）

varying flat vec3 foot;

void vertex() {
	foot = MODEL_MATRIX[3].xyz;
}

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
#endif
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	vec3 p = (INV_VIEW_MATRIX * vec4(view.xyz / view.w, 1.0)).xyz - foot;
	float s = dot(p.xz, along);                       // 离「人物正对太阳」那个竖直面的水平距离
	float u = dot(p.xz, vec2(-along.y, along.x)) / size.x + 0.5;
	float v = (p.y + s / stretch) / size.y;           // 朝太阳走回那个面时升到的身高
	bool on_self = abs(p.z) < 0.03 && p.y > 0.03 && abs(p.x) < size.x * 0.5;   // 立绘自己那一层不接影子
	if (s < -0.02 || u < 0.0 || u > 1.0 || v < 0.0 || v > 1.0 || p.y < -MAX_DROP || on_self) {
		discard;
	}
	if (texture(sheet, region.xy + vec2(u, 1.0 - v) * region.zw).a < 0.5) {
		discard;
	}
	ALBEDO = vec3(0.0);
	ALPHA = alpha;
}
