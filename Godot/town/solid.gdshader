// 房屋与部件：贴图 × 配色 + 法线。挡住主角时由 occlusion_fade.gd 整栋换成半透明版本。
shader_type spatial;
render_mode cull_disabled;   // 模型部分面朝向反了，正式入库前统一朝外后再恢复剔除
#include "res://town/ghost.gdshaderinc"
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint = vec3(1.0);        // 线性空间
uniform vec3 emit = vec3(0.0);
uniform float glass = 0.0;            // 窗玻璃反光强度；0 = 不是玻璃
uniform vec3 glass_sky : source_color = vec3(0.5, 0.7, 0.85);
uniform vec3 glass_hi : source_color = vec3(1.0);

// 玻璃：上亮下暗的天色 + 两道斜光条。光条随镜头横移滑动，看起来是反射而不是画上去的
vec3 pane(vec3 p, vec3 n, vec3 cam, out float hi) {
	vec2 h = normalize(vec2(n.z, -n.x) + 1e-5);
	float u = floor(dot(p.xz, h) * 32.0) / 32.0, v = floor(p.y * 32.0) / 32.0;
	float s = fract((u + v * 0.75 - dot(cam.xz, h) * 0.55) / 1.15);
	hi = step(s, 0.2) + 0.7 * step(abs(s - 0.31), 0.04);
	float cloud = 0.5 + 0.5 * sin(u * 2.1 + v * 3.4 + cam.x * 0.4 + sin(v * 5.0 + u) * 0.8);
	return glass_sky * (0.35 + 0.4 * floor(cloud * 3.0) / 3.0);
}

void fragment() {
	ALBEDO = mix(texture(tex, UV).rgb, textureLod(tex, UV, 9.0).rgb, GHOST_FLAT) * tint;
	NORMAL_MAP = texture(nrm, UV).rgb;
	NORMAL_MAP_DEPTH = 1.0 - GHOST_FLAT;
	EMISSION = emit;
	ROUGHNESS = 0.9;
	SPECULAR = 0.3;
	if (glass > 0.0) {
		float hi;
		vec3 sky = pane((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz), CAMERA_POSITION_WORLD, hi);
		ALBEDO *= 0.6;
		EMISSION = EMISSION * (1.0 - 0.25 * hi) + (sky + glass_hi * hi * 0.9) * glass;
		ROUGHNESS = 0.15;
		SPECULAR = 0.6;
	}
	GHOST_OUT
}
