// 洞窟地面：石板、湿泥、水洼（镂空，露出下面的水）。做法同小镇的 ground.gdshader：边界按 32 纹素/米取整并加噪声。
// cells：每格一个像素，R 岩石、A 变暗。ctrl：水洼，R 离岸距离 / 2，A 岸边潮湿
shader_type spatial;
uniform sampler2D cells : filter_linear, repeat_disable;
uniform sampler2D ctrl : filter_linear, repeat_disable;
uniform sampler2D floor_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D floor_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 area;                 // 世界坐标：x0, z0, 宽, 深
uniform vec4 pool_area;
uniform float tile_span = 6.4;
uniform vec3 floor_tint : source_color = vec3(1.0);
uniform vec3 soil_tint : source_color = vec3(1.0);
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 q = (floor(wp.xz * 32.0) + 0.5) / 32.0;
	vec4 pool = textureLod(ctrl, (q - pool_area.xy) / pool_area.zw, 0.0);
	if (pool.r > 0.02) {
		discard;
	}
	vec4 c = textureLod(cells, (q - area.xy) / area.zw, 0.0);
	float fine = textureLod(noise, q * 0.31, 0.0).b - 0.5;
	float big = textureLod(noise, q * 0.043 + 0.37, 0.0).r;
	vec2 uv = wp.xz / tile_span;
	vec3 g = texture(floor_tex, uv).rgb * floor_tint;
	vec3 n = texture(floor_nrm, uv).rgb;
	float edge = big + 0.30 * smoothstep(0.05, 0.5, c.r) + fine * 0.16 + pool.a * 0.22;
	float bare = step(0.60, edge);
	if (bare > 0.5) {
		g = texture(soil_tex, uv * 1.37).rgb * soil_tint;
		n = texture(soil_nrm, uv * 1.37).rgb;
		g *= 1.0 - 0.35 * (1.0 - smoothstep(0.60, 0.63, edge));      // 石板比泥地高一点，边上压一道暗线
	}
	g *= mix(0.78, 1.16, smoothstep(0.3, 0.7, textureLod(noise, q * 0.021, 0.0).g));
	g *= 1.0 - 0.45 * smoothstep(0.02, 0.5, c.r);                     // 崖脚压暗
	g *= 1.0 - 0.42 * pool.a;
	float lit = 1.0 - c.a;
	ALBEDO = g * lit * lit;
	NORMAL_MAP = n;
	ROUGHNESS = mix(0.88, 0.38, pool.a);
	SPECULAR = 0.3;
}
