extends RefCounted
## Procedural fruit meshes for "Meyve Dilimle": smooth, 1-3k triangles each, centred on the origin,
## about 1 unit radius (world size is set by the node scale).
##
## Vertex COLOR.r marks the part: 0 body, 0.25 stem, 0.5 leaf, 0.75 spike, 1.0 crown leaf.
## UV: body of revolution (angle around / 2π, height from bottom 0..1), banana (length, around),
## leaves/stems/spikes (along, across).
## profile() returns the body's largest radius per height band; the shader uses it to draw the
## inside of a cut fruit (rind, flesh, seeds) at the right place for any cut direction.

enum K { APPLE, ORANGE, WATERMELON, LEMON, KIWI, BANANA, STRAWBERRY, PEACH, PLUM, PEAR, PINEAPPLE, STAR, GOLD, ICE, SPIKY }

const PROF_N := 33
const SEG_T := 44
const SEG_P := 30
const P_BODY := 0.0
const P_STEM := 0.25
const P_LEAF := 0.5
const P_SPIKE := 0.75
const P_CROWN := 1.0

## Banana centre line (shared with the shader): arc of radius BAN_RC, angle span BAN_A, moved
## down by BAN_YOFF so the banana is centred.
const BAN_RC := 1.6
const BAN_A := 1.4
const BAN_R := 0.33

static var _meshes := {}
static var _profiles := {}
static var _ranges := {}
static var _radius := {}


static func mesh(kind: int) -> ArrayMesh:
	if not _meshes.has(kind):
		_build(kind)
	return _meshes[kind]


## Max body radius per height band (PROF_N values, bottom to top) and the height range.
static func profile(kind: int) -> PackedFloat32Array:
	if not _meshes.has(kind):
		_build(kind)
	return _profiles[kind]


static func y_range(kind: int) -> Vector2:
	if not _meshes.has(kind):
		_build(kind)
	return _ranges[kind]


## Bounding radius of the whole mesh (object units).
static func radius(kind: int) -> float:
	if not _meshes.has(kind):
		_build(kind)
	return _radius[kind]


static func ban_yoff() -> float:
	return BAN_RC * (1.0 - cos(BAN_A * 0.5)) * 0.5


static func star_lobe(theta: float) -> float:
	return 0.5 + 0.5 * pow(0.5 + 0.5 * cos(5.0 * theta), 1.6)


# ------------------------------------------------------------------------------------------
class Builder:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()

	## Parametric patch f(u, v) for u, v in 0..1, smooth normals by finite differences.
	## outward: sign check point (normals point away from it at the patch middle); null = keep.
	func patch(f: Callable, nu: int, nv: int, part: float, outward = null, uv_fn: Callable = Callable()) -> void:
		var base := v.size()
		var sign := 1.0
		if outward != null:
			var pm: Vector3 = f.call(0.25, 0.5)
			if _normal(f, 0.25, 0.5).dot(pm - (outward as Vector3)) < 0.0:
				sign = -1.0
		for j in nv + 1:
			for i in nu + 1:
				var uu := float(i) / nu
				var vv := float(j) / nv
				v.append(f.call(uu, vv))
				n.append(_normal(f, uu, vv) * sign)
				uv.append(uv_fn.call(uu, vv) if uv_fn.is_valid() else Vector2(uu, vv))
				col.append(Color(part, 0.0, 0.0, 1.0))
		for j in nv:
			for i in nu:
				var a := base + j * (nu + 1) + i
				var b := a + 1
				var c := a + nu + 1
				var d := c + 1
				tri(a, c, b)
				tri(b, c, d)

	func _normal(f: Callable, uu: float, vv: float) -> Vector3:
		var e := 0.002
		var u0 := uu
		var v0 := clampf(vv, 0.004, 0.996)
		var du: Vector3 = f.call(u0 + e, v0) - f.call(u0 - e, v0)
		var dv: Vector3 = f.call(u0, v0 + e) - f.call(u0, v0 - e)
		var nn := du.cross(dv)
		if nn.length_squared() < 1e-14:
			return Vector3.UP
		return nn.normalized()

	## Adds a triangle with Godot's front-face winding (clockwise seen from outside); skips
	## degenerate ones (at the poles).
	func tri(a: int, b: int, c: int) -> void:
		var g := (v[b] - v[a]).cross(v[c] - v[a])
		if g.length_squared() < 1e-12:
			return
		if g.dot(n[a] + n[b] + n[c]) > 0.0:
			idx.append_array([a, c, b])
		else:
			idx.append_array([a, b, c])

	## Flat-shaded triangle (own vertices).
	func flat(a: Vector3, b: Vector3, c: Vector3, part: float, center: Vector3) -> void:
		var g := (b - a).cross(c - a).normalized()
		if g.dot((a + b + c) / 3.0 - center) < 0.0:
			g = -g
		var i := v.size()
		for p in [a, b, c]:
			v.append(p)
			n.append(g)
			uv.append(Vector2(0.5, 0.5))
			col.append(Color(part, 0.0, 0.0, 1.0))
		tri(i, i + 1, i + 2)

	func commit() -> ArrayMesh:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_COLOR] = col
		arr[Mesh.ARRAY_INDEX] = idx
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return m


