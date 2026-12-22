// 河水：一个片元着色器算完水色、河床折射、焦散、沿河流动、天空倒影、波光和岸线白边（做法见 2D高性能水面制作方法总结.md）。
// 网格 UV = 沿河坐标（s 顺流米数，l 横向米数），UV2.x = 流速档位，TANGENT = 流向。所有图案按 32 纹素/米取整，和像素主角同一网格。
// pool = true：喷泉池这类静水，没有沿河坐标，只有波纹、焦散和波光。
shader_type spatial;
render_mode specular_schlick_ggx, depth_draw_always;    // 读屏幕做倒影，所以排在不透明物体之后画，但仍写深度（景深要用）

uniform sampler2D ctrl : filter_linear, repeat_disable;             // R 岸距 / 2 米，G 水深，B 流动强度
uniform sampler2D noise : filter_linear, repeat_enable;             // R、G 波纹，B 云
uniform sampler2D bed : source_color, filter_nearest, repeat_enable;
uniform vec4 area;                                                  // x0, z0, 宽, 深
uniform vec2 speed = vec2(0.055, 1.55);                             // 最慢一档（米/秒）、相邻档倍率
uniform vec3 deep : source_color = vec3(0.07, 0.25, 0.33);
uniform vec3 shallow : source_color = vec3(0.42, 0.72, 0.68);
uniform vec3 sky : source_color = vec3(0.55, 0.78, 0.92);
uniform vec3 glint : source_color = vec3(0.92, 1.0, 1.0);
uniform float sky_mix = 0.3;
uniform float caustic = 0.55;
uniform float glow = 0.0;                                           // 波光和白边的自发光：夜里仍看得见
uniform float still_depth = 0.45;
uniform vec3 pool_shape = vec3(0.0);                                // 池心 x、z 和半径
uniform bool pool = false;
uniform sampler2D screen : hint_screen_texture, filter_nearest, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform float mirror = 0.4;                                         // 岸上景物倒影的强度
uniform vec4 lamps[32];                                             // 靠河的灯：世界坐标 + 亮度
uniform int lamp_count = 0;
uniform vec3 fire : source_color = vec3(1.0, 0.66, 0.28);
uniform float fps = 12.0;                                           // 水按 12 帧跳动，和其他序列帧一致

const float TX = 32.0;
varying vec3 wp;
varying vec2 dir;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	dir = TANGENT.xz;
}

vec2 hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

// 离最近两个特征点一样远的地方形成网线，点缓慢游动
float web(vec2 p, float t) {
	vec2 c = floor(p), f = fract(p);
	float a = 8.0, b = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = 0.5 + 0.42 * sin(t + 6.2831 * hash2(c + g)) - f + g;
			float d = length(o);
			b = d < a ? a : min(b, d);
			a = min(a, d);
		}
	}
	return b - a;
}

// 一档流速内整体平移，花纹永不变形；返回 xy = 倾斜，z = 顺流的亮丝
vec3 flowing(vec2 sl, float k, float t) {
	vec2 p = vec2(sl.x - speed.x * pow(speed.y, k) * t + k * 7.3, sl.y);
	vec2 a = texture(noise, p * vec2(0.11, 0.21)).rg + texture(noise, p * vec2(0.27, 0.43) + 0.37).gr - 1.0;
	float streak = texture(noise, p * vec2(0.045, 0.36) + 0.71).r * 0.6 + texture(noise, p * vec2(0.09, 0.62)).g * 0.4;
	return vec3(a, streak);
}

// 从水面沿反射方向在屏幕里找岸上的景物；返回颜色和可信度
vec4 trace(vec3 from, vec3 r, mat4 vp, mat4 inv_p) {
	float t = 0.12, last = 0.0;
	for (int i = 0; i < 26; i++) {
		vec4 c = vp * vec4(from + r * t, 1.0);
		vec2 uv = c.xy / c.w * 0.5 + 0.5;
		if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
			break;
		}
		vec4 v = inv_p * vec4(c.xy / c.w, textureLod(depth_tex, uv, 0.0).r, 1.0);
		float gap = c.w + v.z / v.w;                                 // > 0：射线已经到了画面景物的后面
		if (gap > 0.0 && gap < 0.35 + (t - last) * 1.2) {
			vec2 e = min(uv, 1.0 - uv);
			return vec4(min(textureLod(screen, uv, 0.0).rgb, vec3(4.0)), smoothstep(0.0, 0.06, min(e.x, e.y)) * (1.0 - smoothstep(6.0, 13.0, t)));
		}
		last = t;
		t *= 1.19;
	}
	return vec4(0.0);
}

