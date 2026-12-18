shader_type canvas_item;
render_mode unshaded;

uniform vec2 chest;
uniform vec2 head;
uniform float upper_angle;
uniform vec3 fore_pose;
uniform vec3 grip_pose;
uniform float wind_time;

vec2 unpose(vec2 p, vec2 joint, vec3 pose) {
	float c = cos(pose.z);
	float s = sin(pose.z);
	return joint + mat2(vec2(c,-s),vec2(s,c)) * (p - joint - pose.xy);
}

float band(float d, float core, float edge) {
	return 1.0 - smoothstep(core,edge,abs(d));
}

// A travelling bend reaches the narrow, trailing strip later.
// Attenuate in the sky between the cloth and the raised knee.
vec2 cloth(vec2 p, vec2 base) {
	float x = p.x - 1700.0;
	float u = clamp(x / 480.0, 0.0, 1.0);
	float t = wind_time * 0.330693964;
	float split = 425.0 + 0.28 * max(x - 130.0,0.0);
	float tail = smoothstep(split - 24.0, split + 24.0, p.y);
	float a = 7.6*u - 9.0*t - tail*1.15;
	float gust = 0.82 + 0.18*cos(3.0*t - u*2.0);
	float wave = sin(a) + 0.24*sin(1.87*u*7.6 - 16.0*t - tail*1.7);
	float amp = smoothstep(0.0,1.1,u) * gust;
	vec2 flow = vec2(-4.8*cos(a), (21.0 + 6.0*tail)*wave) * amp;
	float bottom = 605.0 + 175.0*smoothstep(1980.0,2080.0,p.x);
	float w = smoothstep(1690.0,1840.0,p.x) * smoothstep(220.0,300.0,p.y)
		* (1.0-smoothstep(bottom-18.0,bottom+3.0,p.y))
		* (1.0-smoothstep(2198.0,2250.0,p.x));
	return mix(base,p - flow - mix(head,chest,0.5)*(1.0-u),w);
}

vec2 portrait(vec2 p) {
	float x = p.x;
	float y = p.y;
	float torso = smoothstep(1130.0,1250.0,x)*(1.0-smoothstep(1820.0,1910.0,x))
		* smoothstep(45.0,120.0,y)*(1.0-smoothstep(565.0,835.0,y));
	torso *= 1.0-smoothstep(1660.0,1810.0,x)*smoothstep(545.0,690.0,y);
	vec2 ribs = vec2(chest.x*clamp((x-1480.0)/220.0,-1.0,1.0),chest.y);
	vec2 q = p - mix(head,ribs,smoothstep(385.0,540.0,y))*torso;
	if (x>1690.0 && y<740.0) { q = cloth(p,q); }

	// Blend the shoulder into the sleeve, keeping the wrapped forearm rigid.
	vec2 upper = unpose(p,vec2(1700.0,495.0),vec3(chest,upper_angle));
	float sleeve = band(x+0.44*(y-495.0)-1700.0,70.0,152.0)
		* smoothstep(390.0,510.0,y)*(1.0-smoothstep(635.0,760.0,y));
	q = mix(q,upper,sleeve);
	vec2 fore = unpose(p,vec2(1635.0,650.0),fore_pose);
	float arm = band(fore.y-547.0-(fore.x-1387.0)*0.4153,54.0,95.0)
		* smoothstep(1310.0,1380.0,fore.x)*(1.0-smoothstep(1555.0,1665.0,fore.x));
	q = mix(q,fore,arm);

	// Grip, guard, handle and curved cutting edge share one rigid transform.
	vec2 blade = unpose(p,vec2(1387.0,547.0),grip_pose);
	float dx = blade.x-1400.0;
	float center = 610.0+dx*0.735-0.000135*dx*dx-0.00104*pow(max(dx-540.0,0.0),2.0);
	float steel = band(blade.y-center,34.0,72.0)*smoothstep(1040.0,1100.0,blade.x)
		* (1.0-smoothstep(2100.0,2160.0,blade.x));
	float palm = band(length((blade-vec2(1338.0,550.0))*vec2(1.0,0.86)),63.0,97.0);
	// Keep the raised knee fixed behind the blade.
	float knee = smoothstep(1720.0,1800.0,x) *
		smoothstep(574.0,606.0,y - 0.52*max(1870.0-x,0.0));
	q = mix(q,p,knee * (1.0-smoothstep(1990.0,2050.0,x)));
	return mix(q,blade,max(steel,palm));
}

void fragment() {
	vec2 p = UV / TEXTURE_PIXEL_SIZE;
	vec2 tap = max(fwidth(p)-1.0,vec2(0.0))*0.42*TEXTURE_PIXEL_SIZE;
	vec2 uv = (p.x<1020.0 || p.y>1120.0) ? UV : portrait(p)*TEXTURE_PIXEL_SIZE;
	vec4 ink = 0.25*(texture(TEXTURE,uv+tap)+texture(TEXTURE,uv-tap)
		+texture(TEXTURE,uv+vec2(tap.x,-tap.y))+texture(TEXTURE,uv-vec2(tap.x,-tap.y)));
	COLOR = ink;
}
