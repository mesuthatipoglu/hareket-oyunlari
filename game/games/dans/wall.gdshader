shader_type spatial;
render_mode unshaded, cull_disabled;
// LED wall behind the stage: equaliser bars that jump with the beat.
uniform float beat_pulse = 0.0;
uniform float beat_index = 0.0;
uniform float tm = 0.0;
uniform float cols = 28.0;

vec3 hue(float h) {
	return clamp(abs(mod(h * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
}
float hash(float p) { return fract(sin(p * 91.345) * 47453.5453); }

void fragment() {
	vec2 uv = UV;
	float cx = floor(uv.x * cols);
	float fx = fract(uv.x * cols);
	float r = hash(cx);
	float h = 0.25 + 0.35 * (0.5 + 0.5 * sin(tm * (1.5 + r * 2.0) + r * 20.0)) + 0.3 * beat_pulse * hash(cx + beat_index);
	float y = 1.0 - uv.y;
	// segmented LED bars
	float seg = fract(y * 18.0);
	float on = step(y, h) * step(0.12, seg) * step(0.1, fx) * step(fx, 0.9);
	vec3 c = hue(0.50 + 0.42 * (0.5 + 0.5 * sin(uv.x * 3.0 + tm * 0.15)) + y * 0.05);
	vec3 col = c * on * (0.38 + 0.5 * beat_pulse);
	// dim background glow
	col += mix(vec3(0.06, 0.03, 0.16), vec3(0.16, 0.05, 0.22), uv.y) * (1.0 - on);
	ALBEDO = col;
}
