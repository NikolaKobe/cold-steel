// 整栋半透明的三个阶段（同一份着色器加不同宏编译，由 occlusion_fade.gd 组合）：
// GHOST_DEPTH 先只写深度 → GHOST_COLOR 只画最外层表面 → GHOST_FOCUS 把深度挪到主角处，避免景深把透出来的主角也糊掉
#if defined(GHOST_DEPTH)
render_mode depth_draw_always, shadows_disabled;
#elif defined(GHOST_COLOR)
render_mode depth_draw_never;
#elif defined(GHOST_FOCUS)
render_mode depth_draw_always, depth_test_inverted, shadows_disabled;
#endif

// GHOST_FLAT：淡出时同步抹平贴图细节，免得瓦缝、砖缝叠在后面的路和墙上
#if defined(GHOST_COLOR)
#define GHOST_FLAT (1.0 - ghost.x)
#else
#define GHOST_FLAT 0.0
#endif

#if defined(GHOST_DEPTH)
#define GHOST_OUT ALPHA = 0.0;
#elif defined(GHOST_COLOR)
instance uniform vec2 ghost = vec2(1.0, -38.0);   // (不透明度, 主角的视空间 z)
#define GHOST_OUT ALPHA = ghost.x; EMISSION *= ghost.x * ghost.x;   // 窗光一起变暗，不然夜里会剩下悬空的亮窗
#elif defined(GHOST_FOCUS)
instance uniform vec2 ghost = vec2(1.0, -38.0);
#define GHOST_OUT ALPHA = 0.0; DEPTH = FRAGCOORD.z * VERTEX.z / mix(ghost.y, VERTEX.z, ghost.x);
#else
#define GHOST_OUT
#endif
