// 荧光孢子：一间房一次画完。位置只由出生点和时间算出来，不存状态。
// 从菌盖上冒出，慢慢打着弯升高、散开、熄灭；有人走过会被带起的风拨开。
// near 为飘在镜头跟前的那一层，按镜头位置循环，永远在画面里。必须关雾，否则会露出方片
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
uniform float size = 0.13;
uniform float gain = 2.4;
uniform vec2 life = vec2(8.0, 15.0);
uniform float push = 0.7;
uniform float roam_far = 7.0;
uniform bool near = false;
uniform vec2 near_span = vec2(20.0, 10.0);
uniform vec4 walkers[8];        // 脚下 xz、半径
varying flat vec4 tint;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;                     // 相位、快慢、方向、大小
	vec3 from = MODEL_MATRIX[3].xyz;
	float a = seed.z * TAU;
	float shine = 0.75 + 0.25 * sin(TIME * (1.2 + seed.y * 2.0) + a * 5.0);
	vec3 at;
	if (near) {
		vec3 cam = INV_VIEW_MATRIX[3].xyz;
		vec2 p = from.xy + vec2(TIME * 0.16 + sin(TIME * 0.5 + a) * 0.5, TIME * mix(0.10, 0.28, seed.y)) - vec2(cam.x, -cam.z * 0.4);
		p = (fract(p / near_span) - 0.5) * near_span;
		vec2 rim = smoothstep(vec2(0.5), vec2(0.42), abs(p) / near_span);      // 循环接缝处淡掉，不会突然冒出来
		at = vec3(p, -from.z);
		shine *= rim.x * rim.y;
	} else {
		float roam = smoothstep(0.45, 1.0, fract(seed.z * 13.7 + seed.w));       // 一半绕着菇打转，一半越飘越远，飘满整间房
		float t = fract(TIME / (mix(life.x, life.y, seed.y) * (1.0 + roam)) + seed.x);
		vec2 reach = MODEL_MATRIX[0].xx * vec2(1.0, 0.0) + MODEL_MATRIX[1].yy * vec2(0.0, 1.0);    // 散开多远、升多高
		vec3 p = from;
		p.xz += vec2(cos(a), sin(a)) * (reach.x * mix(0.4, 1.0, seed.w) * mix(0.15, 1.0, t) + roam * roam_far * t);
		p.x += sin(TIME * 0.55 + a * 3.0) * 0.35 * t + 0.9 * t * t;
		p.z += cos(TIME * 0.43 + a * 7.0) * 0.35 * t;
		p.y += reach.y * pow(t, 0.85) * mix(0.55, 1.0, seed.y) + sin(TIME * 0.8 + a * 2.0) * 0.08;
		for (int i = 0; i < 8; i++) {
			vec2 off = p.xz - walkers[i].xy;
			float d = length(off);
			float k = step(0.01, walkers[i].z) * (1.0 - smoothstep(0.0, 1.5, d)) * (1.0 - smoothstep(1.2, 2.6, p.y));
			p.xz += off / max(d, 0.05) * k * push;
			p.y += k * push * 0.5;
		}
		at = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
		shine *= smoothstep(0.0, 0.1, t) * (1.0 - smoothstep(0.6, 1.0, t));
	}
	VERTEX = at + vec3(VERTEX.xy, 0.0) * size * (near ? 2.4 : 1.0) * mix(0.65, 1.25, seed.w) * step(0.01, COLOR.a);
	NORMAL = vec3(0.0, 0.0, 1.0);
	tint = vec4(COLOR.rgb, COLOR.a * shine);
}

void fragment() {
	vec2 cell = abs(floor(UV * 5.0) - 2.0);          // 5×5 像素：中心一点亮核，外面一圈淡光
	float far = cell.x + cell.y;
	float a = far < 0.5 ? 1.0 : far < 1.5 ? 0.5 : far < 2.5 ? 0.14 : 0.0;
	// 前景层是普通画布，超过 1 会被削成白色，所以不提亮
	ALBEDO = near ? tint.rgb * 1.3 : mix(tint.rgb, vec3(1.0), far < 0.5 ? 0.35 : 0.0) * gain;
	ALPHA = a * tint.a;
}
