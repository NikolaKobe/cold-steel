// 整栋半透明的三个阶段（同一份着色器加不同宏编译，由 occlusion_fade.gd 组合）：
// GHOST_DEPTH 先只写深度 → GHOST_COLOR 只画最外层表面 → GHOST_FOCUS 把深度挪到透过它看见的东西那里：
// 主角、后面的树和路各按自己的远近虚实，不受这层半透明影响
#if defined(GHOST_DEPTH)
render_mode depth_draw_always, shadows_disabled;
#elif defined(GHOST_COLOR)
render_mode depth_draw_never;
#elif defined(GHOST_FOCUS)
render_mode depth_draw_always, depth_test_inverted, shadows_disabled;
#endif

// 改写深度给景深用的阶段。seen_z：不透明物体里最靠前的那个，在视空间的 z；自己被它挡住时不能改写
#if defined(GHOST_FOCUS) || defined(TREE_FOCUS)
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
float seen_z(vec2 uv, mat4 inv_p) {
	vec4 p = inv_p * vec4(uv * 2.0 - 1.0, textureLod(depth_tex, uv, 0.0).r, 1.0);
	return p.z / p.w;
}
float depth_at(float z, mat4 p) {
	return (p[2][2] * z + p[3][2]) / -z;
}
#endif

// GHOST_FLAT：淡出时同步抹平贴图细节，免得瓦缝、砖缝叠在后面的路和墙上
#if defined(GHOST_COLOR)
#define GHOST_FLAT (1.0 - ghost)
#else
#define GHOST_FLAT 0.0
#endif

#if defined(GHOST_DEPTH)
#define GHOST_OUT ALPHA = 0.0;
#elif defined(GHOST_COLOR)
instance uniform float ghost = 1.0;   // 不透明度
#define GHOST_OUT ALPHA = ghost; EMISSION *= ghost * ghost;   // 窗光一起变暗，不然夜里会剩下悬空的亮窗
#elif defined(GHOST_FOCUS)
instance uniform float ghost = 1.0;
#define GHOST_OUT float bz = seen_z(SCREEN_UV, INV_PROJECTION_MATRIX); if (VERTEX.z < bz) { discard; } ALPHA = 0.0; DEPTH = depth_at(mix(bz, VERTEX.z, clamp((ghost - 0.15) / 0.85, 0.0, 1.0)), PROJECTION_MATRIX);
#else
#define GHOST_OUT
#endif
