// 2D 植物面片：硬边裁切、整纹素逐行平移的摆动、体积法线受光。
// INSTANCE_CUSTOM = (相位 0..1, 明暗倍率, 左右翻转 0/1；crown 开启时为面片在树冠里的位置, 摆动倍率)
shader_type spatial;
render_mode cull_disabled;
// TREE_FOCUS：树的附加阶段（town_flora.gd 用同一份代码加宏编译）。最后画，不出颜色，只把看得见的树的深度改写到树根处，
// 让景深把整棵树当成一个距离，不会一半叶团糊、一半清晰。不透明阶段的前后遮挡已经算完，不受影响
#ifdef TREE_FOCUS
render_mode depth_draw_always, depth_test_inverted, shadows_disabled;
varying flat float root_z;
#endif
#include "res://town/ghost.gdshaderinc"

uniform sampler2D tex : source_color, filter_nearest, repeat_disable;
uniform sampler2D nrm : filter_nearest, repeat_disable;
uniform float frames = 1.0;       // > 1：贴图是横排的序列帧，按 fps 循环播放
uniform float fps = 7.0;
uniform float sway_px = 2.0;      // 末端最大位移（纹素）
uniform float hang = 0.0;         // 0 = 根在下（草、花），1 = 根在上（柳条）
uniform float whole = 0.0;        // 1 = 整片一起动（树冠叶团）
uniform float rustle = 0.0;       // 叶簇抖动：随机小块错开 1 纹素
uniform float speed = 1.0;
uniform float up_light = 0.45;    // 法线朝上的比例，越大越接近地面受光
uniform float sat = 0.72;         // 主城调色会把饱和度再推高，贴图先压一点
uniform float gain = 0.62;
uniform vec2 crown = vec2(0.0);   // > 0：树冠面片，按整棵树冠的球面受光；值为面片半宽、半高占树冠半径的比例
uniform vec3 sun_off = vec3(0.0, 1.0, 1.7);  // 树冠取阴影的位置往主光方向挪多少（米）
uniform float crown_back = 0.45;             // 树冠逆光透亮的比例
uniform vec3 back : source_color = vec3(0.22, 0.28, 0.11);  // 逆光透亮

uniform vec3 hero = vec3(0.0, -99.0, 0.0);  // 主角胸口（世界坐标）
uniform float fade_r = 0.0;                 // > 0：挡在主角前面时，主角周围这么多米内镂空成网点

varying flat vec4 inst;
varying flat vec4 tint;           // rgb = 每棵树自己的叶色；a：负数 = 正由半透明副本代替，只留影子；大于 2 时减 4 = 树根比面片原点远多少（米）

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	inst = INSTANCE_CUSTOM;
	tint = COLOR;
#ifdef TREE_FOCUS
	root_z = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).z - (COLOR.a > 2.0 ? COLOR.a - 4.0 : 0.0);
#endif
}

