shader_type spatial;
render_mode unshaded, cull_back;
// Glowing disco floor: one plane, procedural tiles, pulses on the beat.
uniform float beat_pulse = 0.0;   // 1 on the beat, decays to 0
uniform float beat_phase = 0.0;   // 0..1 within a beat
uniform float beat_index = 0.0;
uniform float tile = 0.7;
uniform float tm = 0.0;

vec3 hue(float h) {
	return clamp(abs(mod(h * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
}
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 p = wpos.xz / tile;
	vec2 id = floor(p);
	vec2 f = fract(p);
	float r = hash(id);
	float wave = 0.5 + 0.5 * sin(tm * 2.0 + id.x * 0.7 + id.y * 0.9);
	float chk = mod(id.x + id.y, 2.0);
	// a random subset of tiles flashes on every beat
	float flash = step(0.62, hash(id + floor(beat_index))) * beat_pulse;
	float hh = fract(0.62 + 0.15 * chk + (id.x - id.y) * 0.045 + tm * 0.03 + r * 0.1);
	vec3 base = hue(hh);
	vec3 col = base * (0.16 + 0.18 * wave + 0.12 * chk) + base * flash * 1.5 + vec3(0.25) * beat_pulse * 0.25;
	// dark grout lines
	vec2 e = min(f, 1.0 - f);
	float edge = smoothstep(0.0, 0.07, min(e.x, e.y));
	col *= mix(0.15, 1.0, edge);
	// soft shine toward the back and fade at the far edge
	float fade = smoothstep(9.0, 3.0, length(wpos.xz - vec2(0.0, 0.0)));
	ALBEDO = col * (0.35 + 0.65 * fade);
}
