shader_type spatial;
render_mode unshaded;
// Mirror ball: coloured facets that sparkle.
uniform float tm = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
vec3 hue(float h) {
	return clamp(abs(mod(h * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
}
void fragment() {
	vec2 g = vec2(UV.x * 24.0, UV.y * 12.0);
	vec2 id = floor(g);
	vec2 f = fract(g);
	float r = hash(id);
	float spark = pow(0.5 + 0.5 * sin(tm * 3.0 + r * 40.0), 6.0);
	vec3 c = mix(vec3(0.55, 0.6, 0.75), hue(fract(r + tm * 0.05)), 0.5) * (0.6 + 0.4 * r) + vec3(1.0) * spark * 1.2;
	float edge = smoothstep(0.0, 0.1, min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)));
	ALBEDO = c * mix(0.2, 1.0, edge);
}