# ------------------------------------------------------------------------------------------
static func _dir(theta: float, phi: float) -> Vector3:
	return Vector3(sin(phi) * cos(theta), -cos(phi), sin(phi) * sin(theta))


## Body of revolution (with angle-dependent details) for each round fruit.
static func _shape(kind: int, theta: float, phi: float) -> Vector3:
	var d := _dir(theta, phi)
	var up := maxf(d.y, 0.0)
	var dn := maxf(-d.y, 0.0)
	var p := d
	match kind:
		K.APPLE, K.GOLD:
			var rad := 1.0 - 0.12 * dn * dn + 0.035 * cos(5.0 * theta) * dn * dn + 0.02 * cos(5.0 * theta + 0.6) * up
			p = Vector3(d.x * rad, d.y * 0.9, d.z * rad)
			p.y -= 0.32 * pow(up, 10.0)
			p.y += 0.17 * pow(dn, 14.0)
			p.y -= 0.03
		K.ORANGE:
			p = Vector3(d.x, d.y * 0.94, d.z)
			p.y -= 0.06 * pow(up, 40.0)
		K.WATERMELON:
			p = Vector3(d.x * 0.86, d.y * 1.13, d.z * 0.86)
		K.LEMON:
			p = Vector3(d.x * 0.76, d.y * (1.0 + 0.2 * pow(absf(d.y), 12.0)), d.z * 0.76)
		K.KIWI:
			p = Vector3(d.x * 0.78, d.y * 1.0, d.z * 0.72)
		K.STRAWBERRY:
			var rad := (0.58 + 0.44 * smoothstep(-1.0, 0.45, d.y)) * (1.0 + 0.03 * sin(3.0 * theta + 1.0) * dn)
			p = Vector3(d.x * rad, d.y * (1.12 if d.y < 0.0 else 0.5), d.z * rad)
			p.y += 0.25
		K.PEACH, K.PLUM:
			var cr := absf(wrapf(theta, -PI, PI))
			var depth := 0.06 if kind == K.PEACH else 0.035
			var rad := 1.0 - depth * exp(-cr * cr / 0.025) * sin(phi)
			var sy := 1.0 if kind == K.PEACH else 1.05
			var sx := 1.0 if kind == K.PEACH else 0.9
			p = Vector3(d.x * rad * sx, d.y * sy, d.z * rad * 0.94)
			p.y += 0.07 * pow(up, 6.0) - 0.1 * pow(up, 40.0)
			p.y += 0.08 * pow(dn, 20.0)
		K.PEAR:
			var rad := lerpf(1.0, 0.5, smoothstep(0.0, 0.95, d.y)) if d.y > 0.0 else 1.0
			p = Vector3(d.x * rad * 0.92, d.y * (1.5 if d.y > 0.0 else 0.88), d.z * rad * 0.92)
			p.y -= 0.12 * pow(up, 30.0)
			p.y -= 0.3
		K.PINEAPPLE:
			p = Vector3(d.x * 0.74, d.y * (1.0 if d.y < 0.0 else 0.92), d.z * 0.74)
			p.y -= 0.1
		K.STAR:
			var lobe := star_lobe(theta)
			p = Vector3(d.x * lobe * 0.88, d.y * 1.2, d.z * lobe * 0.88)
		K.SPIKY:
			p = d * 0.78
	return p


