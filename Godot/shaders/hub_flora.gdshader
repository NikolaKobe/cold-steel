// P4 草花散布：图集像素面片，透明裁切；顶点色 r 为摆动权重（根部 0、顶部 1），随风轻摆。
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D atlas : source_color, filter_nearest_mipmap;
uniform float sway = 0.06;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.x += sin(TIME * 1.6 + w.x * 0.7 + w.z * 0.4) * sway * COLOR.r;
	NORMAL = vec3(0.0, 1.0, 0.0);  // 法线朝上：草叶和地面受光一致，背面不发黑
}

void fragment() {
	vec4 c = texture(atlas, UV);
	ALBEDO = c.rgb;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 0.9;
}
