// 水的序列帧（横排 frames 帧）。顶点色 r = 起始帧偏移，让八股水不同步。
shader_type spatial;
render_mode cull_disabled, shadows_disabled;

uniform sampler2D sheet : source_color, filter_nearest, repeat_disable;
uniform float frames = 8.0;
uniform float fps = 12.0;
uniform float glow = 0.06;        // 夜里仍能看清水
varying flat float shift;

void vertex() {
	shift = COLOR.r;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	float f = mod(floor(TIME * fps) + floor(shift * frames), frames);
	vec4 c = textureLod(sheet, vec2((clamp(UV.x, 0.001, 0.999) + f) / frames, UV.y), 0.0);
	if (c.a < 0.5) {
		discard;
	}
	ALBEDO = c.rgb * c.rgb * 0.5;  // 平方拉开明暗，白天不会糊成一片白
	EMISSION = c.rgb * glow;
	ROUGHNESS = 0.4;
}
