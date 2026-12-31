// 角色和特效画在画布上：大小由 battlefield.gd 按脚底的远近整体缩放，这里只染上附近的灯光
shader_type canvas_item;
uniform float depth = 2.0;                  // 灯光照出的范围在画面上是扁的
uniform vec3 ambient = vec3(0.9);
uniform vec4 lights[24];                    // xy 画布坐标，z 半径，w 强度
uniform vec4 light_colors[24];
uniform int light_count = 0;
varying vec2 spot;
varying flat float soft;
varying vec4 tint;
varying flat float flash;
#include "res://shaders/sprite_soften.gdshaderinc"
#include "res://shaders/hit_flash.gdshaderinc"

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	tint = COLOR;
	flash = flash_of(tint.r);
	soft = soften_of(tint.a);                 // 蜘蛛按远近变虚，别的角色是 -1，照常画
	COLOR = tint;
}

void fragment() {
	if (soft >= 0.0) {
		float r = soft;
		float seen = uncovered(r, SCREEN_UV);
		if (r < 7.99) {
			vec4 c = soften(TEXTURE, UV, TEXTURE_PIXEL_SIZE, REGION_RECT, r, false);
			COLOR = vec4(c.rgb / max(c.a, 0.001), c.a) * tint;
		}
		COLOR.a *= seen;
	}
	vec3 lit = ambient;
	for (int i = 0; i < light_count; i++) {
		float d = length((spot - lights[i].xy) * vec2(1.0, depth)) / lights[i].z;
		float k = clamp(1.0 - d, 0.0, 1.0);
		lit += light_colors[i].rgb * lights[i].w * k * k;
	}
	COLOR.rgb *= min(lit, vec3(1.35));
	COLOR.rgb = mix(COLOR.rgb, vec3(1.0), flash);   // 闪白不受灯光影响，暗处一样亮
}