static func _uv_rev(u: float, v: float) -> Vector2:
	return Vector2(u, v)


static func _build(kind: int) -> void:
	var b := Builder.new()
	match kind:
		K.BANANA:
			_banana(b)
		K.ICE:
			_ice(b)
		_:
			b.patch(func(u: float, v: float) -> Vector3: return _shape(kind, u * TAU, v * PI),
				SEG_T, SEG_P, P_BODY, Vector3.ZERO)
			_extras(b, kind)
	var m := b.commit()
	_meshes[kind] = m
	# profile of the body: largest radius per height band
	var ymin := 1e9
	var ymax := -1e9
	var rmax := 0.0
	for i in b.v.size():
		rmax = maxf(rmax, b.v[i].length())
		if b.col[i].r < 0.1:
			ymin = minf(ymin, b.v[i].y)
			ymax = maxf(ymax, b.v[i].y)
	var prof := PackedFloat32Array()
	prof.resize(PROF_N)
	prof.fill(0.0)
	for i in b.v.size():
		if b.col[i].r > 0.1:
			continue
		var p := b.v[i]
		var r := Vector2(p.x, p.z).length()
		if kind == K.STAR:
			r /= star_lobe(atan2(p.z, p.x))
		var k := clampi(roundi((p.y - ymin) / maxf(ymax - ymin, 0.001) * (PROF_N - 1)), 0, PROF_N - 1)
		prof[k] = maxf(prof[k], r)
	# fill gaps
	for k in PROF_N:
		if prof[k] <= 0.0:
			var a := k - 1
			var c := k + 1
			while c < PROF_N and prof[c] <= 0.0:
				c += 1
			var pa := prof[a] if a >= 0 else 0.0
			var pc := prof[c] if c < PROF_N else 0.0
			prof[k] = maxf(pa, pc)
	_profiles[kind] = prof
	_ranges[kind] = Vector2(ymin, ymax)
	_radius[kind] = rmax


## Stems, leaves, sepals, crowns, spikes.
static func _extras(b: Builder, kind: int) -> void:
	match kind:
		K.APPLE, K.GOLD:
			var top := Vector3(0, 0.9 - 0.32 - 0.03, 0)
			_stem(b, top - Vector3(0, 0.08, 0), Vector3(0.12, 1.0, 0.05).normalized(), 0.42, 0.05)
			if kind == K.APPLE:
				_leaf(b, top + Vector3(0.03, 0.2, 0), Vector3(1.0, 0.45, 0.3).normalized(), Vector3(0, 0.3, -1).normalized(), 0.62, 0.24, 0.12)
		K.ORANGE:
			for i in 5:
				var a := i * TAU / 5.0
				var dir := Vector3(cos(a), 0.1, sin(a))
				_leaf(b, Vector3(0, 0.88, 0), dir, Vector3.UP, 0.16, 0.06, 0.0)
			_stem(b, Vector3(0, 0.84, 0), Vector3.UP, 0.07, 0.035)
		K.WATERMELON:
			_stem(b, Vector3(0, 1.08, 0), Vector3(0.2, 1.0, 0).normalized(), 0.12, 0.05)
		K.STRAWBERRY:
			for i in 7:
				var a := i * TAU / 7.0 + 0.2
				var dir := Vector3(cos(a), 0.18, sin(a))
				_leaf(b, Vector3(0, 0.76, 0), dir, Vector3.UP, 0.5, 0.15, -0.12)
			_stem(b, Vector3(0, 0.72, 0), Vector3(0.1, 1.0, 0).normalized(), 0.28, 0.045)
		K.PEACH:
			_stem(b, Vector3(0, 1.0, 0), Vector3(0.1, 1.0, 0).normalized(), 0.14, 0.04)
			_leaf(b, Vector3(0.02, 1.1, 0), Vector3(-1.0, 0.35, 0.4).normalized(), Vector3(0, 0.3, 1).normalized(), 0.7, 0.2, 0.1)
		K.PLUM:
			_stem(b, Vector3(0, 0.96, 0), Vector3(-0.15, 1.0, 0).normalized(), 0.25, 0.03)
		K.PEAR:
			_stem(b, Vector3(0, 1.1, 0), Vector3(0.25, 1.0, 0).normalized(), 0.4, 0.045)
			_leaf(b, Vector3(0.07, 1.36, 0), Vector3(1.0, 0.6, -0.2).normalized(), Vector3(0, 0.2, 1).normalized(), 0.55, 0.2, 0.1)
		K.PINEAPPLE:
			for i in 14:
				var a := i * TAU / 7.0 + (0.22 if i >= 7 else 0.0)
				var ring := 1.0 if i < 7 else 0.55
				var dir := Vector3(cos(a) * ring * 0.55, 1.0, sin(a) * ring * 0.55).normalized()
				var side := Vector3(-sin(a), 0, cos(a))
				var len := 0.72 if i < 7 else 0.92
				_crown_leaf(b, Vector3(0, 0.78, 0), dir, side, len, 0.12)
		K.STAR:
			_stem(b, Vector3(0, 1.15, 0), Vector3.UP, 0.12, 0.04)
		K.SPIKY:
			var cnt := 18
			for i in cnt:
				# Fibonacci sphere directions
				var y := 1.0 - (i + 0.5) / cnt * 2.0
				var r := sqrt(1.0 - y * y)
				var a := i * 2.39996
				var dir := Vector3(cos(a) * r, y, sin(a) * r)
				_spike(b, dir * 0.7, dir, 0.6, 0.2)


