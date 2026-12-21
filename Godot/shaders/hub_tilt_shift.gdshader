shader_type canvas_item;
// HD-2D 移轴景深（Compatibility 渲染器没有相机景深，在屏幕空间按纵向位置模糊）。
// 画面中间一条水平带清晰，向上、向下逐渐变糊；再叠暗角。
// 参数来自 res://data/hub_city.json 的 post，由 hub_city.gd 写入。

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform float focus_center = 0.55;   // 清晰带中心（0 = 屏幕顶，1 = 屏幕底）
uniform float focus_half = 0.16;     // 清晰带半宽
uniform float ramp = 0.28;           // 从清晰到最糊的过渡距离
uniform float max_radius_px = 5.0;   // 最糊处的模糊半径（像素）
uniform float top_scale = 1.0;       // 上方（远景）模糊倍率
uniform float bottom_scale = 1.4;    // 下方（近景前景石栏）模糊倍率
uniform float vignette = 0.35;       // 暗角强度
uniform float vignette_start = 0.23; // 暗角从哪里开始（0 = 屏幕中心，1 = 四角），越小越柔、范围越大
uniform float chroma_px = 0.0;       // 边缘色散：四角处红蓝通道错开的像素数，中心为 0
uniform float grain = 0.0;           // 胶片颗粒强度（主要落在中间调）

const int TAPS = 16;
const float GOLDEN = 2.39996323;

void fragment() {
	float dy = SCREEN_UV.y - focus_center;
	float t = smoothstep(focus_half, focus_half + ramp, abs(dy));
	float r = max_radius_px * t * (dy < 0.0 ? top_scale : bottom_scale);
	vec3 col = texture(screen_tex, SCREEN_UV).rgb;
	vec2 v = SCREEN_UV - 0.5;
	float d2 = dot(v, v) * 2.0;  // 0 = 中心，1 = 四角
	if (chroma_px > 0.0 && r <= 0.3) {
		vec2 off = v * 2.0 * d2 * chroma_px * SCREEN_PIXEL_SIZE;
		col.r = texture(screen_tex, SCREEN_UV + off).r;
		col.b = texture(screen_tex, SCREEN_UV - off).b;
	}
	if (r > 0.3) {
		// 黄金角螺旋采样的圆盘模糊，权重均匀
		vec3 acc = col;
		for (int i = 1; i < TAPS; i++) {
			float fi = float(i);
			float rr = sqrt(fi / float(TAPS)) * r;
			float a = fi * GOLDEN;
			acc += texture(screen_tex, SCREEN_UV + vec2(cos(a), sin(a)) * rr * SCREEN_PIXEL_SIZE).rgb;
		}
		col = acc / float(TAPS);
	}
	col *= 1.0 - vignette * smoothstep(vignette_start, 1.0, d2);
	if (grain > 0.0) {
		vec2 g = floor(FRAGCOORD.xy) + fract(TIME * 7.13) * 431.0;
		float n = fract(sin(dot(g, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
		float lum = dot(col, vec3(0.299, 0.587, 0.114));
		col += n * grain * 4.0 * lum * (1.0 - lum);
	}
	COLOR = vec4(col, 1.0);
}
