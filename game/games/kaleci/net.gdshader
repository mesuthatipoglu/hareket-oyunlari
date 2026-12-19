shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform vec2 cells = vec2(40.0, 12.0);
uniform float shake = 0.0;
void vertex() {
	VERTEX.z += shake * sin(TIME * 34.0 + VERTEX.x * 2.5 + VERTEX.y * 3.0) * (0.4 + 0.6 * (1.0 - UV.y));
}
void fragment() {
	vec2 g = abs(fract(UV * cells) - 0.5);
	float line = 1.0 - smoothstep(0.38, 0.46, max(g.x, g.y));
	ALBEDO = vec3(1.0);
	ALPHA = 0.015 + line * 0.26;
}
