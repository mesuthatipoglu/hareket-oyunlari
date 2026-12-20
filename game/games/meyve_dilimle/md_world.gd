extends RefCounted
## Background of "Meyve Dilimle": a sunny fruit orchard on rolling hills. All static scenery is
## merged into three meshes (one draw call each): ground, scenery (hills, trees, fence, flowers,
## bushes) and clouds.

const SKY := preload("res://games/meyve_dilimle/md_sky.gdshader")
const GRASS := preload("res://games/meyve_dilimle/md_grass.gdshader")


class Geo:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()

	## Ellipsoid (smooth). col_fn(p_local_unit) can tint per vertex; bottom gets a little darker.
	func ellipsoid(center: Vector3, radii: Vector3, col: Color, seg := 14, ring := 9, wobble := 0.0, rng: RandomNumberGenerator = null) -> void:
		var base := v.size()
		var ph := rng.randf() * TAU if rng else 0.0
		for j in ring + 1:
			var phi := PI * j / ring
			for i in seg + 1:
				var th := TAU * i / seg
				var d := Vector3(sin(phi) * cos(th), -cos(phi), sin(phi) * sin(th))
				var w := 1.0 + wobble * sin(th * 3.0 + ph) * sin(phi * 2.0 + ph)
				var p := d * radii * w
				v.append(center + p)
				n.append((d / radii).normalized())
				var shade := 0.82 + 0.18 * (d.y * 0.5 + 0.5)
				c.append(Color(col.r * shade, col.g * shade, col.b * shade))
		for j in ring:
			for i in seg:
				var a := base + j * (seg + 1) + i
				var b := a + 1
				var cc := a + seg + 1
				var dd := cc + 1
				_tri(a, cc, b)
				_tri(b, cc, dd)

	func cylinder(base_p: Vector3, top_p: Vector3, r0: float, r1: float, col: Color, seg := 8) -> void:
		var axis := (top_p - base_p).normalized()
		var t1 := axis.cross(Vector3.FORWARD if absf(axis.z) < 0.9 else Vector3.RIGHT).normalized()
		var t2 := axis.cross(t1)
		var b0 := v.size()
		for k in 2:
			var cp := base_p if k == 0 else top_p
			var r := r0 if k == 0 else r1
			for i in seg + 1:
				var a := TAU * i / seg
				var d := t1 * cos(a) + t2 * sin(a)
				v.append(cp + d * r)
				n.append(d)
				c.append(col * (0.85 if k == 0 else 1.0))
		for i in seg:
			_tri(b0 + i, b0 + seg + 1 + i, b0 + i + 1)
			_tri(b0 + i + 1, b0 + seg + 1 + i, b0 + seg + 2 + i)

	func box(center: Vector3, half: Vector3, col: Color, rot_y := 0.0) -> void:
		var basis := Basis(Vector3.UP, rot_y)
		var faces := [
			[Vector3.RIGHT, Vector3.UP, Vector3.BACK], [Vector3.LEFT, Vector3.UP, Vector3.FORWARD],
			[Vector3.UP, Vector3.BACK, Vector3.RIGHT], [Vector3.DOWN, Vector3.FORWARD, Vector3.RIGHT],
			[Vector3.BACK, Vector3.UP, Vector3.LEFT], [Vector3.FORWARD, Vector3.UP, Vector3.RIGHT]]
		for f in faces:
			var nn: Vector3 = f[0]
			var a: Vector3 = f[1]
			var b: Vector3 = f[2]
			var b0 := v.size()
			for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var p: Vector3 = nn * (half * nn.abs()).length() + (a * (half * a.abs()).length()) * s.y + (b * (half * b.abs()).length()) * s.x
				v.append(center + basis * p)
				n.append(basis * nn)
				c.append(col * (1.0 if nn.y >= 0.0 else 0.7))
			_tri(b0, b0 + 1, b0 + 2)
			_tri(b0, b0 + 2, b0 + 3)

	func _tri(a: int, b: int, cc: int) -> void:
		var g := (v[b] - v[a]).cross(v[cc] - v[a])
		if g.length_squared() < 1e-12:
			return
		if g.dot(n[a] + n[b] + n[cc]) > 0.0:
			idx.append_array([a, cc, b])
		else:
			idx.append_array([a, b, cc])

	func commit() -> ArrayMesh:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_INDEX] = idx
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return m


