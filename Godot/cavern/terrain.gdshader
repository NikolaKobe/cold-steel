// 洞窟地面和岩壁：一张平面网格，按格子图把岩石顶起来。
// cells：每格一个像素。R 岩石（1）/ 地面（0），G 岩石高度 / 4，B 水洼，A 变暗（远离房间的岩顶、门外的通道）
shader_type spatial;
uniform sampler2D cells : filter_linear, repeat_disable;
uniform sampler2D floor_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D floor_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 area;                 // 格子图覆盖的范围：左、上、宽、高（格）
uniform float stretch = 1.3;       // 地面纵向拉伸：1 / sin(镜头俯角)
uniform float tile_span = 6.0;     // 一张贴图铺几格
uniform sampler2D soil_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 soil_tint : source_color = vec3(1.0);
uniform vec3 floor_tint : source_color = vec3(1.0);
uniform vec3 wall_tint : source_color = vec3(1.0);
uniform vec3 water : source_color = vec3(0.03, 0.16, 0.22);

varying vec2 at;                   // 格坐标
varying vec3 wnormal;
varying float rock;

vec4 cell(vec2 p) {
	vec2 wobble = (textureLod(noise, p * 0.085, 0.0).rg - 0.5) * 0.55;
	return textureLod(cells, (p + wobble - area.xy) / area.zw, 0.0);
}

float height(vec2 p, out float r) {
	vec4 c = cell(p);
	r = smoothstep(0.36, 0.62, c.r);
	float bump = textureLod(noise, p * 0.16, 0.0).b;
	float g = textureLod(noise, p * 0.05, 0.0).r;
	return r * c.g * 4.0 * (0.72 + 0.5 * bump) - smoothstep(0.35, 0.8, c.b) * 0.12 + (1.0 - r) * (g - 0.5) * 0.10;
}

void vertex() {
	at = vec2(VERTEX.x, VERTEX.z / stretch);
	float r;
	VERTEX.y = height(at, r);
	rock = r;
	float a, e = 0.16;
	float dx = height(at + vec2(e, 0.0), a) - height(at - vec2(e, 0.0), a);
	float dz = height(at + vec2(0.0, e), a) - height(at - vec2(0.0, e), a);
	NORMAL = normalize(vec3(-dx / (2.0 * e), 1.0, -dz / (2.0 * e * stretch)));
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, 1.0);
	wnormal = NORMAL;
}

void fragment() {
	vec4 c = cell(at);
	vec3 p = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 w = pow(abs(normalize(wnormal)), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec2 up = at / tile_span;
	vec2 front = vec2(p.x, -p.y * 0.8) / tile_span;
	vec2 flank = vec2(at.y, -p.y * 0.8) / tile_span;
	vec3 ground = texture(floor_tex, up).rgb * floor_tint;
	vec3 ground_n = texture(floor_nrm, up).rgb;
	// 大块明暗：同一张石板铺满大房间时不显得重复
	float patch_n = texture(noise, at * 0.021).g;
	ground *= 0.75 + 0.5 * smoothstep(0.3, 0.7, patch_n);
	// 石板之间露出泥地：靠墙多，房间中间也有几片
	float dirt = smoothstep(0.60, 0.74, texture(noise, at * 0.047 + 0.37).r + 0.32 * smoothstep(0.02, 0.4, c.r) + 0.10 * (texture(noise, at * 0.4).b - 0.5));
	vec3 soil = texture(soil_tex, at * 0.21).rgb * soil_tint * (0.7 + 0.6 * texture(noise, at * 0.11).b);
	float slab = max(ground.r, max(ground.g, ground.b));
	dirt *= 1.0 - 0.65 * smoothstep(0.10, 0.26, slab) * (1.0 - smoothstep(0.9, 1.0, dirt));
	ground = mix(ground, soil, dirt);
	ground_n = mix(ground_n, vec3(0.5, 0.5, 1.0), dirt * 0.7);
	vec3 stone = (texture(wall_tex, front).rgb * w.z + texture(wall_tex, flank).rgb * w.x + texture(wall_tex, up * 1.3).rgb * w.y) * wall_tint;
	vec3 stone_n = texture(wall_nrm, front).rgb * w.z + texture(wall_nrm, flank).rgb * w.x + texture(wall_nrm, up * 1.3).rgb * w.y;
	float r = smoothstep(0.25, 0.6, rock);
	vec3 col = mix(ground, stone, r);
	// 墙脚压暗，岩壁越高越亮一点，轮廓才分得开
	col *= mix(1.0 - 0.45 * smoothstep(0.02, 0.42, c.r), 0.75 + 0.18 * clamp(p.y, 0.0, 3.0), r);
	NORMAL_MAP = mix(ground_n, stone_n, r);
	NORMAL_MAP_DEPTH = 1.1;
	ROUGHNESS = mix(0.72, 0.9, r);
	SPECULAR = 0.35;
	float wet = smoothstep(0.42, 0.58, c.b) * (1.0 - r);
	if (wet > 0.0) {
		vec2 flow = vec2(TIME * 0.012, TIME * 0.009);
		float ripple = texture(noise, at * 0.23 + flow).b - texture(noise, at * 0.19 - flow * 1.3).b;
		float glint = smoothstep(0.012, 0.0, abs(ripple - 0.06)) * smoothstep(0.55, 0.75, texture(noise, at * 0.13 - flow).g);
		float shore = smoothstep(0.42, 0.5, c.b) * (1.0 - smoothstep(0.5, 0.6, c.b));
		float deep = smoothstep(0.5, 0.95, c.b);
		col = mix(col, col * mix(0.5, 0.18, deep) + water * mix(0.4, 0.8, deep), wet);
		EMISSION = (water * 0.12 + vec3(0.25, 0.5, 0.58) * (glint * 0.16 + shore * 0.05)) * wet;
		NORMAL_MAP = mix(NORMAL_MAP, vec3(0.5 + ripple * 0.25, 0.5 + ripple * 0.18, 1.0), wet);
		ROUGHNESS = mix(ROUGHNESS, 0.10, wet);
		SPECULAR = 0.6;
	}
	float lit = 1.0 - c.a;
	ALBEDO = col * lit * lit;
	EMISSION *= lit;
}
