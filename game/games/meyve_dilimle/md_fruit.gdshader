shader_type spatial;
// Fruit skin + the inside of a cut fruit, for every fruit kind of "Meyve Dilimle".
// A cut half keeps one side of the plane dot(p, cut.xyz) = 0 (object space). Looking into the
// opening we see the mesh's back faces; for those we find where the view ray crosses the cut plane
// and paint the flesh pattern (rind, pith, segments, seeds...) there, with the plane's normal, so
// the opening looks like a solid, juicy cut face for any cut direction.
render_mode cull_disabled;

// kinds (md_mesh.gd K)
const int APPLE = 0;
const int ORANGE = 1;
const int WATERMELON = 2;
const int LEMON = 3;
const int KIWI = 4;
const int BANANA = 5;
const int STRAWBERRY = 6;
const int PEACH = 7;
const int PLUM = 8;
const int PEAR = 9;
const int PINEAPPLE = 10;
const int STAR = 11;
const int GOLD = 12;
const int ICE = 13;
const int SPIKY = 14;

uniform int kind = 0;
uniform float prof[33];
uniform vec2 y_range = vec2(-1.0, 1.0);
uniform float ban_rc = 1.6;
uniform float ban_a = 1.4;
uniform float ban_yoff = 0.0;
uniform float ban_r = 0.29;

instance uniform vec4 cut = vec4(0.0);     // xyz: plane normal (object space); w: +1/-1 side, 0 = whole
instance uniform float flash = 0.0;        // white flash (0..1)
instance uniform float seed = 0.0;         // per fruit variation

varying vec3 opos;
varying vec3 cam_o;
varying float part;

vec3 srgb(vec3 c) { return c * c * (c * 0.2 + 0.8); }

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash13(i);
	float b = hash13(i + vec3(1, 0, 0));
	float c = hash13(i + vec3(0, 1, 0));
	float d = hash13(i + vec3(1, 1, 0));
	float e = hash13(i + vec3(0, 0, 1));
	float g = hash13(i + vec3(1, 0, 1));
	float h = hash13(i + vec3(0, 1, 1));
	float k = hash13(i + vec3(1, 1, 1));
	return mix(mix(mix(a, b, f.x), mix(c, d, f.x), f.y), mix(mix(e, g, f.x), mix(h, k, f.x), f.y), f.z);
}

float fbm(vec3 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.03 + 7.1) * 0.3 + vnoise(p * 4.1 + 3.3) * 0.15;
}

// distance to the nearest random feature point (3D cells), and that point's random value
vec2 cell3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	float best = 9.0;
	float id = 0.0;
	for (int z = -1; z <= 1; z++) {
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec3 o = vec3(float(x), float(y), float(z));
				vec3 h = hash33(i + o);
				vec3 d = o + h * 0.8 + 0.1 - f;
				float l = dot(d, d);
				if (l < best) {
					best = l;
					id = h.x;
				}
			}
		}
	}
	return vec2(sqrt(best), id);
}

float prof_r(float y) {
	float f = clamp((y - y_range.x) / max(y_range.y - y_range.x, 0.001), 0.0, 1.0) * 32.0;
	int i = int(floor(f));
	int j = min(i + 1, 32);
	return mix(prof[i], prof[j], fract(f));
}

float star_lobe(float a) {
	return 0.5 + 0.5 * pow(0.5 + 0.5 * cos(5.0 * a), 1.6);
}

