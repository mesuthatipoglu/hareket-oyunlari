shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;
// Jelly / foam wall with a cut-out in the shape of a pose. The hole is an analytic signed-distance
// field of up to 16 capsules (smooth union), so it is crisp at any size and needs no textures.

uniform vec4 tint : source_color = vec4(0.6, 0.35, 0.9, 1.0);
uniform vec4 seg_ab[16];
uniform float seg_r[16];
uniform int seg_n = 0;
uniform vec2 half_size = vec2(4.0, 2.4);
uniform float corner = 0.45;
uniform float inset = 0.0;
uniform float darken = 0.0;
uniform float glow = 0.0;
uniform float fade = 0.0;
varying vec2 lp;

float smin(float a, float b, float k) {
	float h = max(k - abs(a - b), 0.0) / k;
	return min(a, b) - h * h * k * 0.25;
}

void vertex() {
	lp = VERTEX.xy;
}

void fragment() {
	// dithered fade-out
	if (fade > 0.0) {
		float n = fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233))) * 43758.5453);
		if (n < fade) discard;
	}
	vec2 q = abs(lp) - half_size + vec2(corner);
	float db = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - corner;
	if (db > 0.0) discard;
	float d = 1000.0;
	vec2 g = vec2(0.0);
	float best = 1000.0;
	for (int i = 0; i < 16; i++) {
		if (i >= seg_n) break;
		vec2 a = seg_ab[i].xy;
		vec2 b = seg_ab[i].zw;
		vec2 pa = lp - a;
		vec2 ba = b - a;
		float hh = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-5), 0.0, 1.0);
		vec2 v = pa - ba * hh;
		float di = length(v) - seg_r[i];
		if (di < best) {
			best = di;
			g = v / max(length(v), 1e-4);
		}
		d = smin(d, di, 0.14);
	}
	if (seg_n == 0) d = 1000.0;
	if (d < -inset) discard;
	d += inset;
	// pillow bevel around the hole and along the outer edge
	float t = clamp(d / 0.30, 0.0, 1.0);
	float slope = (1.0 - t) * 1.5;
	vec2 nb = -g * slope;
	float tb = clamp(-db / 0.35, 0.0, 1.0);
	vec2 ge = normalize(lp + vec2(0.0001));
	vec2 qq = max(q, 0.0);
	vec2 gb = length(qq) > 0.001 ? normalize(qq) * sign(lp) : vec2(0.0, 0.0);
	nb += gb * (1.0 - tb) * 1.3;
	vec3 N = normalize(vec3(nb, 1.0));
	vec3 L = normalize(vec3(-0.35, 0.65, 0.7));
	float diff = clamp(dot(N, L) * 0.5 + 0.5, 0.0, 1.0);
	vec3 base = tint.rgb;
	// polka dots + foam speckles
	vec2 cell = fract(lp * 0.9 + vec2(0.3, 0.1)) - 0.5;
	float dots = smoothstep(0.26, 0.20, length(cell));
	base = mix(base, base * 0.55 + vec3(0.45), dots * 0.35);
	float sp = fract(sin(dot(floor(lp * 22.0), vec2(12.9898, 78.233))) * 43758.5453);
	base += (sp - 0.5) * 0.035;
	vec3 col = base * (0.45 + 0.75 * diff);
	float spec = pow(clamp(dot(N, normalize(L + vec3(0.0, 0.0, 1.0))), 0.0, 1.0), 40.0);
	col += vec3(spec) * 0.35;
	// bright lip at the cut edge
	float lip = smoothstep(0.075, 0.0, d);
	col = mix(col, vec3(1.0, 0.97, 0.9), lip * 0.8);
	// top highlight stripe
	col += vec3(0.10) * smoothstep(0.55, 0.0, abs((lp.y - half_size.y + 0.6)));
	col = mix(col, col * vec3(0.55, 0.5, 0.7), darken);
	// "pose OK" glow
	float gl = glow * (smoothstep(0.55, 0.0, d) * 0.9 + 0.12);
	col = mix(col, vec3(0.30, 1.0, 0.50), clamp(gl, 0.0, 1.0));
	ALBEDO = col;
}