// 灯火粼粼：灯在水里的倒影点朝镜头方向拉长，用横向碎波把它切成一片片明灭的金光
float shimmer(vec2 q, vec3 cam, float t, vec2 tilt) {
	float dash = texture(noise, q * vec2(0.34, 1.5) + t * vec2(0.021, 0.05)).r * 0.55 + texture(noise, q * vec2(0.52, 2.1) - t * vec2(0.034, 0.041)).g * 0.45;
	float sum = 0.0;
	for (int i = 0; i < lamp_count; i++) {
		vec3 l = lamps[i].xyz;
		float hl = l.y - wp.y, hc = cam.y - wp.y;
		vec2 p = mix(l.xz, cam.xz, hl / (hl + hc));
		vec2 ax = normalize(cam.xz - l.xz);
		vec2 d = q - p;
		float al = dot(d, ax), la = dot(d, vec2(-ax.y, ax.x)) + tilt.x * 0.35;
		float wide = 0.22 + 0.08 * lamps[i].w + 0.07 * abs(al);
		float flick = 0.86 + 0.14 * sin(t * 7.0 + float(i) * 2.4) * sin(t * 4.3 + float(i));
		sum += exp(-la * la / (wide * wide) - al * al / 7.0) * lamps[i].w * flick;
	}
	sum = min(sum, 1.2);
	return step(0.66 - sum * 0.30, dash) * smoothstep(0.05, 0.3, sum) * (0.5 + 0.5 * sum) + 0.10 * sum;
}

void fragment() {
	float t = floor(TIME * fps) / fps;
	vec2 q = (floor(wp.xz * TX) + 0.5) / TX;
	vec2 dq = q - wp.xz;
	vec3 c = vec3(1.0, still_depth, 0.0);
	vec3 w;
	if (pool) {
		c.r = clamp((pool_shape.z - length(q - pool_shape.xy)) * 0.5, 0.0, 1.0);
		w = vec3(texture(noise, q * 0.23 + vec2(t * 0.021, t * 0.013)).rg + texture(noise, q * 0.41 - vec2(t * 0.017, t * 0.029)).gr - 1.0, 0.0);
	} else {
		c = texture(ctrl, (q - area.xy) / area.zw).rgb;
		vec2 sl = UV + vec2(dot(dq, dir), dot(dq, vec2(-dir.y, dir.x)));      // 沿河坐标也对齐到同一像素网格
		float k = floor(UV2.x);
		w = mix(flowing(sl, k, t), flowing(sl, k + 1.0, t), smoothstep(0.15, 0.85, UV2.x - k));     // 相邻两档交叉淡化
	}
	float edge = c.r * 2.0, depth = c.g;

	// 水下：按水面倾斜把河床采样点推开几个像素，再加焦散；越深越看不清
	vec2 uq = (floor((q + w.xy * 0.22) * TX) + 0.5) / TX;
	vec3 under = texture(bed, uq / 8.0).rgb * shallow;
	float net = web(uq * 1.05 + w.xy * 0.35, t * 0.9);
	under *= 1.0 + caustic * (1.0 - depth * 0.75) * (1.3 * step(net, 0.06) + 0.6 * step(net, 0.15) - 0.15);
	vec3 col = mix(under, deep, floor(depth * 0.86 * 12.0 + 0.5) / 12.0);

	// 天空倒影：云随波纹晃动，水越深越明显
	float cloud = texture(noise, q * vec2(0.035, 0.06) + w.xy * 0.03 + t * vec2(0.0022, 0.0008)).b;
	cloud = floor(smoothstep(0.38, 0.72, cloud) * 4.0) / 4.0;
	col = mix(col, sky, sky_mix * (0.25 + 0.75 * cloud) * (0.3 + 0.7 * depth));

	// 沿河流动的水纹：暗谷、亮丝各一档
	float st = w.z;
	col *= 1.0 - 0.16 * c.b * step(st, 0.41);
	col = mix(col, sky, c.b * (0.16 * step(0.56, st) + 0.26 * step(0.635, st)));

	// 波光：三层波纹互相滑动，只留最高的一小段
	float h = texture(noise, q * vec2(0.16, 0.42) + t * vec2(0.019, 0.011)).r + texture(noise, q * vec2(0.21, 0.55) - t * vec2(0.023, -0.009)).g
		+ texture(noise, q * vec2(0.12, 0.37) + t * vec2(-0.008, 0.021) + 0.5).r;
	float spark = step(2.13, h) * step(0.35, edge);

	// 岸线白边：贴岸一圈实线，外面一圈随波断续
	float wob = (w.x + w.y) * 0.10;
	float foam = step(edge + wob * 0.6, 0.2);
	float ring = 0.48 + 0.05 * sin(t * 1.3 + w.x * 5.0);
	foam = max(foam, 0.5 * step(abs(edge + wob - ring), 0.03) * step(0.5, texture(noise, q * 0.31 + t * 0.012).g));

	vec3 bright = glint * max(spark * 0.85, foam * 0.75);
	ALBEDO = mix(col, glint, max(spark * 0.85, foam * 0.75));
	EMISSION = bright * glow;

	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 ray = normalize(vec3(q.x, wp.y, q.y) - cam);
	vec3 nr = normalize(vec3(w.x * 0.05, 1.0, w.y * 0.06));
	vec4 hit = trace(vec3(q.x, wp.y, q.y), reflect(ray, nr), PROJECTION_MATRIX * VIEW_MATRIX, INV_PROJECTION_MATRIX);
	float m = hit.a * mirror * (1.0 - foam);
	ALBEDO *= 1.0 - m;
	EMISSION += hit.rgb * m;
	if (lamp_count > 0) {
		EMISSION += fire * shimmer(q, cam, t, w.xy) * 1.5 * step(0.15, edge);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(w.x * 0.22, 1.0, w.y * 0.22, 0.0)).xyz);
	ROUGHNESS = 0.32;
	SPECULAR = 0.45;
}