## Builds the world under `root`; returns the camera. `light` = lighter version for slow PCs.
static func build(root: Node3D, light: bool) -> Camera3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	# --- environment
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = SKY
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.18
	env.adjustment_contrast = 1.04
	env.fog_enabled = true
	env.fog_light_color = Color("cfeaff")
	env.fog_density = 0.0011
	env.fog_aerial_perspective = 0.15
	env.fog_sky_affect = 0.0
	env.glow_enabled = not light
	env.glow_intensity = 0.35
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -32, 0)
	sun.light_energy = 1.55
	sun.light_color = Color("fff4e0")
	sun.shadow_enabled = not light
	sun.directional_shadow_max_distance = 70.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY
	root.add_child(sun)
	# --- camera
	var cam := Camera3D.new()
	cam.position = Vector3(0, 4.3, 13.5)
	cam.rotation_degrees = Vector3(2.0, 0, 0)
	cam.fov = 38.0
	cam.far = 400.0
	if not light:
		var attr := CameraAttributesPractical.new()
		attr.dof_blur_far_enabled = true
		attr.dof_blur_far_distance = 30.0
		attr.dof_blur_far_transition = 26.0
		attr.dof_blur_amount = 0.035
		cam.attributes = attr
	root.add_child(cam)
	# --- ground
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(500, 500)
	pm.subdivide_width = 4
	pm.subdivide_depth = 4
	ground.mesh = pm
	var gm := ShaderMaterial.new()
	gm.shader = GRASS
	ground.material_override = gm
	ground.position = Vector3(0, -0.6, -150)
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ground)
	# --- scenery
	var g := Geo.new()
	_hills(g, rng)
	_trees(g, rng)
	_fence(g)
	_flowers(g, rng)
	_bushes(g, rng)
	var scen := MeshInstance3D.new()
	scen.mesh = g.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.85
	mat.rim_enabled = true
	mat.rim = 0.12
	mat.rim_tint = 0.3
	scen.material_override = mat
	root.add_child(scen)
	# --- clouds
	var cg := Geo.new()
	for i in 9:
		var cx := rng.randf_range(-150.0, 150.0)
		var cy := rng.randf_range(26.0, 48.0)
		var cz := rng.randf_range(-190.0, -130.0)
		var sz := rng.randf_range(7.0, 13.0)
		for k in 6:
			var off := Vector3(rng.randf_range(-1.6, 1.6) * sz, rng.randf_range(-0.2, 0.4) * sz, rng.randf_range(-0.5, 0.5) * sz)
			var rr := sz * rng.randf_range(0.55, 0.95)
			cg.ellipsoid(Vector3(cx, cy, cz) + off, Vector3(rr * 1.3, rr * 0.75, rr), Color(1, 1, 1), 12, 8)
	var clouds := MeshInstance3D.new()
	clouds.mesh = cg.commit()
	var cmat := StandardMaterial3D.new()
	cmat.vertex_color_use_as_albedo = true
	cmat.vertex_color_is_srgb = true
	cmat.roughness = 1.0
	cmat.emission_enabled = true
	cmat.emission = Color(0.55, 0.6, 0.7)
	cmat.emission_energy_multiplier = 0.6
	clouds.material_override = cmat
	clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(clouds)
	return cam


static func _hills(g: Geo, rng: RandomNumberGenerator) -> void:
	var far := Color("8cc7a6")
	var mid := Color("7cc45e")
	var near := Color("8fd45a")
	for i in 6:
		var x := -170.0 + i * 68.0 + rng.randf_range(-20, 20)
		g.ellipsoid(Vector3(x, -40, -210), Vector3(rng.randf_range(60, 90), rng.randf_range(58, 72), 40), far, 20, 10, 0.03, rng)
	for i in 5:
		var x := -120.0 + i * 60.0 + rng.randf_range(-15, 15)
		g.ellipsoid(Vector3(x, -24, -120), Vector3(rng.randf_range(40, 60), rng.randf_range(30, 38), 30), mid, 20, 10, 0.03, rng)
	for s in [-1.0, 1.0]:
		g.ellipsoid(Vector3(s * 55.0, -26, -70), Vector3(45, 30, 28), near, 20, 10, 0.02, rng)


