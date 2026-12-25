// 2D 面片：32 纹素/米、硬边裁切、整纹素逐行摆动、体积法线受光，规矩同小镇的 flora_card.gdshader；多了荧光。
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D tex : source_color, filter_nearest, repeat_disable;
uniform sampler2D nrm : filter_nearest, repeat_disable;
uniform float frames = 1.0;
uniform float fps = 7.0;
uniform float sway_px = 0.0;
uniform float gain = 0.9;
uniform vec3 tint : source_color = vec3(1.0);
uniform float sat = 0.9;
uniform float up_light = 0.3;
uniform float glow = 0.0;
uniform vec3 glow_color : source_color = vec3(1.0);
instance uniform float phase = 0.0;
instance uniform float mirror = 0.0;
uniform float bend = 0.0;                 // 被人推弯的幅度（米）
uniform vec4 walkers[8];                  // 附近的人和怪：世界 x、z、半径

void vertex() {
	if (bend > 0.0) {
		vec3 foot = MODEL_MATRIX[3].xyz;
		float push = 0.0;
		for (int i = 0; i < 8; i++) {
			vec2 d = (foot.xz - walkers[i].xy) * vec2(1.0, 0.45);
			float near = clamp(1.0 - length(d) / max(walkers[i].z, 0.001), 0.0, 1.0) * step(0.01, walkers[i].z);
			push += (d.x >= 0.0 ? 1.0 : -1.0) * near;
		}
		push = clamp(push, -1.0, 1.0);
		VERTEX.x += push * bend * (1.0 - UV.y) / length(MODEL_MATRIX[0].xyz);
		VERTEX.y *= 1.0 - 0.45 * abs(push) * min(1.0, bend * 2.4);
	}
}

void fragment() {
	vec2 sz = vec2(textureSize(tex, 0)) / vec2(frames, 1.0);
	vec2 px = floor(UV * sz);
	float t = floor(TIME * 10.0) / 10.0;
	float k = 1.0 - px.y / sz.y;
	px.x += round((sin(t * 1.4 + phase * TAU + px.y * 0.07) * 0.7 + sin(t * 2.6 + phase * 9.0) * 0.3) * sway_px * k * k);
	if (px.x < 0.0 || px.x >= sz.x) {
		discard;
	}
	vec2 uv = (px + 0.5) / sz;
	uv.x = mix(uv.x, 1.0 - uv.x, mirror);
	uv.x = (uv.x + mod(floor(TIME * fps + phase * frames), frames)) / frames;
	vec4 c = textureLod(tex, uv, 0.0);
	if (c.a < 0.5) {
		discard;
	}
	vec3 n = textureLod(nrm, uv, 0.0).rgb * 2.0 - 1.0;
	n.x *= 1.0 - 2.0 * mirror;
	n = normalize(mix(n, vec3(0.0, 1.0, 0.25), up_light));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = mix(vec3(dot(c.rgb, vec3(0.2126, 0.7152, 0.0722))), c.rgb, sat) * gain * tint;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	float lum = max(c.r, max(c.g, c.b));
	EMISSION = c.rgb * glow_color * glow * smoothstep(0.35, 0.95, lum) * (0.88 + 0.12 * sin(floor(TIME * 8.0) / 8.0 * 1.7 + phase * TAU));
}
