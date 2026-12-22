// 草坪：地面和草叶共用的配色与边界，两边算出来必须一致，草才会和地融成一片。
// 做法参考 3DPixelArt_Tutorial_Vegetation（MIT，Copyright (c) 2026 Eduardo Schildt）：草叶取地面色、整株按根部受光、风用滚动噪声。
uniform sampler2D mask : filter_linear, repeat_disable;
uniform vec4 area;                 // x0, z0, 宽, 深
uniform vec3 lawn_dark : source_color = vec3(0.135, 0.215, 0.092);
uniform vec3 lawn_light : source_color = vec3(0.245, 0.34, 0.145);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float edge_noise(vec2 q) { return noise(q * 3.1) * 0.6 + noise(q * 9.0) * 0.4 - 0.5; }
vec3 mask_at(vec2 q) { return textureLod(mask, (q - area.xy) / area.zw, 0.0).rgb; }

// 大片深浅分 5 档，档与档之间用细噪声打散
vec3 lawn_color(vec2 q) {
	float v = noise(q * 0.17) * 0.6 + noise(q * 0.55 + 7.3) * 0.4 + (hash(floor(q * 4.0)) - 0.5) * 0.14;
	return mix(lawn_dark, lawn_light, floor(clamp((v - 0.2) / 0.6, 0.0, 0.999) * 5.0) / 4.0);
}
