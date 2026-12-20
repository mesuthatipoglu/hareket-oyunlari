shader_type spatial;
// Meadow: two greens in soft patches, mowing stripes, tiny clover dots; fades to a hazier green
// far away (fog adds the rest).

varying vec3 wpos;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1, 0)), f.x), mix(hash12(i + vec2(0, 1)), hash12(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float n = noise(p * 0.12) * 0.6 + noise(p * 0.5) * 0.3 + noise(p * 2.0) * 0.1;
	vec3 a = vec3(0.24, 0.6, 0.16);
	vec3 b = vec3(0.42, 0.75, 0.22);
	vec3 col = mix(a, b, smoothstep(0.3, 0.7, n));
	float stripe = step(0.5, fract(p.x * 0.12));
	col *= 0.94 + 0.08 * stripe * smoothstep(-60.0, -10.0, wpos.z);
	float dist = length(wpos.xz - vec2(0.0, 10.0));
	col = mix(col, vec3(0.5, 0.75, 0.42), smoothstep(40.0, 160.0, dist) * 0.6);
	ALBEDO = col * col * 1.3;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
