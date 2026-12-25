// 角色和特效仍按地图像素画；这里做与 3D 镜头相同的透视，让脚底落在地面的正确位置，并染上附近的灯光
shader_type canvas_item;
render_mode skip_vertex_transform;
uniform vec2 center = vec2(480.0, 300.0);   // 画面中心（画布坐标）
uniform float distance_px = 1543.0;         // 镜头到画面中心的距离（像素）
uniform float slope = 0.84;                 // cot(俯角)
uniform vec3 ambient = vec3(0.9);
uniform vec4 lights[24];                    // xy 画布坐标（变形前），z 半径，w 强度
uniform vec4 light_colors[24];
uniform int light_count = 0;
varying vec2 ground;

void vertex() {
	vec2 p = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy - center;
	ground = p + center;
	VERTEX = center + p * distance_px / max(1.0, distance_px - p.y * slope);
}

void fragment() {
	vec3 lit = ambient;
	for (int i = 0; i < light_count; i++) {
		float d = length((ground - lights[i].xy) * vec2(1.0, 1.15)) / lights[i].z;
		float k = clamp(1.0 - d, 0.0, 1.0);
		lit += light_colors[i].rgb * lights[i].w * k * k;
	}
	COLOR.rgb *= min(lit, vec3(1.35));
}