static func _tree(g: Geo, rng: RandomNumberGenerator, at: Vector3, size: float, fruit_col: Color) -> void:
	var trunk_h := size * 0.55
	g.cylinder(at + Vector3(0, -0.6, 0), at + Vector3(rng.randf_range(-0.2, 0.2) * size, trunk_h, 0), 0.16 * size, 0.1 * size, Color("7a5230"))
	var top := at + Vector3(0, trunk_h + size * 0.35, 0)
	var greens := [Color("3d9a35"), Color("4cae3f"), Color("5cc24a"), Color("45a33a")]
	var blobs := 5 + rng.randi() % 3
	var pts: Array[Vector3] = []
	for k in blobs:
		var off := Vector3(rng.randf_range(-0.55, 0.55), rng.randf_range(-0.25, 0.45), rng.randf_range(-0.4, 0.4)) * size
		var r := size * rng.randf_range(0.36, 0.5)
		g.ellipsoid(top + off, Vector3(r, r * 0.9, r), greens[k % greens.size()], 12, 8, 0.06, rng)
		pts.append(top + off)
	for k in 9:
		var p: Vector3 = pts[rng.randi() % pts.size()]
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 0.8), rng.randf_range(0.2, 1.0)).normalized()
		var fp := p + dir * size * 0.44
		g.ellipsoid(fp, Vector3.ONE * size * 0.075, fruit_col, 8, 6)


static func _trees(g: Geo, rng: RandomNumberGenerator) -> void:
	var fruit_cols := [Color("e8352f"), Color("ff9418"), Color("ffd23a"), Color("ff5e7e")]
	# side trees (keep the middle of the screen calm)
	var spots := [
		Vector3(-13.5, 0, -12), Vector3(-19, 0, -19), Vector3(-25, 0, -27),
		Vector3(13.5, 0, -13), Vector3(19.5, 0, -20), Vector3(26, 0, -28),
		Vector3(-14, 0, -46), Vector3(15, 0, -50), Vector3(-34, 0, -40), Vector3(34, 0, -42),
		Vector3(-6, 0, -70), Vector3(7, 0, -74), Vector3(-26, 0, -66), Vector3(27, 0, -68)]
	for i in spots.size():
		var at: Vector3 = spots[i]
		var size := rng.randf_range(3.2, 4.4) * (1.0 + maxf(0.0, -at.z - 30.0) * 0.012)
		_tree(g, rng, at, size, fruit_cols[i % fruit_cols.size()])


static func _fence(g: Geo) -> void:
	var wood := Color("c98f55")
	var z := -7.5
	var x := -40.0
	while x <= 40.0:
		g.box(Vector3(x, 0.1, z), Vector3(0.12, 0.75, 0.12), wood)
		x += 2.5
	for y in [0.25, 0.65]:
		g.box(Vector3(0, y, z + 0.13), Vector3(40.0, 0.07, 0.04), wood * 1.08)


static func _flowers(g: Geo, rng: RandomNumberGenerator) -> void:
	var cols := [Color("ffffff"), Color("ffe14d"), Color("ff7eb6"), Color("ff5a5a"), Color("b58cff")]
	for i in 170:
		var z := rng.randf_range(-6.5, -34.0)
		var x := rng.randf_range(-36.0, 36.0)
		var c: Color = cols[rng.randi() % cols.size()]
		g.ellipsoid(Vector3(x, -0.45, z), Vector3(0.16, 0.1, 0.16), c, 6, 4)


static func _bushes(g: Geo, rng: RandomNumberGenerator) -> void:
	for s in [-1.0, 1.0]:
		for k in 4:
			var at := Vector3(s * (8.2 + k * 1.3 + rng.randf_range(-0.3, 0.3)), -0.9 + rng.randf_range(0, 0.4), 2.5 + rng.randf_range(-1.0, 1.0))
			var r := rng.randf_range(1.0, 1.5)
			g.ellipsoid(at, Vector3(r * 1.2, r, r), Color("3f9b3c") if k % 2 == 0 else Color("4aad46"), 12, 8, 0.08, rng)
