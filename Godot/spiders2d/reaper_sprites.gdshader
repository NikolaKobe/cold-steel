// 葬刀蛛逐帧图：贴图里只有色号，颜色查色板。0 号是空的。二阶段镰刀渗毒：离两把刀身够近的点换查毒液色板，背上的刀不变
shader_type canvas_item;
uniform vec4 palette[40];
uniform vec4 venom[40];
uniform vec4 blades[2];                                // 每把：腕 xy、尖 zw，和 VERTEX 同一坐标
uniform float coat = 0.0;                              // 离刀身多近算刀，0 是没毒
varying vec2 at;

void vertex() {
	at = VERTEX;
}

float away(vec4 b) {
	vec2 way = b.zw - b.xy;
	float k = clamp(dot(at - b.xy, way) / max(dot(way, way), 0.01), 0.0, 1.0);
	return distance(at, b.xy + way * k);
}

void fragment() {
	int i = int(texture(TEXTURE, UV).r * 255.0 + 0.5);
	if (i == 0) {
		discard;
	}
	COLOR = vec4((min(away(blades[0]), away(blades[1])) < coat ? venom[i] : palette[i]).rgb, 1.0);
}
