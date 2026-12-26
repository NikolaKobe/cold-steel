// 战斗特效：图集是预乘透明的，跟着场景景深变虚
shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;
#include "res://shaders/sprite_soften.gdshaderinc"
varying flat float soft;
varying vec4 tint;

void vertex() {
	tint = COLOR;
	soft = soften_of(tint.a);
	COLOR = tint;
}

void fragment() {
	if (soft >= 0.0) {
		float r = soft;
		float seen = uncovered(r, SCREEN_UV);
		COLOR = soften(TEXTURE, UV, TEXTURE_PIXEL_SIZE, REGION_RECT, r, true) * tint * seen;
	}
}
