// 洞窟地面：天然岩床、湿泥、苔藓、零星残留的神殿石板、水洼（镂空，露出下面的水）。做法同小镇的 ground.gdshader：边界按 32 纹素/米取整并加噪声。
// cells：每格一个像素，R 岩石、G 苔藓、B 石板残迹、A 变暗。ctrl：水洼，R 离岸距离 / 2，A 岸边潮湿
shader_type spatial;
uniform sampler2D cells : filter_linear, repeat_disable;
uniform sampler2D ctrl : filter_linear, repeat_disable;
uniform sampler2D cave_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cave_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D floor_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D floor_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 area;                 // 世界坐标：x0, z0, 宽, 深
uniform vec4 pool_area;
uniform float tile_span = 6.4;
uniform vec3 cave_tint : source_color = vec3(1.0);
uniform vec3 floor_tint : source_color = vec3(1.0);
uniform vec3 soil_tint : source_color = vec3(1.0);
uniform vec3 moss_tint : source_color = vec3(1.0);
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
	vec2 turned = mat2(vec2(0.83, 0.56), vec2(-0.56, 0.83)) * uv;
	float swap = smoothstep(0.42, 0.58, textureLod(noise, q * 0.017 + 0.6, 0.0).r);      // 两个方向的岩床混着铺，看不出重复
	vec3 g = mix(texture(cave_tex, uv).rgb, texture(cave_tex, turned * 0.8).rgb, swap) * cave_tint;
	vec3 n = mix(texture(cave_nrm, uv).rgb, texture(cave_nrm, turned * 0.8).rgb, swap);
	float slab = c.b + (big - 0.5) * 1.1 + fine * 0.35;
	if (slab > 0.5) {
		g = texture(floor_tex, uv).rgb * floor_tint;
		n = texture(floor_nrm, uv).rgb;
	} else {
		g *= 1.0 - 0.45 * smoothstep(0.42, 0.5, slab);            // 石板边上一道暗缝
	}
	float edge = big + 0.30 * smoothstep(0.05, 0.5, c.r) + fine * 0.16 + pool.a * 0.22;
	float bare = step(0.60, edge);
	if (bare > 0.5) {
		g = texture(soil_tex, uv * 1.37).rgb * soil_tint;
		n = texture(soil_nrm, uv * 1.37).rgb;
		g *= 1.0 - 0.35 * (1.0 - smoothstep(0.60, 0.63, edge));      // 石板比泥地高一点，边上压一道暗线
	}
	float green = c.g + fine * 0.5 + (big - 0.5) * 0.5;
	if (green > 0.42) {
		g = texture(moss_tex, uv * 1.6).rgb;
		g = mix(vec3(dot(g, vec3(0.3, 0.6, 0.1))), g, 0.42) * moss_tint;      // 小镇的草地压成洞里的苔色
		n = texture(moss_nrm, uv * 1.6).rgb;
		g *= 0.8 + 0.45 * smoothstep(0.42, 0.9, green);
	} else {
		g *= 1.0 - 0.4 * smoothstep(0.36, 0.42, green);          // 苔藓比石板厚，边上压一道暗线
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
