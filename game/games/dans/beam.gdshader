shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
// Light beam cone: bright at the source, fading out; no real light = cheap.
uniform vec4 beam_color : source_color = vec4(1.0, 0.4, 0.8, 1.0);
uniform float strength = 0.5;

void fragment() {
	float along = clamp(1.0 - UV.y, 0.0, 1.0); // UV.y 0 at the top of the cylinder
	float a = pow(1.0 - along, 1.4) * strength;
	ALBEDO = beam_color.rgb * a;
	ALPHA = 1.0;
}
