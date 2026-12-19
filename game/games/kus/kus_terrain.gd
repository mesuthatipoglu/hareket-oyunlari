extends Node3D
## Endless rolling landscape: 4 recycled chunks (identical periodic ground mesh + MultiMesh scenery),
## river, distant mountains. The bird flies along -Z.

const P := 96.0
const NK := "res://assets/kenney/nature-kit/"
const SLOTS := 4

static var _mesh_cache := {}

var _ground_mesh: ArrayMesh
var _water_mesh: ArrayMesh
var _chunks: Array[Node3D] = []
var _chunk_idx: Array[int] = []
var _kinds: Array[Dictionary] = []
var seed_base := 1
var mountains: Node3D


static func river_x(z: float) -> float:
	return -10.0 + 5.5 * sin(TAU * z / P + 0.6)


static func ground_h(x: float, z: float) -> float:
	var ax := absf(x)
	var k := smoothstep(7.0, 30.0, ax)
	var zz := TAU * z / P
	var hill := (sin(zz + x * 0.09) * 0.5 + 0.5) * 6.0 + (sin(zz * 2.0 + x * 0.21 + 1.3) * 0.5 + 0.5) * 3.5
	var h := k * hill + 0.22 * sin(x * 0.45 + zz * 3.0) * (1.0 - k * 0.5)
	var d := absf(x - river_x(z))
	h -= 1.15 * (1.0 - smoothstep(0.0, 4.2, d))
	return h


static func mesh_of(path: String) -> Mesh:
	if _mesh_cache.has(path):
		return _mesh_cache[path]
	var m: Mesh = null
	var scene: Node = (load(path) as PackedScene).instantiate()
	var stack: Array[Node] = [scene]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			m = (n as MeshInstance3D).mesh
			break
		stack.append_array(n.get_children())
	scene.free()
	if m != null:
		# The kit's "green" is turquoise; make leaves and grass properly green.
		for i in m.get_surface_count():
			var mat := m.surface_get_material(i) as StandardMaterial3D
			if mat != null and mat.albedo_color.b > 0.7 and mat.albedo_color.g > 0.8 and mat.albedo_color.r < 0.6:
				var nm := mat.duplicate() as StandardMaterial3D
				nm.albedo_color = Color(0.20, 0.62, 0.12) if mat.albedo_color.g > 0.85 else Color(0.14, 0.50, 0.10)
				m.surface_set_material(i, nm)
	_mesh_cache[path] = m
	return m


