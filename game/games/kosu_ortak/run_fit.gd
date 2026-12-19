class_name RunFit
extends RefCounted
## Helpers to size/centre imported models and to build small procedural meshes.

static var _scenes := {}


static func scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load(path)
	return _scenes[path]


## Merged AABB of all meshes below `n`, in the local space of `n` (n's own transform excluded).
static func aabb_of(n: Node3D, xf := Transform3D.IDENTITY) -> AABB:
	var res := AABB()
	var first := true
	var stack: Array = [[n, xf]]
	while not stack.is_empty():
		var it: Array = stack.pop_back()
		var node: Node3D = it[0]
		var t: Transform3D = it[1]
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var a: AABB = t * (node as MeshInstance3D).get_aabb()
			res = a if first else res.merge(a)
			first = false
		for c in node.get_children():
			if c is Node3D:
				stack.append([c, t * (c as Node3D).transform])
	return res


## Instance `path`, rotate by rot_y degrees, scale uniformly so that its extent along `axis`
## (0=x,1=y,2=z) equals `size`, centre it on x/z and put its bottom at y=0.
## The returned wrapper has meta "size" (Vector3 of the final extents).
static func model(path: String, axis: int, size: float, rot_y := 0.0) -> Node3D:
	var inst := scene(path).instantiate() as Node3D
	inst.rotation_degrees.y = rot_y
	var bb := aabb_of(inst, Transform3D(Basis.from_euler(Vector3(0, deg_to_rad(rot_y), 0)), Vector3.ZERO))
	var k := size / maxf(bb.size[axis], 0.0001)
	var root := Node3D.new()
	root.add_child(inst)
	inst.scale = Vector3.ONE * k
	var c := bb.get_center()
	inst.position = Vector3(-c.x * k, -bb.position.y * k, -c.z * k)
	root.set_meta("size", bb.size * k)
	return root


static func no_shadow(n: Node) -> void:
	var stack: Array = [n]
	while not stack.is_empty():
		var x: Node = stack.pop_back()
		if x is GeometryInstance3D:
			(x as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stack.append_array(x.get_children())


## Multiply every surface colour below `n` by `c` (materials are duplicated, originals untouched).
static func tint(n: Node, c: Color) -> void:
	var stack: Array = [n]
	while not stack.is_empty():
		var x: Node = stack.pop_back()
		if x is MeshInstance3D:
			var mi := x as MeshInstance3D
			for i in mi.mesh.get_surface_count():
				var m := mi.mesh.surface_get_material(i) as StandardMaterial3D
				if m != null:
					var d := m.duplicate() as StandardMaterial3D
					d.albedo_color = c
					mi.set_surface_override_material(i, d)
		stack.append_array(x.get_children())


static func mat(color: Color, emission := 0.0, rough := 0.7) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	return m


static func box(size: Vector3, m: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	return mi


static func cyl(r: float, h: float, m: Material, pos := Vector3.ZERO, seg := 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = seg
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = m
	mi.position = pos
	return mi


## Extruded star prism, facing +z, centred at the origin.
static func star_mesh(outer := 0.42, inner := 0.19, thick := 0.14) -> ArrayMesh:
	var pts: Array[Vector2] = []
	for i in 10:
		var a := -PI / 2.0 + i * PI / 5.0
		var r := outer if i % 2 == 0 else inner
		pts.append(Vector2(cos(a) * r, -sin(a) * r))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := thick * 0.5
	for i in 10:
		var a := pts[i]
		var b := pts[(i + 1) % 10]
		# front / back fans
		st.add_vertex(Vector3(0, 0, h)); st.add_vertex(Vector3(a.x, a.y, h)); st.add_vertex(Vector3(b.x, b.y, h))
		st.add_vertex(Vector3(0, 0, -h)); st.add_vertex(Vector3(b.x, b.y, -h)); st.add_vertex(Vector3(a.x, a.y, -h))
		# side
		st.add_vertex(Vector3(a.x, a.y, h)); st.add_vertex(Vector3(a.x, a.y, -h)); st.add_vertex(Vector3(b.x, b.y, -h))
		st.add_vertex(Vector3(a.x, a.y, h)); st.add_vertex(Vector3(b.x, b.y, -h)); st.add_vertex(Vector3(b.x, b.y, h))
	st.generate_normals()
	return st.commit()


## Wedge ramp: low edge at -z, high edge (height `h`) at +z. Two surfaces: 0 = slope, 1 = sides.
static func wedge_mesh(hw: float, hl: float, h: float) -> ArrayMesh:
	## Wedge ramp: low edge at +z (the player meets it first), high edge (height h) at -z.
	## Surface 0 = slope, surface 1 = back wall and sides.
	var a := Vector3(-hw, 0, hl)
	var b := Vector3(hw, 0, hl)
	var c := Vector3(hw, 0, -hl)
	var d := Vector3(-hw, 0, -hl)
	var e := Vector3(-hw, h, -hl)
	var f := Vector3(hw, h, -hl)
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_uv(Vector2(0, 0)); st.add_vertex(a)
	st.set_uv(Vector2(1, 0)); st.add_vertex(b)
	st.set_uv(Vector2(1, 1)); st.add_vertex(f)
	st.set_uv(Vector2(0, 0)); st.add_vertex(a)
	st.set_uv(Vector2(1, 1)); st.add_vertex(f)
	st.set_uv(Vector2(0, 1)); st.add_vertex(e)
	st.generate_normals()
	st.commit(mesh)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v: Vector3 in [c, d, e, c, e, f, a, d, e, b, f, c]:
		st.add_vertex(v)
	st.generate_normals()
	st.commit(mesh)
	return mesh
