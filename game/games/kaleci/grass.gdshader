shader_type spatial;
render_mode cull_back;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

float hline(float z, float zc, float x, float xmax, float w) {
	return (1.0 - smoothstep(w, w + 0.04, abs(z - zc))) * step(abs(x), xmax);
}
float vline(float x, float xc, float z, float zmin, float zmax, float w) {
	return (1.0 - smoothstep(w, w + 0.04, abs(x - xc))) * step(zmin, z) * step(z, zmax);
}
void fragment() {
	float stripe = step(0.5, fract(wp.z / 5.0));
	vec3 g1 = vec3(0.04, 0.30, 0.05);
	vec3 g2 = vec3(0.06, 0.37, 0.06);
	vec3 c = mix(g1, g2, stripe);
	c *= 0.96 + 0.04 * sin(wp.x * 0.7) * sin(wp.z * 0.5);
	float l = 0.0;
	float w = 0.07;
	// goal line + 6-yard box + penalty box
	l = max(l, hline(wp.z, 0.0, wp.x, 18.0, w));
	l = max(l, hline(wp.z, -3.5, wp.x, 7.0, w));
	l = max(l, vline(wp.x, 7.0, wp.z, -3.5, 0.0, w));
	l = max(l, vline(wp.x, -7.0, wp.z, -3.5, 0.0, w));
	l = max(l, hline(wp.z, -11.0, wp.x, 14.0, w));
	l = max(l, vline(wp.x, 14.0, wp.z, -11.0, 0.0, w));
	l = max(l, vline(wp.x, -14.0, wp.z, -11.0, 0.0, w));
	// penalty spot
	float d = length(wp.xz - vec2(0.0, -8.0));
	l = max(l, 1.0 - smoothstep(0.16, 0.2, d));
	// arc
	float d2 = length(wp.xz - vec2(0.0, -8.0));
	l = max(l, (1.0 - smoothstep(w, w + 0.04, abs(d2 - 6.0))) * step(wp.z, -11.0));
	ALBEDO = mix(c, vec3(0.9), l * 0.9);
	ROUGHNESS = 1.0;
}
