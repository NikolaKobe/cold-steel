// 密铺草叶：每个实例是一小簇（blades.png 里的一格），颜色取根部的地面色，整簇按根部受光取影。
shader_type spatial;
render_mode cull_disabled;
#include "res://town/lawn.gdshaderinc"

uniform sampler2D blades : filter_nearest, repeat_disable;
const vec2 CELL = vec2(16.0, 14.0);
const float KINDS = 8.0;
const float WIDE = 28.0;           // 面片宽（纹素）：两侧各留 6 格，草倒向一边时叶尖不会被切掉
uniform vec4 trail[12];            // 主角脚下和刚走过的位置：xyz、压倒程度 0..1（逐渐回弹）

varying flat vec3 root;            // 根部（世界坐标）
varying flat vec3 tone;
varying flat vec3 pick;            // 第几格、是否翻转、割低多少纹素
varying flat float gust;
varying flat vec2 push;            // 往左右倒多少、压低多少（-1..1、0..1）

void vertex() {
	root = MODEL_MATRIX[3].xyz;
	vec2 q = root.xz;
	vec3 m = mask_at(q);
	float n = edge_noise((floor(q * 32.0) + 0.5) / 32.0);
	float in_dirt = m.g + n * 0.5, in_road = m.r + n * 0.28;
	float h = hash(q);
	float edge = max(in_dirt, in_road);
	if (m.b > 0.4 || edge > 0.5) {
		VERTEX = vec3(0.0);            // 不在草坪上：收成一点，不画
	}
	tone = lawn_color(q);
	// 路边踩矮，草坪中间高低成片
	pick = vec3(floor(h * KINDS), step(0.5, fract(h * 37.0)),
			floor(mix(4.0, 0.0, clamp(noise(q * 0.4 + 3.0) * 1.4 - smoothstep(0.25, 0.5, edge) * 0.6, 0.0, 1.0)) + fract(h * 91.0) * 2.0));
	push = vec2(0.0);
	for (int i = 0; i < 12; i++) {
		vec3 d = root - trail[i].xyz;
		float w = trail[i].w * (1.0 - smoothstep(0.35, 1.05, length(d.xz * vec2(1.0, 0.85)))) * step(abs(d.y), 0.6);
		if (w > push.y) {
			float side = abs(d.x) < 0.06 ? (h < 0.5 ? -1.0 : 1.0) : sign(d.x);      // 正中间的随机选一边
			push = vec2(side * w, w);
		}
	}
	float t = floor(TIME * 10.0) / 10.0;                                      // 和其他植物一样每秒 10 格
	gust = noise(q * vec2(0.22, 0.3) - vec2(t * 0.9, t * 0.25));              // 风一阵一阵扫过草坪
}

void fragment() {
	vec2 px = floor(UV * vec2(WIDE, CELL.y));
	px.x -= (WIDE - CELL.x) * 0.5;
	px.y -= pick.z + round(push.y * max(0.0, 4.0 - pick.z));                    // 整簇往下沉，露出的部分变矮
	if (px.y < 0.0) {
		discard;
	}
	float k = 1.0 - px.y / CELL.y;
	px.x -= round((gust * 2.0 - 0.7) * 2.6 * k * k * (1.0 - push.y) + push.x * 14.0 * k);
	if (px.x < 0.0 || px.x >= CELL.x) {
		discard;
	}
	px.x = pick.y > 0.5 ? CELL.x - 1.0 - px.x : px.x;
	vec4 c = texelFetch(blades, ivec2(px + vec2(pick.x * CELL.x, 0.0)), 0);
	if (c.a < 0.5) {
		discard;
	}
	ALBEDO = tone * (1.0 - 0.12 * push.y) * (mix(0.72, 1.42, c.r) + smoothstep(0.62, 0.85, gust) * c.r * 0.22);   // 根部 = 地面色，叶尖提亮，风头上再亮一点
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	LIGHT_VERTEX = (VIEW_MATRIX * vec4(root + vec3(0.0, 0.05, 0.0), 1.0)).xyz;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
