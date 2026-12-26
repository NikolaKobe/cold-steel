// 画布上的角色跟着场景的镜头景深变虚。每次绘制的模糊半径藏在颜色的透明度里：
// a = 2 × (1 + 半径 × 8) + 真正的透明度；不超过 1 的就是普通绘制。GDScript 那头见 SpiderArt.pack_alpha()。
// 图集每格四周多取了 SOFT_PAD 像素给模糊留地方，超出本格的一律当透明，不会串到旁边的帧。

// 半径加 8：站在高物后面，按 cover_tex（只画了高物的那一层）挖掉被挡住的部分；加 16：只挖不虚，给没有贴图的色块用。

uniform sampler2D cover_tex : filter_linear, repeat_disable, hint_default_transparent;
const float SOFT_PAD = 6.0;
const int SOFT_TAPS = 28;

float soften_of(inout float alpha) {
	if (alpha < 1.5) {
		return -1.0;
	}
	float n = floor(alpha * 0.5);
	alpha -= n * 2.0;
	return (n - 1.0) / 8.0;
}

// 露在外面的比例；code 里去掉标记，只留半径
float uncovered(inout float code, vec2 screen_uv) {
	if (code < 7.99) {
		return 1.0;
	}
	code -= 8.0;
	return 1.0 - 0.94 * texture(cover_tex, screen_uv).a;
}

vec4 soften(sampler2D tex, vec2 uv, vec2 texel, vec4 region, float radius, bool premultiplied) {
	vec2 lo = region.xy + texel * SOFT_PAD;
	vec2 hi = region.xy + region.zw - texel * SOFT_PAD;
	vec4 sum = vec4(0.0);
	int taps = radius > 0.2 ? SOFT_TAPS : 1;
	for (int i = 0; i < taps; i++) {
		float a = float(i) * 2.39996323;
		vec2 at = uv + vec2(cos(a), sin(a)) * sqrt(float(i) / float(taps)) * radius * texel;
		vec4 c = textureLod(tex, clamp(at, lo + texel * 0.5, hi - texel * 0.5), 0.0);
		c *= step(lo.x, at.x) * step(lo.y, at.y) * step(at.x, hi.x) * step(at.y, hi.y);
		sum += premultiplied ? c : vec4(c.rgb * c.a, c.a);
	}
	return sum / float(taps);
}
