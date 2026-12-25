// 立着的整张图摆件（石笋、茧、蘑菇……）：受场景灯光照，投影。glow 为自己发光的部分
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float glow = 0.0;
uniform vec3 glow_color : source_color = vec3(1.0);
uniform float sway = 0.0;
instance uniform float phase = 0.0;

void vertex() {
	VERTEX.x += sin(TIME * 1.3 + phase * 6.28) * sway * (1.0 - UV.y);
	// 面片是竖的，光照按朝上又朝镜头的方向算，头顶的光才照得亮
	NORMAL = normalize(vec3(0.0, 0.75, 0.66));
}

void fragment() {
	vec4 c = texture(tex, UV);
	ALBEDO = c.rgb * (1.0 - 0.6 * min(glow, 1.0));      // 自己发光的不再吃满灯光，免得过曝
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(tex, 0));
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 0.75, 0.66, 0.0)).xyz);
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
	float bright = max(c.r, max(c.g, c.b));
	EMISSION = c.rgb * glow_color * glow * smoothstep(0.35, 0.95, bright) * (0.88 + 0.12 * sin(TIME * 1.7 + phase * 6.28));
}
