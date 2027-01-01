shader_type canvas_item;
// 复古显像管滤镜（轻度）：像素洇光、扫描线、淡荧光栅格、玻璃光晕、暗角。没有屏幕弯曲，点击位置不受影响。
// 由 crt_filter.gd 挂在最上层，读整张画面（含界面）。

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float spread = 0.4;            // 电子束洇开：亮像素有多少光渗到左右更暗的邻居上（0 = 互不影响）
uniform float spread_px = 1.5;         // 洇开的宽度（1080p 下的像素数，高分屏按比例放大）
uniform float halation = 0.2;          // 玻璃散射：亮处周围那圈大范围光晕的强度
uniform vec3 halation_tint = vec3(1.12, 0.97, 0.88);   // 光晕略偏暖，红光在玻璃里散得最远
uniform float line_count = 300.0;      // 整屏大约多少条扫描线；实际周期取整到像素，粗细才均匀、不出摩尔纹
uniform float line_strength = 0.32;    // 扫描线暗处压暗多少
uniform float line_bright_keep = 0.55; // 越亮的地方扫描线越淡：显像管的亮点更宽，会盖住线间的黑缝
uniform float line_refill = 0.8;       // 扫描线压暗的亮度补回多少：真显像管的黑缝本来就会让画面变暗
uniform float crt_gamma = 2.3;         // 明暗曲线：标准显像管 2.4、普通屏幕约 2.2；取中间，用足 2.4 时暗房间会暗两成
uniform float saturation = 1.09;       // 家用电视出厂偏艳；1 = 原色
uniform vec3 white_tint = vec3(0.965, 1.0, 1.045);     // 白色略偏冷（家用电视常在 9300K 上下，这里只取一点）；全 1 = 原色
uniform float red_push = 0.08;         // 红色加强，抵消偏冷的白；0 = 原色
uniform float mask_strength = 0.045;   // 红绿蓝竖向栅格的深浅
uniform float vignette = 0.0;          // 暗角，由 crt_filter.gd 给：场景自带暗角时为 0

const vec3 LUMA = vec3(0.299, 0.587, 0.114);

// 光要按实际强度相加，亮像素才压得过暗邻居；平方 / 开方近似屏幕编码和光强的换算
vec3 radiance(sampler2D tex, vec2 uv, float lod) {
	vec3 c = textureLod(tex, uv, lod).rgb;
	return c * c;
}

void fragment() {
	float height = 1.0 / SCREEN_PIXEL_SIZE.y;
	float unit = max(1.0, height / 1080.0);

	// 电子束的光点比像素格宽，横向盖到左右各三个邻居
	vec3 sharp = radiance(screen_tex, SCREEN_UV, 0.0);
	vec3 beam = sharp;
	float total = 1.0;
	for (int i = 1; i <= 3; i++) {
		float w = exp(-0.5 * float(i * i) / (spread_px * spread_px));
		vec2 off = vec2(float(i) * unit * SCREEN_PIXEL_SIZE.x, 0.0);
		beam += (radiance(screen_tex, SCREEN_UV + off, 0.0) + radiance(screen_tex, SCREEN_UV - off, 0.0)) * w;
		total += 2.0 * w;
	}
	// 只往暗处加光，亮处不扣：取平均的话灯火、刀光会变暗，看着是糊而不是发光
	vec3 col = sqrt(sharp + max(beam / total - sharp, 0.0) * spread);

	// 扫描线：周期内余弦的平均值是 0，平均变暗量就是 s / 2，按 line_refill 补回一部分
	float period = max(2.0, round(height / line_count));
	float s = line_strength * (1.0 - line_bright_keep * clamp(dot(col, LUMA), 0.0, 1.0));
	float wave = cos(TAU * mod(floor(FRAGCOORD.y), period) / period);
	col *= (1.0 - s * (0.5 - 0.5 * wave)) / (1.0 - s * 0.5 * line_refill);

	// 荧光栅格：每三列一组，各自偏红、绿、蓝；三列平均仍是原色。高分屏按倍数加宽，否则细得看不见
	float stripe = mod(floor(FRAGCOORD.x / max(1.0, round(height / 1080.0))), 3.0);
	vec3 tint = vec3(1.0 - mask_strength);
	tint[int(stripe)] = 1.0 + 2.0 * mask_strength;
	col *= tint;

	// 玻璃光晕：发光之后才散开，所以叠在扫描线之上，会填进亮处附近的黑缝。屏幕纹理的缩小级就是现成的大范围模糊
	float lod = log2(unit);
	vec3 wide = radiance(screen_tex, SCREEN_UV, 5.0 + lod);
	vec3 halo = radiance(screen_tex, SCREEN_UV, 2.0 + lod) * 0.45 + radiance(screen_tex, SCREEN_UV, 3.5 + lod) * 0.35 + wide * 0.2;
	float glow = halation * smoothstep(0.01, 0.15, dot(halo, LUMA));       // 越亮的地方散得越多，暗处的纹理不被冲淡
	glow *= 1.0 - 0.7 * smoothstep(0.15, 0.5, dot(wide, LUMA));            // 大片白色（喷泉、白墙）里少散一些，免得层次被冲淡
	col *= col;
	col = sqrt(col + max(halo * halation_tint - col, 0.0) * glow);

	col = pow(col, vec3(crt_gamma / 2.2));

	// 家用电视色彩：先提饱和，再偏冷，最后只加强本来就偏红的颜色，灰白不会发红
	col = max(mix(vec3(dot(col, LUMA)), col, saturation), 0.0) * white_tint;
	col.r += max(col.r - max(col.g, col.b), 0.0) * red_push;

	vec2 v = SCREEN_UV - 0.5;
	col *= 1.0 - vignette * smoothstep(0.35, 1.0, dot(v, v) * 2.0);
	COLOR = vec4(col, 1.0);
}
