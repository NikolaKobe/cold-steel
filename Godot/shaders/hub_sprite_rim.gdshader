shader_type spatial;
// 主角精灵（Sprite3D 的 material_override）：公告板 + 漫反射 + 剪影轮廓光。
// 轮廓光：片元向外找透明邻居，得到「剪影外法线」（屏幕平面内的 2D 方向）；
// 每盏灯在 light() 里按「外法线 · 灯的屏幕方向」点亮朝灯一侧的边，灯在人物背后（远离镜头）时更亮。
// 轮廓光不需要法线贴图，换帧、换朝向都自动适配。
// 伪法线：normal_sheet 与 sheet 同布局（art/hub-city/pseudo_normal.py 由剪影倒角 + 亮度自动生成），
// 只取 rg 重建 z，与导入压缩方式无关；normal_amount 为 0 时退回正对镜头的平面法线。
render_mode cull_disabled, depth_draw_opaque, diffuse_lambert;

uniform sampler2D sheet : source_color, filter_nearest, repeat_disable;
uniform sampler2D normal_sheet : filter_nearest, repeat_disable;  // 线性颜色，不能标 source_color
uniform float normal_amount = 0.0;
uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);  // 当前帧在整张表里的 uv（x, y, w, h），邻居越界视为透明
uniform int rim_width = 1;           // 亮边宽度（纹素）
uniform float rim_strength = 1.6;    // 背光时亮边相对普通漫反射的倍数
uniform float rim_side = 0.35;       // 侧光 / 顺光时的比例（背光为 1）
uniform float rim_tint = 0.5;        // 亮边颜色：0 = 纯灯光色，1 = 灯光色 × 固有色

varying vec3 rim;  // xy = 剪影外法线（视空间，y 向上），z = 是否边缘
varying vec3 base_color;

void vertex() {
	// 仅绕世界 Y 轴朝向镜头（与 Sprite3D BILLBOARD_FIXED_Y 一致），保持角色竖直，避免俯角下后仰穿入身后的柱子/墙面/灯杆
	vec3 cam_right = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 forward = normalize(cross(cam_right, up));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(cam_right, 0.0),
		vec4(up, 0.0),
		vec4(forward, 0.0),
		MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

float solid(vec2 uv) {
	if (uv.x < region.x || uv.y < region.y || uv.x >= region.x + region.z || uv.y >= region.y + region.w) {
		return 0.0;
	}
	return step(0.5, texture(sheet, uv).a);
}

void fragment() {
	vec4 c = texture(sheet, UV);
	if (c.a < 0.5) {
		discard;
	}
	ALBEDO = c.rgb * COLOR.rgb;
	base_color = ALBEDO;
	vec2 texel = 1.0 / vec2(textureSize(sheet, 0));
	vec2 n = vec2(0.0);
	for (int k = 1; k <= rim_width; k++) {
		for (int i = 0; i < 8; i++) {
			float ang = float(i) * 0.785398;
			vec2 d = round(vec2(cos(ang), sin(ang)));
			n += d * (1.0 - solid(UV + d * texel * float(k))) / float(k);
		}
	}
	float edge = step(0.01, length(n));
	// uv 的 y 向下，视空间 y 向上
	rim = vec3(edge > 0.0 ? normalize(vec2(n.x, -n.y)) : vec2(0.0), edge);
	// 公告板始终正对镜头，视空间 xy 即精灵平面（x 右、y 上），法线表可直接当视空间法线用
	vec3 pn = vec3(0.0, 0.0, 1.0);
	if (normal_amount > 0.0) {
		vec2 nxy = texture(normal_sheet, UV).rg * 2.0 - 1.0;
		pn = vec3(nxy, sqrt(max(0.0, 1.0 - dot(nxy, nxy))));
	}
	NORMAL = normalize(mix(vec3(0.0, 0.0, 1.0), pn, normal_amount));
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	vec3 lc = LIGHT_COLOR * ATTENUATION / PI;
	DIFFUSE_LIGHT += ndl * lc;
	if (rim.z > 0.0) {
		float back = clamp(-LIGHT.z, 0.0, 1.0);  // 灯在人物背后
		vec2 l2 = LIGHT.xy;
		float l2len = length(l2);
		// 灯偏向哪侧就亮哪侧；灯正好在身后（屏幕分量趋零）时整圈都亮
		float facing = l2len > 0.001 ? clamp(dot(rim.xy, l2 / l2len), 0.0, 1.0) : 0.0;
		facing = mix(facing * facing, 1.0, back * (1.0 - l2len));  // 平方：只有正对灯的一段边最亮，不像描边
		// 走 SPECULAR_LIGHT（不乘固有色）：深色衣服的边缘也能被灯点亮，像真实的背光透边
		vec3 tint = mix(vec3(1.0), base_color, rim_tint);
		SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * tint * facing * mix(rim_side, 1.0, back) * rim_strength;
	}
}
