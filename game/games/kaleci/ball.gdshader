shader_type spatial;
uniform vec3 base_color : source_color = vec3(1.0);
uniform vec3 spot_color : source_color = vec3(0.12, 0.12, 0.16);
uniform float golden = 0.0;
varying vec3 on;
void vertex() { on = normalize(VERTEX); }
void fragment() {
	const float phi = 1.618034;
	vec3 n = normalize(on);
	float m = 0.0;
	m = max(m, abs(dot(n, normalize(vec3(0.0, 1.0, phi)))));
	m = max(m, abs(dot(n, normalize(vec3(0.0, 1.0, -phi)))));
	m = max(m, abs(dot(n, normalize(vec3(1.0, phi, 0.0)))));
	m = max(m, abs(dot(n, normalize(vec3(1.0, -phi, 0.0)))));
	m = max(m, abs(dot(n, normalize(vec3(phi, 0.0, 1.0)))));
	m = max(m, abs(dot(n, normalize(vec3(-phi, 0.0, 1.0)))));
	float s = smoothstep(0.94, 0.955, m);
	ALBEDO = mix(base_color, spot_color, s);
	ROUGHNESS = mix(0.45, 0.25, golden);
	METALLIC = golden * 0.7;
	EMISSION = base_color * golden * 0.25;
}