static func _frame(dir: Vector3) -> Array[Vector3]:
	var t1 := dir.cross(Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT).normalized()
	var t2 := dir.cross(t1).normalized()
	return [t1, t2]


static func _stem(b: Builder, base: Vector3, dir: Vector3, length: float, r: float) -> void:
	var fr := _frame(dir)
	var bend := fr[0] * 0.25 * length
	b.patch(func(u: float, v: float) -> Vector3:
		var a := u * TAU
		var c := base + dir * length * v + bend * v * v
		var rr := r * (1.0 - 0.3 * v) * (1.0 + 0.4 * pow(v, 8.0))
		return c + (fr[0] * cos(a) + fr[1] * sin(a)) * rr, 8, 4, P_STEM, base)
	# cap
	var top := base + dir * length + bend
	var tip := top + dir * r * 0.4
	for i in 8:
		var a0 := i * TAU / 8.0
		var a1 := (i + 1) * TAU / 8.0
		var rr := r * 0.7 * 1.4
		b.flat(top + (fr[0] * cos(a0) + fr[1] * sin(a0)) * rr, top + (fr[0] * cos(a1) + fr[1] * sin(a1)) * rr, tip, P_STEM, top - dir)


## Leaf: length along dir, width across `side` x dir, normal ~ face; curl lifts the tip.
static func _leaf(b: Builder, base: Vector3, dir: Vector3, face: Vector3, length: float, width: float, curl: float) -> void:
	var across := dir.cross(face).normalized()
	var nrm := across.cross(dir).normalized()
	b.patch(func(u: float, v: float) -> Vector3:
		var w := width * pow(sin(PI * clampf(u, 0.0, 1.0)), 0.75) * (1.0 - 0.25 * u)
		var x := (v * 2.0 - 1.0)
		return base + dir * length * u + across * x * w + nrm * (curl * u * u + absf(x) * w * 0.35), 10, 4, P_LEAF, null,
		func(u: float, v: float) -> Vector2: return Vector2(u, v))


static func _crown_leaf(b: Builder, base: Vector3, dir: Vector3, side: Vector3, length: float, width: float) -> void:
	var out := Vector3(dir.x, 0, dir.z).normalized() if Vector2(dir.x, dir.z).length() > 0.01 else side.cross(Vector3.UP)
	b.patch(func(u: float, v: float) -> Vector3:
		var w := width * (1.0 - u) * smoothstep(0.0, 0.15, u + 0.05)
		var x := (v * 2.0 - 1.0)
		return base + dir * length * u + out * length * 0.45 * u * u + side * x * w + Vector3.UP * absf(x) * w * 0.4, 8, 3, P_CROWN, null,
		func(u: float, v: float) -> Vector2: return Vector2(u, v))


