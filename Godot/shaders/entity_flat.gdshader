// 单屏房间里角色用的：没有灯光和景深，只管挨打闪白（大房间见 cavern/entities.gdshader）
shader_type canvas_item;
varying flat float flash;
#include "res://shaders/hit_flash.gdshaderinc"

void vertex() {
	vec4 tint = COLOR;
	flash = flash_of(tint.r);
	COLOR = tint;
}

void fragment() {
	COLOR.rgb = mix(COLOR.rgb, vec3(1.0), flash);
}
