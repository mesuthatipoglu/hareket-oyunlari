shader_type spatial;
uniform float cheer = 0.0;
varying vec3 ic;
void vertex() {
	ic = COLOR.rgb;
	float id = float(INSTANCE_ID);
	float bob = abs(sin(TIME * (2.0 + cheer * 4.0) + id * 1.7)) * (0.03 + cheer * 0.35);
	VERTEX.y += bob;
}
void fragment() {
	ALBEDO = ic;
	ROUGHNESS = 0.9;
}