vec3 hue(float h) {
	vec3 k = clamp(abs(fract(h + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
	return k;
}

// ---------------------------------------------------------------------------------- flesh
void flesh(vec3 q, out vec3 col, out float rough, out vec3 emit) {
	rough = 0.28;
	emit = vec3(0.0);
	float ang = atan(q.z, q.x);
	float s;
	if (kind == BANANA) {
		vec2 cc = vec2(0.0, ban_rc - ban_yoff);
		vec2 d = q.xy - cc;
		float a = atan(d.x, -d.y);
		float u = clamp(a / ban_a + 0.5, 0.0, 1.0);
		float sc = clamp(u / 0.9, 0.0, 1.0);
		float r = ban_r * pow(sin(3.14159 * sc), 0.55);
		r = max(r, 0.035);
		float radial = length(vec2(length(d) - ban_rc, q.z));
		s = radial / (r * 1.05);
		ang = atan(q.z, length(d) - ban_rc);
	} else if (kind == ICE) {
		s = length(q) / 0.92;
	} else {
		float r = max(prof_r(q.y), 0.03);
		if (kind == STAR) {
			r *= star_lobe(ang);
		}
		s = length(q.xz) / r;
	}
	float n1 = vnoise(q * 9.0 + seed * 13.0);
	if (kind == APPLE || kind == PEAR || kind == GOLD) {
		vec3 skin = kind == APPLE ? srgb(vec3(0.78, 0.08, 0.12)) : (kind == PEAR ? srgb(vec3(0.62, 0.72, 0.18)) : srgb(vec3(1.0, 0.75, 0.15)));
		vec3 fl = kind == GOLD ? srgb(vec3(1.0, 0.88, 0.45)) : (kind == PEAR ? srgb(vec3(0.97, 0.93, 0.7)) : srgb(vec3(0.99, 0.92, 0.72)));
		fl = mix(fl, fl * vec3(0.98, 0.92, 0.78), smoothstep(0.35, 0.95, s) * 0.6 + n1 * 0.12);
		col = fl;
		float cy = q.y - (kind == PEAR ? -0.2 : -0.05);
		if (s < 0.34 && abs(cy) < 0.55) {
			col = mix(col, srgb(vec3(0.96, 0.88, 0.62)), 0.55 * smoothstep(0.34, 0.26, s));
			float sector = 6.2831853 / 5.0;
			float da = mod(ang + sector * 0.5, sector) - sector * 0.5;
			vec2 lp = vec2(s * cos(da), s * sin(da) * 1.0);
			vec2 e = (lp - vec2(0.17, 0.0)) / vec2(0.085, 0.045);
			float ch = dot(e, e);
			if (ch < 1.0 && abs(cy) < 0.3) {
				col = srgb(vec3(1.0, 0.97, 0.88));
				vec2 e2 = (lp - vec2(0.17, 0.0)) / vec2(0.06, 0.03);
				if (dot(e2, e2) < 1.0) {
					col = srgb(vec3(0.35, 0.18, 0.07)) * (0.8 + 0.4 * (1.0 - dot(e2, e2)));
					rough = 0.15;
				}
			}
		}
		if (s > 0.955) {
			col = skin;
		}
		if (kind == GOLD) {
			emit = col * 0.25;
		}
	} else if (kind == ORANGE || kind == LEMON) {
		bool orange = kind == ORANGE;
		float nseg = orange ? 10.0 : 8.0;
		vec3 rind = orange ? srgb(vec3(1.0, 0.52, 0.05)) : srgb(vec3(1.0, 0.86, 0.15));
		vec3 pith = srgb(vec3(1.0, 0.96, 0.86));
		vec3 pulp = orange ? srgb(vec3(1.0, 0.6, 0.08)) : srgb(vec3(1.0, 0.93, 0.42));
		float seg = fract(ang / 6.2831853 * nseg + 0.5);
		float arc = min(seg, 1.0 - seg) * 6.2831853 / nseg * s;
		// juice vesicles: streaks pointing outwards
		float ves = vnoise(vec3(ang * 14.0, s * 4.0, q.y * 4.0) + seed * 5.0);
		col = pulp * (0.82 + 0.3 * ves);
		col = mix(col, pith, smoothstep(0.028, 0.012, arc) * 0.9);
		col = mix(col, pith, smoothstep(0.12, 0.06, s));
		col = mix(col, pith, smoothstep(0.86, 0.9, s));
		if (s > 0.94) {
			col = rind;
		}
		if (!orange && s > 0.15 && s < 0.32) {
			float sa = fract(ang / 6.2831853 * nseg) - 0.5;
			vec2 e = vec2((s - 0.24) / 0.06, sa / 0.12);
			if (dot(e, e) < 1.0) {
				col = srgb(vec3(1.0, 0.97, 0.85));
			}
		}
		rough = 0.22;
	} else if (kind == WATERMELON) {
		vec3 red = mix(srgb(vec3(0.93, 0.1, 0.16)), srgb(vec3(1.0, 0.3, 0.32)), smoothstep(0.2, 0.85, s));
		col = red * (0.88 + 0.22 * n1);
		vec2 c = cell3(q * 4.6 + seed * 3.0);
		if (s > 0.3 && s < 0.8 && c.y < 0.6 && c.x < 0.24) {
			col = mix(srgb(vec3(0.08, 0.06, 0.05)), srgb(vec3(0.35, 0.3, 0.25)), smoothstep(0.24, 0.0, c.x) * 0.35);
			rough = 0.15;
		}
		col = mix(col, srgb(vec3(0.95, 0.98, 0.78)), smoothstep(0.86, 0.9, s));
		if (s > 0.95) {
			col = srgb(vec3(0.12, 0.42, 0.14));
		}
	} else if (kind == KIWI) {
		vec3 green = mix(srgb(vec3(0.62, 0.86, 0.22)), srgb(vec3(0.42, 0.72, 0.12)), smoothstep(0.3, 0.95, s));
		col = green * (0.9 + 0.2 * vnoise(vec3(ang * 10.0, s * 6.0, q.y * 3.0)));
		float rays = smoothstep(0.75, 1.0, vnoise(vec3(ang * 22.0, q.y * 2.0, 1.0)));
		col = mix(col, srgb(vec3(0.85, 0.95, 0.6)), rays * smoothstep(0.7, 0.3, s) * 0.5);
		if (s < 0.24) {
			col = mix(srgb(vec3(0.97, 0.97, 0.82)), col, smoothstep(0.19, 0.24, s));
		}
		float nseed = 38.0;
		float idx = floor(ang / 6.2831853 * nseed);
		float sa = fract(ang / 6.2831853 * nseed) - 0.5;
		float h = hash13(vec3(idx, 3.0, seed));
		float rc = 0.31 + 0.07 * h;
		vec2 e = vec2((s - rc) / 0.045, sa / 0.28);
		if (dot(e, e) < 1.0 && abs(q.y) < 0.85) {
			col = srgb(vec3(0.05, 0.04, 0.03));
			rough = 0.12;
		}
		if (s > 0.965) {
			col = srgb(vec3(0.45, 0.3, 0.15));
		}
	} else if (kind == BANANA) {
		col = srgb(vec3(1.0, 0.95, 0.74)) * (0.95 + 0.08 * n1);
		float tri = abs(sin(ang * 1.5));
		col = mix(col, srgb(vec3(0.93, 0.85, 0.6)), smoothstep(0.25, 0.0, s) * 0.6 + smoothstep(0.9, 1.0, tri) * smoothstep(0.5, 0.1, s) * 0.4);
		if (s > 0.86) {
			col = srgb(vec3(1.0, 0.86, 0.2));
		}
	} else if (kind == STRAWBERRY) {
		vec3 red = srgb(vec3(0.92, 0.1, 0.2));
		vec3 pale = srgb(vec3(1.0, 0.82, 0.84));
		float streak = vnoise(vec3(ang * 8.0, s * 3.0, q.y * 2.0) + seed);
		col = mix(pale, red, smoothstep(0.15, 0.85, s + streak * 0.25 - 0.1));
		col = mix(col, srgb(vec3(1.0, 0.95, 0.95)), smoothstep(0.12, 0.0, s) * 0.8);
		if (s > 0.96) {
			col = srgb(vec3(0.85, 0.05, 0.12));
		}
	} else if (kind == PEACH || kind == PLUM) {
		bool peach = kind == PEACH;
		vec3 fl = peach ? srgb(vec3(1.0, 0.72, 0.28)) : srgb(vec3(0.98, 0.78, 0.3));
		vec3 nearpit = peach ? srgb(vec3(0.92, 0.35, 0.22)) : srgb(vec3(0.95, 0.6, 0.25));
		col = mix(nearpit, fl, smoothstep(0.28, 0.5, s)) * (0.92 + 0.14 * n1);
		if (!peach) {
			col = mix(col, srgb(vec3(0.78, 0.18, 0.25)), smoothstep(0.82, 0.96, s));
		}
		float pit = length(vec3(length(q.xz) / (peach ? 0.3 : 0.24), q.y / (peach ? 0.42 : 0.36), 0.0));
		if (pit < 1.0) {
			float wr = fbm(q * 14.0 + seed);
			col = srgb(vec3(0.55, 0.3, 0.16)) * (0.6 + 0.6 * wr);
			rough = 0.8;
		}
		if (s > 0.97) {
			col = peach ? srgb(vec3(0.98, 0.42, 0.32)) : srgb(vec3(0.3, 0.06, 0.3));
		}
	} else if (kind == PINEAPPLE) {
		float fib = vnoise(vec3(ang * 16.0, s * 2.0, q.y * 8.0));
		col = srgb(vec3(1.0, 0.85, 0.22)) * (0.85 + 0.25 * fib);
		col = mix(srgb(vec3(1.0, 0.95, 0.65)), col, smoothstep(0.16, 0.26, s));
		if (s > 0.92) {
			col = srgb(vec3(0.72, 0.5, 0.15));
		}
	} else if (kind == STAR) {
		col = hue(ang / 6.2831853 + seed) * 0.85 + 0.15;
		col = srgb(col);
		col = mix(col, vec3(1.0), smoothstep(0.32, 0.12, s));
		if (s > 0.95) {
			col = srgb(vec3(1.0, 0.95, 0.5));
		}
		emit = col * 0.35;
	} else if (kind == ICE) {
		vec2 c = cell3(q * 5.0);
		col = mix(srgb(vec3(0.45, 0.78, 1.0)), vec3(1.0), smoothstep(0.08, 0.0, abs(c.x - 0.45)) * 0.8);
		col = mix(col, srgb(vec3(0.2, 0.55, 1.0)), smoothstep(0.2, 0.9, s) * 0.5);
		emit = srgb(vec3(0.2, 0.6, 1.0)) * 0.6;
		rough = 0.08;
	} else {
		col = srgb(vec3(0.2, 0.12, 0.28));
	}
}

// ---------------------------------------------------------------------------------- skin
void skin(vec2 uv, vec3 p, float pt, out vec3 col, out float rough, out float metal,
		out vec3 emit, out float rim, out float coat) {
	rough = 0.4;
	metal = 0.0;
	emit = vec3(0.0);
	rim = 0.0;
	coat = 0.0;
	float th = uv.x * 6.2831853;
	float n1 = fbm(p * 2.6 + seed * 11.0);
	if (pt > 0.9) {
		// pineapple crown leaf
		col = mix(srgb(vec3(0.2, 0.5, 0.25)), srgb(vec3(0.45, 0.75, 0.35)), uv.x);
		col *= 0.85 + 0.3 * smoothstep(0.2, 0.0, abs(uv.y - 0.5));
		rough = 0.5;
	} else if (pt > 0.6) {
		// spikes
		col = mix(srgb(vec3(0.3, 0.18, 0.42)), srgb(vec3(1.0, 0.35, 0.45)), pow(uv.x, 2.0));
		emit = srgb(vec3(1.0, 0.2, 0.3)) * pow(uv.x, 6.0) * (0.6 + 0.4 * sin(TIME * 6.0));
		rough = 0.35;
	} else if (pt > 0.4) {
		// leaf with a light midrib
		col = mix(srgb(vec3(0.18, 0.55, 0.16)), srgb(vec3(0.4, 0.78, 0.25)), uv.x * 0.6);
		col = mix(col, srgb(vec3(0.7, 0.9, 0.45)), smoothstep(0.07, 0.0, abs(uv.y - 0.5)) * 0.7);
		rough = 0.45;
		if (kind == ORANGE || kind == STRAWBERRY) {
			col *= 0.85;
		}
	} else if (pt > 0.1) {
		col = srgb(vec3(0.42, 0.28, 0.14)) * (0.8 + 0.4 * n1);
		if (kind == BANANA) {
			col = mix(srgb(vec3(0.55, 0.6, 0.2)), srgb(vec3(0.3, 0.22, 0.1)), smoothstep(0.96, 1.0, uv.x));
		}
		rough = 0.8;
	} else if (kind == APPLE) {
		vec3 red = srgb(vec3(0.85, 0.08, 0.12));
		vec3 deep = srgb(vec3(0.55, 0.03, 0.08));
		vec3 yel = srgb(vec3(0.95, 0.72, 0.18));
		float streak = vnoise(vec3(th * 7.0, uv.y * 3.0, seed * 3.0));
		col = mix(red, deep, streak * 0.55);
		col = mix(col, yel, smoothstep(0.55, 1.0, uv.y) * smoothstep(0.45, 0.8, n1) * 0.7);
		col = mix(col, yel * 0.9, smoothstep(0.62, 0.9, n1) * 0.35);
		vec2 c = cell3(p * 16.0);
		col = mix(col, srgb(vec3(1.0, 0.85, 0.55)), smoothstep(0.08, 0.02, c.x) * 0.5);
		rough = 0.3;
		coat = 0.6;
	} else if (kind == GOLD) {
		col = srgb(vec3(1.0, 0.7, 0.12)) * (0.8 + 0.3 * n1);
		metal = 1.0;
		rough = 0.28;
		vec2 c = cell3(p * 7.0);
		float tw = pow(max(0.0, sin(TIME * 4.0 + c.y * 40.0)), 12.0);
		emit = col * 0.35 + vec3(1.0, 0.95, 0.7) * smoothstep(0.12, 0.0, c.x) * tw * 3.0;
	} else if (kind == ORANGE || kind == LEMON) {
		vec3 base = kind == ORANGE ? srgb(vec3(1.0, 0.5, 0.04)) : srgb(vec3(1.0, 0.85, 0.12));
		vec2 c = cell3(p * 26.0);
		col = base * (0.9 + 0.12 * n1) * (0.93 + 0.07 * smoothstep(0.0, 0.25, c.x));
		if (kind == LEMON) {
			col = mix(col, srgb(vec3(0.75, 0.85, 0.2)), smoothstep(0.85, 1.0, abs(uv.y * 2.0 - 1.0)) * 0.5);
		}
		rough = 0.45;
		coat = 0.2;
	} else if (kind == WATERMELON) {
		float w = fbm(p * 3.0 + seed * 5.0);
		float t = fract(uv.x * 14.0 + (w - 0.5) * 0.7);
		float stripe = smoothstep(0.15, 0.3, abs(t - 0.5));
		col = mix(srgb(vec3(0.5, 0.75, 0.3)), srgb(vec3(0.08, 0.36, 0.12)), stripe);
		col *= 0.9 + 0.2 * vnoise(p * 9.0);
		rough = 0.35;
		coat = 0.3;
	} else if (kind == KIWI) {
		float fuzz = vnoise(p * 40.0);
		col = srgb(vec3(0.5, 0.33, 0.16)) * (0.75 + 0.4 * fuzz) * (0.9 + 0.2 * n1);
		rough = 0.95;
		rim = 0.6;
	} else if (kind == BANANA) {
		col = srgb(vec3(1.0, 0.82, 0.15)) * (0.95 + 0.1 * n1);
		float ridge = fract(uv.y * 5.0 + 0.5);
		col *= 0.9 + 0.1 * smoothstep(0.0, 0.15, min(ridge, 1.0 - ridge));
		col = mix(col, srgb(vec3(0.6, 0.72, 0.2)), smoothstep(0.75, 0.92, uv.x) * 0.6);
		col = mix(col, srgb(vec3(0.25, 0.16, 0.08)), smoothstep(0.05, 0.015, uv.x));
		vec2 c = cell3(p * 9.0 + seed);
		col = mix(col, srgb(vec3(0.45, 0.28, 0.1)), smoothstep(0.07, 0.03, c.x) * step(0.7, c.y) * 0.8);
		rough = 0.4;
	} else if (kind == STRAWBERRY) {
		col = srgb(vec3(0.9, 0.05, 0.14)) * (0.9 + 0.2 * n1);
		col = mix(col, srgb(vec3(1.0, 0.5, 0.45)), smoothstep(0.75, 0.95, uv.y) * 0.35);
		vec2 g = vec2(uv.x * 22.0, uv.y * 14.0);
		g.x += floor(g.y) * 0.5;
		vec2 f = fract(g) - 0.5;
		float d = length(f * vec2(1.0, 0.8));
		col = mix(col, col * 0.6, smoothstep(0.32, 0.2, d) * 0.6);
		col = mix(col, srgb(vec3(1.0, 0.85, 0.3)), smoothstep(0.14, 0.08, d));
		rough = 0.25;
		coat = 0.7;
	} else if (kind == PEACH) {
		float side = 0.5 + 0.5 * cos(th - 0.6);
		col = mix(srgb(vec3(1.0, 0.68, 0.28)), srgb(vec3(0.95, 0.3, 0.3)), smoothstep(0.25, 0.9, side * 0.8 + n1 * 0.5));
		rough = 0.75;
		rim = 0.5;
	} else if (kind == PLUM) {
		col = mix(srgb(vec3(0.35, 0.07, 0.38)), srgb(vec3(0.55, 0.15, 0.45)), n1);
		float bloom = smoothstep(0.45, 0.8, fbm(p * 5.0 + 9.0));
		col = mix(col, srgb(vec3(0.7, 0.62, 0.8)), bloom * 0.35);
		rough = mix(0.35, 0.7, bloom);
		coat = 0.3;
	} else if (kind == PEAR) {
		col = mix(srgb(vec3(0.68, 0.8, 0.2)), srgb(vec3(0.95, 0.82, 0.25)), smoothstep(0.3, 0.8, n1));
		col = mix(col, srgb(vec3(0.9, 0.42, 0.2)), smoothstep(0.55, 0.85, 0.5 + 0.5 * cos(th + 2.0)) * 0.35);
		vec2 c = cell3(p * 14.0);
		col = mix(col, srgb(vec3(0.5, 0.35, 0.15)), smoothstep(0.07, 0.03, c.x) * 0.6);
		rough = 0.5;
	} else if (kind == PINEAPPLE) {
		float a = uv.x * 12.0 + uv.y * 7.0;
		float b = uv.x * 12.0 - uv.y * 7.0;
		vec2 f = vec2(fract(a), fract(b));
		float edge = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
		float cellc = smoothstep(0.0, 0.18, edge);
		col = mix(srgb(vec3(0.38, 0.22, 0.06)), mix(srgb(vec3(0.75, 0.48, 0.12)), srgb(vec3(0.95, 0.72, 0.2)), cellc), cellc);
		float tip = smoothstep(0.12, 0.0, length(f - vec2(0.75, 0.75)));
		col = mix(col, srgb(vec3(0.3, 0.35, 0.12)), tip * 0.8);
		rough = 0.65;
	} else if (kind == STAR) {
		col = srgb(hue(uv.y * 0.9 + uv.x * 0.25 + TIME * 0.15) * 0.7 + 0.3);
		rough = 0.15;
		coat = 1.0;
		emit = col * 0.3;
		rim = 0.4;
	} else if (kind == ICE) {
		col = srgb(vec3(0.5, 0.82, 1.0)) * (0.85 + 0.3 * vnoise(p * 6.0));
		rough = 0.05;
		emit = srgb(vec3(0.15, 0.5, 1.0)) * 0.55;
		rim = 1.0;
		coat = 1.0;
	} else if (kind == SPIKY) {
		col = srgb(vec3(0.24, 0.15, 0.36)) * (0.75 + 0.45 * n1);
		rough = 0.55;
	} else {
		col = vec3(0.8);
	}
}

void vertex() {
	opos = VERTEX;
	part = COLOR.r;
	cam_o = (inverse(MODEL_MATRIX) * vec4(INV_VIEW_MATRIX[3].xyz, 1.0)).xyz;
}

void fragment() {
	vec3 n = cut.xyz;
	float side = cut.w;
	bool is_cut = abs(side) > 0.5;
	if (is_cut && dot(opos, n) * side > 0.0) {
		discard;
	}
	vec3 col;
	float rough;
	vec3 emit;
	if (is_cut && !FRONT_FACING && part < 0.1) {
		vec3 dir = opos - cam_o;
		float den = dot(dir, n);
		den = abs(den) < 1e-5 ? 1e-5 : den;
		float t = -dot(cam_o, n) / den;
		vec3 q = cam_o + dir * t;
		flesh(q, col, rough, emit);
		ALBEDO = col;
		ROUGHNESS = rough;
		SPECULAR = 0.7;
		EMISSION = emit + col * 0.04;
		NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n * side, 0.0)).xyz);
	} else {
		float metal;
		float rim;
		float coat;
		skin(UV, opos, part, col, rough, metal, emit, rim, coat);
		ALBEDO = col;
		ROUGHNESS = rough;
		METALLIC = metal;
		EMISSION = emit;
		RIM = rim;
		RIM_TINT = 0.4;
		CLEARCOAT = coat;
		CLEARCOAT_ROUGHNESS = 0.15;
		if (kind == GOLD) {
			float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
			EMISSION += srgb(vec3(1.0, 0.75, 0.25)) * (0.25 + fr * 0.9);
		}
	}
	ALBEDO = mix(ALBEDO, vec3(1.0), flash);
	EMISSION += vec3(1.0) * flash * 0.8;
}
