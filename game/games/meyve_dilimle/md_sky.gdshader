shader_type sky;
// Sunny summer sky: gradient, warm haze around the sun, soft painted clouds (static, cheap).

uniform vec3 top_col : source_color = vec3(0.16, 0.52, 0.96);
uniform vec3 mid_col : source_color = vec3(0.42, 0.74, 1.0);
uniform vec3 horizon_col : source_color = vec3(0.86, 0.95, 1.0);
uniform vec3 sun_col : source_color = vec3(1.0, 0.93, 0.75);

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1, 0)), f.x), mix(hash12(i + vec2(0, 1)), hash12(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 d = EYEDIR;
	float h = max(d.y, 0.0);
	vec3 col = mix(horizon_col, mid_col, smoothstep(0.0, 0.25, h));
	col = mix(col, top_col, smoothstep(0.2, 0.9, h));
	float sd = max(dot(d, normalize(LIGHT0_DIRECTION)), 0.0);
	col += sun_col * (pow(sd, 6.0) * 0.18 + pow(sd, 60.0) * 0.5);
	col += sun_col * smoothstep(0.9993, 0.9997, sd) * 6.0;
	// clouds on a virtual plane
	if (d.y > 0.02) {
		vec2 uv = d.xz / (d.y + 0.15) * 1.4;
		float c = fbm(uv * 0.9 + vec2(3.0, 1.0));
		float cov = smoothstep(0.52, 0.78, c) * smoothstep(0.02, 0.2, d.y);
		vec3 cc = mix(vec3(0.82, 0.88, 0.98), vec3(1.0), smoothstep(0.5, 0.9, c));
		col = mix(col, cc, cov * 0.85);
	}
	// below the horizon (never really visible): soft green
	if (d.y < 0.0) {
		col = mix(horizon_col, vec3(0.45, 0.7, 0.4), smoothstep(0.0, -0.2, d.y));
	}
	COLOR = col;
}
