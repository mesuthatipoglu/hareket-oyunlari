shader_type spatial;
render_mode cull_disabled;
uniform vec3 col : source_color = vec3(1.0, 0.3, 0.3);
uniform vec3 col2 : source_color = vec3(1.0, 1.0, 1.0);
void vertex() {
	float k = (VERTEX.x + 0.5);
	VERTEX.z += sin(TIME * 5.0 + VERTEX.x * 6.0) * 0.08 * k;
}
void fragment() {
	ALBEDO = mix(col, col2, step(0.5, fract(UV.x * 3.0)));
}