func _ready() -> void:
	_build_meshes()
	var spec := [
		# [file, max count, side(0 corridor / 1 outer), x_min, x_max, scale_min, scale_max, shadows]
		["tree_default", 16, 1, 10.0, 70.0, 2.4, 3.8, true],
		["tree_oak", 14, 1, 10.0, 70.0, 2.6, 4.0, true],
		["tree_pineTallA", 18, 1, 12.0, 75.0, 3.0, 5.0, true],
		["tree_fat", 10, 1, 9.0, 60.0, 2.8, 4.0, true],
		["tree_simple", 12, 1, 14.0, 80.0, 3.4, 5.2, true],
		["plant_bush", 14, 0, 2.5, 14.0, 2.4, 4.0, false],
		["flower_yellowA", 22, 0, 2.0, 16.0, 3.0, 4.5, false],
		["flower_redA", 22, 0, 2.0, 16.0, 3.0, 4.5, false],
		["flower_purpleA", 16, 0, 2.0, 16.0, 3.0, 4.5, false],
		["rock_largeA", 6, 0, 5.0, 40.0, 2.0, 4.5, false],
	]
	for sp: Array in spec:
		_kinds.append({"file": sp[0], "max": sp[1], "outer": sp[2] == 1, "xmin": sp[3], "xmax": sp[4],
				"smin": sp[5], "smax": sp[6], "shadow": sp[7]})
	for i in SLOTS:
		var c := Node3D.new()
		add_child(c)
		var g := MeshInstance3D.new()
		g.mesh = _ground_mesh
		var gm := StandardMaterial3D.new()
		gm.vertex_color_use_as_albedo = true
		gm.roughness = 1.0
		gm.metallic_specular = 0.0
		g.material_override = gm
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.add_child(g)
		var w := MeshInstance3D.new()
		w.mesh = _water_mesh
		var wm := StandardMaterial3D.new()
		wm.albedo_color = Color("55c8f2")
		wm.roughness = 0.12
		wm.metallic = 0.0
		wm.metallic_specular = 0.9
		wm.emission_enabled = true
		wm.emission = Color("2f9fd8")
		wm.emission_energy_multiplier = 0.35
		w.material_override = wm
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.add_child(w)
		for kd in _kinds:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh_of(NK + (kd["file"] as String) + ".glb")
			mm.instance_count = kd["max"]
			mm.visible_instance_count = 0
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if kd["shadow"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.name = kd["file"]
			c.add_child(mmi)
		_chunks.append(c)
		_chunk_idx.append(-999)
	_build_mountains()


func _build_meshes() -> void:
	# ground: non-uniform x grid (fine near the flight corridor)
	var xs: Array[float] = []
	var x := -78.0
	while x < -26.0:
		xs.append(x)
		x += 6.5
	x = -26.0
	while x <= 26.0:
		xs.append(x)
		x += 2.0
	x = 32.0
	while x <= 78.0:
		xs.append(x)
		x += 6.5
	var nz := 32
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var verts: Array[Vector3] = []
	var cols: Array[Color] = []
	var nors: Array[Vector3] = []
	for iz in nz + 1:
		var z := -P * float(iz) / float(nz)
		for ix in xs.size():
			var xx := xs[ix]
			var h := ground_h(xx, z)
			verts.append(Vector3(xx, h, z))
			var e := 0.6
			var n := Vector3(ground_h(xx - e, z) - ground_h(xx + e, z), 2.0 * e, ground_h(xx, z + e) - ground_h(xx, z - e)).normalized()
			nors.append(n)
			cols.append(_ground_color(xx, z, h))
	var w := xs.size()
	for iz in nz:
		for ix in w - 1:
			var a := iz * w + ix
			var b := a + 1
			var c := a + w
			var d := c + 1
			for t in [a, c, b, b, c, d]:
				st.set_color(cols[t])
				st.set_normal(nors[t])
				st.add_vertex(verts[t])
	_ground_mesh = st.commit()
	# water strip following the river
	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nzw := 48
	for iz in nzw:
		var z0 := -P * float(iz) / float(nzw)
		var z1 := -P * float(iz + 1) / float(nzw)
		var x0 := river_x(z0)
		var x1 := river_x(z1)
		var hw := 3.4
		var y := -0.28
		for v in [Vector3(x0 - hw, y, z0), Vector3(x1 - hw, y, z1), Vector3(x0 + hw, y, z0),
				Vector3(x0 + hw, y, z0), Vector3(x1 - hw, y, z1), Vector3(x1 + hw, y, z1)]:
			st2.set_normal(Vector3.UP)
			st2.add_vertex(v)
	_water_mesh = st2.commit()


func _ground_color(x: float, z: float, h: float) -> Color:
	var zz := TAU * z / P
	var patch := sin(x * 0.11 + zz * 2.0) * 0.5 + sin(x * 0.047 - zz * 3.0 + 2.0) * 0.5
	var g := Color("6fcf4a").lerp(Color("4fae3c"), clampf(patch * 0.5 + 0.5, 0.0, 1.0))
	g = g.lerp(Color("92d84f"), smoothstep(-0.2, 0.9, patch) * 0.3)
	var d := absf(x - river_x(z))
	g = g.lerp(Color("d8c47e"), 1.0 - smoothstep(2.4, 5.0, d))
	g = g.lerp(Color("3f9f48"), smoothstep(5.0, 10.0, h) * 0.6)
	return g


func _build_mountains() -> void:
	mountains = Node3D.new()
	add_child(mountains)
	var layers := [[0.0, 330.0, Color("a9c6e6"), 70.0, 1.0], [1.0, 280.0, Color("86abd8"), 46.0, 2.0]]
	for L: Array in layers:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n := 28
		var rng := RandomNumberGenerator.new()
		rng.seed = 77 + int(L[0])
		var width := 900.0
		var pts: Array[Vector2] = []
		for i in n + 1:
			var px := -width * 0.5 + width * float(i) / float(n)
			var py := float(L[3]) * (0.45 + 0.55 * rng.randf()) * (1.0 if i % 2 == 1 else 0.35)
			pts.append(Vector2(px, py))
		var col: Color = L[2]
		for i in n:
			var a := pts[i]
			var b := pts[i + 1]
			var base := -20.0
			for v: Array in [[a.x, base, col.darkened(0.0)], [b.x, base, col], [a.x, a.y, col.lightened(0.15)],
					[a.x, a.y, col.lightened(0.15)], [b.x, base, col], [b.x, b.y, col.lightened(0.15)]]:
				st.set_color(v[2])
				st.set_normal(Vector3(0, 0, 1))
				st.add_vertex(Vector3(v[0], v[1], 0.0))
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = m
		mi.position = Vector3(0, 0, -float(L[1]))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mountains.add_child(mi)


## Keep chunks around the bird (distance travelled `s`).
func reset(seed_v: int) -> void:
	seed_base = seed_v
	for i in _chunk_idx.size():
		_chunk_idx[i] = -999


func update_chunks(s: float) -> void:
	var cur := int(floor(s / P))
	for c in range(cur - 1, cur + SLOTS - 1):
		var slot := posmod(c, SLOTS)
		if _chunk_idx[slot] != c:
			_chunk_idx[slot] = c
			_chunks[slot].position = Vector3(0, 0, -float(c) * P)
			_populate(_chunks[slot], c)


func follow(cam_pos: Vector3) -> void:
	mountains.position = Vector3(cam_pos.x * 0.9, 0.0, cam_pos.z)


func _populate(chunk: Node3D, idx: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_base * 100003 + idx * 7919
	var ki := 0
	for child in chunk.get_children():
		if not (child is MultiMeshInstance3D):
			continue
		var kd := _kinds[ki]
		ki += 1
		var mm := (child as MultiMeshInstance3D).multimesh
		var n := 0
		var tries := 0
		while n < int(kd["max"]) and tries < int(kd["max"]) * 3:
			tries += 1
			var xx := rng.randf_range(kd["xmin"], kd["xmax"]) * (1.0 if rng.randf() < 0.5 else -1.0)
			var zz := -rng.randf() * P
			if absf(xx - river_x(zz)) < 5.0 and not (kd["file"] as String).begins_with("rock"):
				continue
			if rng.randf() < 0.25 and not kd["outer"]:
				continue
			var sc := rng.randf_range(kd["smin"], kd["smax"])
			var pos := Vector3(xx, ground_h(xx, zz) - 0.05, zz)
			var bas := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc)
			mm.set_instance_transform(n, Transform3D(bas, pos))
			n += 1
		mm.visible_instance_count = n
