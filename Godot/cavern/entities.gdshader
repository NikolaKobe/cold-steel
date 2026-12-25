// 角色和特效画在画布上：大小由 battlefield.gd 按脚底的远近整体缩放，这里只染上附近的灯光
shader_type canvas_item;
uniform float depth = 2.0;                  // 灯光照出的范围在画面上是扁的
uniform vec3 ambient = vec3(0.9);
uniform vec4 lights[24];                    // xy 画布坐标，z 半径，w 强度
uniform vec4 light_colors[24];
uniform int light_count = 0;
varying vec2 spot;

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec3 lit = ambient;
	for (int i = 0; i < light_count; i++) {
		float d = length((spot - lights[i].xy) * vec2(1.0, depth)) / lights[i].z;
		float k = clamp(1.0 - d, 0.0, 1.0);
		lit += light_colors[i].rgb * lights[i].w * k * k;
	}
	COLOR.rgb *= min(lit, vec3(1.35));
}
