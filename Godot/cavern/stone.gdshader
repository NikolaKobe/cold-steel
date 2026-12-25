// 门柱等石构件：按世界坐标铺岩壁贴图
shader_type spatial;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
varying vec3 pos;
varying vec3 nor;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	nor = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 w = abs(nor);
	vec2 uv = w.y > 0.6 ? pos.xz : (w.x > w.z ? vec2(pos.z, -pos.y) : vec2(pos.x, -pos.y));
	ALBEDO = texture(tex, uv * 0.22).rgb * tint * (0.7 + 0.12 * pos.y);
	NORMAL_MAP = texture(nrm, uv * 0.22).rgb;
	ROUGHNESS = 0.88;
	SPECULAR = 0.3;
}
