shader_type spatial;
render_mode unshaded;
uniform float scroll = 0.0;
uniform vec4 col_a : source_color = vec4(0.45, 0.28, 0.80, 1.0);
uniform vec4 col_b : source_color = vec4(0.52, 0.34, 0.86, 1.0);
uniform vec4 side_a : source_color = vec4(0.25, 0.80, 0.62, 1.0);
uniform vec4 side_b : source_color = vec4(0.30, 0.86, 0.68, 1.0);
uniform vec4 fog_col : source_color = vec4(0.98, 0.72, 0.86, 1.0);
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float x = wp.x;
	float z = wp.z + scroll;
	float track = 3.9;
	vec3 c;
	if (abs(x) < track) {
		float ck = mod(floor(z / 1.6) + floor((x + 3.9) / 1.3), 2.0);
		c = mix(col_a.rgb, col_b.rgb, ck);
		// lane lines
		float lane = min(abs(abs(x) - 1.15), 1.0);
		c = mix(c, vec3(1.0, 0.93, 0.6), smoothstep(0.07, 0.03, lane) * 0.85);
	} else {
		float ck = mod(floor(z / 2.0) + floor(x / 2.0), 2.0);
		c = mix(side_a.rgb, side_b.rgb, ck);
	}
	// rails
	float rail = smoothstep(0.22, 0.12, abs(abs(x) - track));
	c = mix(c, vec3(1.0, 0.55, 0.75), rail);
	float dist = length(wp - CAMERA_POSITION_WORLD);
	c = mix(c, fog_col.rgb, clamp((dist - 12.0) / 28.0, 0.0, 0.85));
	ALBEDO = c;
}
