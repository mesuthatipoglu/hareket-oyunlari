shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never;
uniform float progress = 0.0;
uniform vec3 col : source_color = vec3(1.0, 0.85, 0.2);
float ring(float r, float rad, float w) { return 1.0 - smoothstep(w * 0.55, w, abs(r - rad)); }
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float outer = mix(0.98, 0.5, smoothstep(0.0, 1.0, progress));
	float a = ring(r, outer, 0.09);
	a = max(a, ring(r, 0.5, 0.07) * 0.9);
	a = max(a, (1.0 - smoothstep(0.45, 0.5, r)) * 0.22);
	// little cross in the middle
	float cross_ = max(1.0 - smoothstep(0.02, 0.05, abs(p.x)), 1.0 - smoothstep(0.02, 0.05, abs(p.y))) * (1.0 - smoothstep(0.1, 0.16, r));
	a = max(a, cross_ * 0.8);
	vec3 c = mix(col, vec3(1.0, 0.45, 0.2), progress);
	ALBEDO = c;
	ALPHA = a * clamp(progress * 6.0 + 0.4, 0.0, 1.0);
}
