// 蛛丝：逐像素画的 8 帧，半透明、受光；seal 为封门时的亮度，open 为门开后的消散程度。平铺在地上的那张只有 1 帧
shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D tex : source_color, filter_nearest, repeat_disable;
uniform sampler2D soft : source_color, filter_linear_mipmap_anisotropic, repeat_disable;   // 平铺的一张压得很扁，要用 mipmap
uniform bool flat_web = false;
uniform float frames = 8.0;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 0.75);
uniform float seal = 0.0;
instance uniform float open = 0.0;
instance uniform float phase = 0.0;
instance uniform float mirror = 0.0;

void fragment() {
	vec2 uv = vec2(mix(UV.x, 1.0 - UV.x, mirror), UV.y);
	vec4 c;
	if (flat_web) {
		c = texture(soft, uv);
	} else {
		uv.x = (clamp(uv.x, 0.002, 0.998) + mod(floor(TIME * 5.0 + phase * frames), frames)) / frames;
		c = textureLod(tex, uv, 0.0);
	}
	float burn = fract(sin(dot(floor(UV * 48.0), vec2(12.9898, 78.233))) * 43758.5453);
	c.a *= smoothstep(open - 0.12, open + 0.02, burn * 0.86 + UV.y * 0.14 + 0.02);
	ALBEDO = c.rgb * tint.rgb;
	ALPHA = clamp(c.a * tint.a, 0.0, 1.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 0.8, 0.6, 0.0)).xyz);
	ROUGHNESS = 0.7;
	EMISSION = c.rgb * tint.rgb * (0.04 + seal * (0.45 + 0.1 * sin(TIME * 2.2)));
}
