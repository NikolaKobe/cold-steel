// 召来的 Boss 虚影：形状照搬骨架部件，颜色按原图明暗分六档换成魂光，再掺回几成原色，还认得出是哪只。
// 身体那层从头往后碎成一粒一粒，越远越稀越小；核心那层只在现形和散去时整个碎。整只透不透明在贴图时定，这里每个点仍是非实心即空
shader_type canvas_item;
uniform vec3 soul : source_color = vec3(0.7, 0.3, 0.3);
uniform float light = 1.0;                  // 原画偏暗的提亮几倍
uniform vec2 heart;                         // 头在画布的哪个点
uniform float near = 0.0;                   // 离头这么远（点）开始碎，到 far 碎光；far 是 0 就不按远近碎
uniform float far = 0.0;
uniform vec2 flow;                          // 碎粒流走了多少（点）
uniform float gone = 0.0;                   // 整层已经散掉几成
varying vec4 tint;
const float GRAIN = 4.0;                    // 一粒最大几点

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (c.a * tint.a < 0.5) {
		discard;
	}
	float left = 1.0 - gone;
	if (far > 0.0) {
		left *= 1.0 - smoothstep(near, far, length((FRAGCOORD.xy - heart) * vec2(1.0, 1.3)));
	}
	if (left < 0.999) {
		vec2 at = FRAGCOORD.xy - flow;
		vec2 off = abs(mod(at, GRAIN) - GRAIN * 0.5);
		if (hash(floor(at / GRAIN)) >= left || max(off.x, off.y) > mix(0.8, GRAIN * 0.5, sqrt(left))) {
			discard;
		}
	}
	c.rgb *= light;
	float bright = floor(clamp(dot(c.rgb, vec3(0.40, 0.45, 0.15)) * 1.7, 0.0, 1.0) * 5.0) / 5.0;
	vec3 ghost = bright < 0.6 ? mix(soul * 0.16, soul * 0.85, bright / 0.6) : mix(soul * 0.85, vec3(1.0), (bright - 0.6) * 2.0);
	COLOR = vec4(mix(c.rgb * 1.3, ghost, 0.62), 1.0);
}
