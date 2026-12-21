shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

// 武器的墨线外壳：剑、盾挡在身体前面时也有轮廓。
uniform float width = 0.045;
uniform vec3 ink : source_color = vec3(0.055, 0.060, 0.098);

void vertex() {
	VERTEX += NORMAL * width;
}

void fragment() {
	ALBEDO = ink;
}
