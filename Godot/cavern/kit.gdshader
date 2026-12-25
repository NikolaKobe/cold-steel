// Blender 部件。triplanar = 1（岩石）：贴图按世界坐标三面投影，岩块之间的纹理连得上；否则用部件自己的 UV（石料、木、铁）。
// INSTANCE_CUSTOM.r：变暗（离房间远的岩石）
shader_type spatial;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float gain = 1.0;
uniform vec3 moss : source_color = vec3(0.10, 0.17, 0.10);
uniform float moss_amount = 0.0;
uniform float glow = 0.0;
uniform float rough = 0.9;
uniform float metal = 0.0;
uniform float uv_scale = 1.0;
uniform bool triplanar = false;
uniform float span = 6.4;
varying vec3 pos;
varying vec3 wn;
varying flat float dim;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	mat3 m = mat3(MODEL_MATRIX);          // 岩块各方向缩放不同，法线要除掉缩放，否则投影选错面、贴图拉花
	wn = normalize(m * (NORMAL / vec3(dot(m[0], m[0]), dot(m[1], m[1]), dot(m[2], m[2]))));
	dim = INSTANCE_CUSTOM.r;
}

void fragment() {
	vec3 c;
	vec3 w = normalize(wn);
	if (triplanar) {
		vec3 k = pow(abs(w), vec3(6.0));
		k /= k.x + k.y + k.z;
		vec2 uz = vec2(pos.x, -pos.y) / span, ux = vec2(pos.z, -pos.y) / span, uy = pos.xz / span;
		c = texture(tex, ux).rgb * k.x + texture(tex, uy).rgb * k.y + texture(tex, uz).rgb * k.z;
		vec3 a = texture(nrm, ux).rgb * 2.0 - 1.0, b = texture(nrm, uy).rgb * 2.0 - 1.0, d = texture(nrm, uz).rgb * 2.0 - 1.0;
		vec3 bend = vec3(0.0, a.y, a.x) * k.x + vec3(b.x, 0.0, -b.y) * k.y + vec3(d.x, d.y, 0.0) * k.z;
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(w + bend * 1.1), 0.0)).xyz);
	} else {
		c = texture(tex, UV * uv_scale).rgb;
		NORMAL_MAP = texture(nrm, UV * uv_scale).rgb;
	}
	c *= tint * gain * mix(0.62, 1.0, smoothstep(-0.05, 1.0, pos.y));
	float patchy = sin(pos.x * 3.1 + pos.z * 1.7) * sin(pos.z * 2.9 - pos.x * 1.3) * 0.5 + 0.5;
	c = mix(c, moss * (0.6 + 2.6 * dot(c, vec3(0.33))), moss_amount * smoothstep(0.45, 0.85, w.y) * patchy);
	float lit = (1.0 - dim) * (1.0 - dim);
	ALBEDO = c * (1.0 - 0.6 * min(glow, 1.0)) * lit;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.3 * lit;
	EMISSION = c * glow * (0.85 + 0.15 * sin(TIME * 2.3 + pos.x * 9.0 + pos.z * 7.0));
}