static func _spike(b: Builder, base: Vector3, dir: Vector3, length: float, r: float) -> void:
	var fr := _frame(dir)
	b.patch(func(u: float, v: float) -> Vector3:
		var a := u * TAU
		var rr := r * pow(1.0 - v, 1.3)
		return base + dir * length * v + (fr[0] * cos(a) + fr[1] * sin(a)) * rr, 10, 5, P_SPIKE, base - dir,
		func(u: float, v: float) -> Vector2: return Vector2(v, u))


static func _banana(b: Builder) -> void:
	var yoff := ban_yoff()
	var f := func(u: float, v: float) -> Vector3:
		var a := lerpf(-BAN_A * 0.5, BAN_A * 0.5, u)
		var c := Vector3(BAN_RC * sin(a), BAN_RC * (1.0 - cos(a)) - yoff, 0.0)
		var nrm := Vector3(-sin(a), cos(a), 0.0)
		var r := _ban_radius(u)
		var be := v * TAU
		# slightly pentagonal section (banana ridges)
		var seg := TAU / 5.0
		var m := fposmod(be, seg) - seg * 0.5
		var poly := cos(PI / 5.0) / cos(m)
		var rr := r * lerpf(1.0, poly, 0.55) * (1.0 - 0.06 * cos(be))
		return c + (nrm * cos(be) + Vector3.BACK * sin(be)) * rr
	b.patch(f, 34, 14, P_BODY, null, func(u: float, v: float) -> Vector2: return Vector2(u, v))
	# fix orientation: normals must point away from the centre line
	var c0 := Vector3(0, -yoff, 0)
	var top: Vector3 = f.call(0.5, 0.0)
	var k := b.v.find(top)
	if k >= 0 and b.n[k].dot(top - c0) < 0.0:
		for i in b.n.size():
			b.n[i] = -b.n[i]
		var idx := b.idx
		for t in idx.size() / 3:
			var tmp := idx[t * 3 + 1]
			idx[t * 3 + 1] = idx[t * 3 + 2]
			idx[t * 3 + 2] = tmp
		b.idx = idx
	# mark the stem end
	for i in b.v.size():
		if b.uv[i].x > 0.9:
			b.col[i] = Color(P_STEM, 0, 0, 1)


## Banana tube radius along its length (u 0 = tip, 1 = stem).
static func _ban_radius(u: float) -> float:
	var s := clampf(u / 0.9, 0.0, 1.0)
	var r := BAN_R * pow(sin(PI * clampf(s, 0.0, 1.0)), 0.55)
	if u > 0.5:
		r = maxf(r, 0.075)
	return maxf(r, 0.035)


static func _ice(b: Builder) -> void:
	# icosahedron, subdivided once, jittered -> a sparkling crystal
	var t := (1.0 + sqrt(5.0)) / 2.0
	var verts: Array[Vector3] = [
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	var faces := [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4],
		[11, 10, 2], [10, 7, 6], [7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
		[4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var cache := {}
	var mid := func(a: Vector3, c: Vector3) -> Vector3:
		var key := (a + c) * 0.5
		if not cache.has(key):
			cache[key] = key.normalized() * rng.randf_range(0.92, 1.04)
		return cache[key]
	var jit := {}
	for f in faces:
		var a: Vector3 = verts[f[0]].normalized()
		var c: Vector3 = verts[f[1]].normalized()
		var e: Vector3 = verts[f[2]].normalized()
		for p in [a, c, e]:
			if not jit.has(p):
				jit[p] = p * rng.randf_range(0.95, 1.08)
		var ab: Vector3 = mid.call(a, c)
		var bc: Vector3 = mid.call(c, e)
		var ca: Vector3 = mid.call(e, a)
		var ja: Vector3 = jit[a]
		var jc: Vector3 = jit[c]
		var je: Vector3 = jit[e]
		b.flat(ja * 0.9, ab * 0.9, ca * 0.9, P_BODY, Vector3.ZERO)
		b.flat(ab * 0.9, jc * 0.9, bc * 0.9, P_BODY, Vector3.ZERO)
		b.flat(ca * 0.9, bc * 0.9, je * 0.9, P_BODY, Vector3.ZERO)
		b.flat(ab * 0.9, bc * 0.9, ca * 0.9, P_BODY, Vector3.ZERO)