void fragment() {
	if (tint.a < 0.0 && !IN_SHADOW_PASS) {
		discard;
	}
	vec2 sz = vec2(textureSize(tex, 0)) / vec2(frames, 1.0);
	vec2 px = floor(UV * sz);
	float t = floor(TIME * 10.0) / 10.0 * speed;
	float k = mix(1.0 - px.y / sz.y, px.y / sz.y, hang);
	k = mix(k * k, 1.0, whole);
	float ph = inst.x * TAU;
	float row = px.y * 0.07 * (1.0 - whole) * mix(1.0, -1.0, hang);
	float gust = 0.6 + 0.4 * sin(t * 0.37 + ph * 0.3);
	float w = sin(t * 1.7 + ph + row) * 0.7 + sin(t * 2.9 + ph * 1.7 + row * 1.6) * 0.3;
	float off = round(w * gust * sway_px * k * inst.w);
	off += rustle * step(0.86, hash(floor(px / vec2(7.0, 6.0)) + floor(t * 2.5) * 0.17 + ph));
	px.x += off;
	if (px.x < 0.0 || px.x >= sz.x) {
		discard;
	}
	bool in_crown = crown.x > 0.0;
	bool flip = !in_crown && inst.z > 0.5;
	vec2 uv = (px + 0.5) / sz;
	uv.x = flip ? 1.0 - uv.x : uv.x;
	uv.x = (uv.x + mod(floor(TIME * fps + inst.x * frames), frames)) / frames;
	vec4 c = textureLod(tex, uv, 0.0);
	if (c.a < 0.5) {
		discard;
	}
	if (fade_r > 0.0 && !IN_SHADOW_PASS) {
		vec3 h = (VIEW_MATRIX * vec4(hero, 1.0)).xyz;
		float d = length(VERTEX.xy * (h.z / VERTEX.z) - h.xy);
		if (VERTEX.z > h.z + 0.5 && d < fade_r && (mod(px.x + px.y, 2.0) < 0.5 || d < fade_r * 0.72)) {
			discard;
		}
	}
	vec3 n = textureLod(nrm, uv, 0.0).rgb * 2.0 - 1.0;
	n.x *= flip ? -1.0 : 1.0;
	float shade = inst.y;
	if (in_crown) {
		vec2 c0 = vec2(floor(inst.z) / 63.0, fract(inst.z) / 0.98) * 2.0 - 1.0;
		vec2 p = c0 + ((px + 0.5) / sz * 2.0 - 1.0) * vec2(crown.x, -crown.y);   // 这个像素在树冠里的位置：左右、上下 -1..1
		vec3 nc = normalize(vec3(p.x, p.y * 0.85 + 0.2, sqrt(max(0.12, 1.0 - dot(p, p) * 0.8))));
		// 两层体积：每个叶团自己是一个球（团与团之间分得开），再按在树冠里的位置偏一点（整棵树仍有统一的明暗面）
		vec2 q = ((px + 0.5) / sz * 2.0 - 1.0) * vec2(1.0, -1.0);
		vec3 nq = normalize(vec3(q * 1.15, sqrt(max(0.05, 1.0 - dot(q, q) * 0.9))));
		n = normalize(n * 0.35 + nq * 0.75 + nc * 0.4);
		// 叶团朝主光的一侧亮、背光的底边暗；分 4 档，保持像素画的色阶感，档与档之间用叶子的明暗打散
		float leaf = dot(c.rgb, vec3(0.333)) * 1.1 - 0.2;
		float lit = dot(q, normalize(sun_off.xy + vec2(0.0, 0.6))) * 0.5 + 0.5 + leaf * 0.35;
		shade *= mix(0.44, 1.5, floor(clamp(lit, 0.0, 0.999) * 4.0) / 3.0);
		shade *= mix(0.72, 1.05, smoothstep(-1.0, 0.6, p.y));       // 树冠底部见不到天光
		LIGHT_VERTEX = VERTEX + (VIEW_MATRIX * vec4(sun_off, 0.0)).xyz;   // 阴影按树冠迎光一侧的外缘取样：收得到房子的影子，不收自己叶团之间的硬影
	} else {
		n = normalize(mix(n, vec3(0.0, 1.0, 0.25), up_light));
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);  // 面片都朝镜头（世界 +Z），法线直接按世界轴解释
	ALBEDO = mix(vec3(dot(c.rgb, vec3(0.2126, 0.7152, 0.0722))), c.rgb, sat) * gain * shade * tint.rgb;
	BACKLIGHT = back * (in_crown ? crown_back : 1.0);
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	GHOST_OUT
#ifdef TREE_FOCUS
	if (VERTEX.z < seen_z(SCREEN_UV, INV_PROJECTION_MATRIX) - 0.08) {     // 这里被别的东西挡住了
		discard;
	}
	ALPHA = 0.0;
	DEPTH = depth_at(root_z, PROJECTION_MATRIX);
#endif
}
