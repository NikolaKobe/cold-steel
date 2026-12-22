// 火盆火焰：横排 12 帧，自发光（超过 1 的亮度交给辉光）。phase 让每个火盆不同步。
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform sampler2D sheet : source_color, filter_nearest, repeat_disable;
uniform float frames = 12.0;
uniform float fps = 12.0;
uniform float energy = 1.6;
instance uniform float phase = 0.0;

void fragment() {
	float f = mod(floor(TIME * fps) + floor(phase * frames), frames);
	vec4 c = textureLod(sheet, vec2((clamp(UV.x, 0.001, 0.999) + f) / frames, UV.y), 0.0);
	if (c.a < 0.5) {
		discard;
	}
	ALBEDO = c.rgb * energy;
}
