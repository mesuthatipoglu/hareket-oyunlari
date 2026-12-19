extends Node3D
## Stylised low-poly bird built from primitives. Faces -Z. Wings are driven by the child's real arms.

const BODY := Color("2a9ef0")
const BODY_DARK := Color("1565c0")
const BELLY := Color("fff6e0")
const WING_IN := Color("35aef5")
const WING_OUT := Color("0f55b8")
const BEAK := Color("ffb02e")
const CHEEK := Color("ff8fa8")

var wing_pivot_l: Node3D
var wing_pivot_r: Node3D
var wing_tip_l: Node3D
var wing_tip_r: Node3D
var body_root: Node3D
var head: Node3D
var tail: Node3D
## Target wing angles (radians, positive = up).
var arm_l := 0.0
var arm_r := 0.0
var _a_l := 0.0
var _a_r := 0.0
var _tip_l := 0.0
var _tip_r := 0.0
var _t := 0.0
## Used by buddies and menu icon: drive wings by a sine instead of arms.
var auto_flap_hz := 0.0
var sneeze_t := 0.0


static func _mat(color := Color.WHITE, vertex := false, rough := 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.vertex_color_use_as_albedo = vertex
	m.roughness = rough
	m.metallic_specular = 0.3
	if vertex:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## Flat prism from a convex-ish 2D outline in the XZ plane, with vertex colours (root -> tip).
static func prism(points: PackedVector2Array, thick: float, c_root: Color, c_tip: Color, x_max: float) -> ArrayMesh:
	var idx := Geometry2D.triangulate_polygon(points)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := points.size()
	var hy := thick * 0.5
	for pass_i in 2:
		var y := hy if pass_i == 0 else -hy
		for k in range(0, idx.size(), 3):
			var tri := [idx[k], idx[k + 1], idx[k + 2]]
			if pass_i == 1:
				tri = [idx[k], idx[k + 2], idx[k + 1]]
			for v: int in tri:
				var p := points[v]
				var f := clampf(absf(p.x) / maxf(x_max, 0.001), 0.0, 1.0)
				st.set_color(c_root.lerp(c_tip, f) * (1.0 if pass_i == 0 else 0.82))
				st.add_vertex(Vector3(p.x, y, p.y))
	for i in n:
		var a := points[i]
		var b := points[(i + 1) % n]
		var fa := clampf(absf(a.x) / maxf(x_max, 0.001), 0.0, 1.0)
		var fb := clampf(absf(b.x) / maxf(x_max, 0.001), 0.0, 1.0)
		var ca := c_root.lerp(c_tip, fa) * 0.9
		var cb := c_root.lerp(c_tip, fb) * 0.9
		var va := Vector3(a.x, hy, a.y)
		var vb := Vector3(b.x, hy, b.y)
		var vc := Vector3(b.x, -hy, b.y)
		var vd := Vector3(a.x, -hy, a.y)
		for q in [[va, ca], [vb, cb], [vc, cb], [va, ca], [vc, cb], [vd, ca]]:
			st.set_color(q[1])
			st.add_vertex(q[0])
	st.generate_normals()
	return st.commit()


func _sphere(parent: Node3D, pos: Vector3, scl: Vector3, color: Color, radius := 0.5, rad_seg := 14, rings := 8) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = rad_seg
	sm.rings = rings
	mi.mesh = sm
	mi.material_override = _mat(color)
	mi.position = pos
	mi.scale = scl
	parent.add_child(mi)
	return mi


func _build_wing(side: float) -> Array:
	# inner part (root -> elbow), outer part (elbow -> tip). Outline in XZ (x outward, z = back).
	var s := side
	var inner := PackedVector2Array([Vector2(0, -0.5), Vector2(0.55 * s, -0.58), Vector2(1.15 * s, -0.42),
			Vector2(1.2 * s, 0.55), Vector2(0.7 * s, 0.9), Vector2(0, 0.75)])
	var outer := PackedVector2Array([Vector2(0, -0.42), Vector2(0.7 * s, -0.12), Vector2(1.35 * s, 0.4),
			Vector2(1.5 * s, 1.15), Vector2(0.8 * s, 0.92), Vector2(0, 0.55)])
	if side < 0:
		inner.reverse()
		outer.reverse()
	var pivot := Node3D.new()
	pivot.position = Vector3(0.30 * s, 0.1, 0.02)
	var mi := MeshInstance3D.new()
	mi.mesh = prism(inner, 0.07, WING_IN, WING_IN.lerp(WING_OUT, 0.35), 1.2)
	mi.material_override = _mat(Color.WHITE, true)
	pivot.add_child(mi)
	var tip := Node3D.new()
	tip.position = Vector3(1.12 * s, 0.0, 0.0)
	var mo := MeshInstance3D.new()
	mo.mesh = prism(outer, 0.06, WING_OUT.lerp(WING_IN, 0.3), WING_OUT, 1.5)
	mo.material_override = _mat(Color.WHITE, true)
	tip.add_child(mo)
	pivot.add_child(tip)
	return [pivot, tip]


func _init() -> void:
	body_root = Node3D.new()
	add_child(body_root)
	# body
	_sphere(body_root, Vector3(0, 0, 0.05), Vector3(0.95, 0.9, 1.35), BODY, 0.5)
	_sphere(body_root, Vector3(0, -0.12, -0.08), Vector3(0.78, 0.66, 1.05), BELLY, 0.5)
	# head
	head = Node3D.new()
	head.position = Vector3(0, 0.34, -0.5)
	body_root.add_child(head)
	_sphere(head, Vector3.ZERO, Vector3(1, 0.95, 1), BODY, 0.36, 16, 10)
	# beak
	var beak := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = 0.11
	cm.height = 0.3
	cm.radial_segments = 8
	cm.rings = 1
	beak.mesh = cm
	beak.material_override = _mat(BEAK)
	beak.rotation_degrees = Vector3(-90, 0, 0)
	beak.position = Vector3(0, -0.04, -0.4)
	head.add_child(beak)
	for sx: float in [-1.0, 1.0]:
		_sphere(head, Vector3(sx * 0.16, 0.07, -0.27), Vector3.ONE, Color.WHITE, 0.1, 10, 6)
		_sphere(head, Vector3(sx * 0.17, 0.07, -0.34), Vector3.ONE, Color("1a1a3a"), 0.06, 8, 5)
		_sphere(head, Vector3(sx * 0.27, -0.08, -0.2), Vector3(1, 0.7, 0.6), CHEEK, 0.09, 8, 5)
	# crest
	for i in 3:
		var cr := MeshInstance3D.new()
		var cc := CylinderMesh.new()
		cc.top_radius = 0.0
		cc.bottom_radius = 0.06
		cc.height = 0.28 - absf(i - 1) * 0.06
		cc.radial_segments = 6
		cc.rings = 1
		cr.mesh = cc
		cr.material_override = _mat(BODY_DARK)
		cr.position = Vector3((i - 1) * 0.09, 0.34, 0.02 + absf(i - 1) * 0.04)
		cr.rotation_degrees = Vector3(18 - absf(i - 1) * 6, 0, (i - 1) * -18)
		head.add_child(cr)
	# tail fan
	tail = Node3D.new()
	tail.position = Vector3(0, 0.0, 0.6)
	body_root.add_child(tail)
	for i in 3:
		var pts := PackedVector2Array([Vector2(-0.07, 0), Vector2(0.07, 0), Vector2(0.14, 0.75), Vector2(0, 0.88), Vector2(-0.14, 0.75)])
		var tm := MeshInstance3D.new()
		tm.mesh = prism(pts, 0.05, BODY_DARK, WING_OUT.lerp(BEAK, 0.15 if i == 1 else 0.0), 0.2)
		tm.material_override = _mat(Color.WHITE, true)
		tm.rotation_degrees = Vector3(-8, (i - 1) * 22, 0)
		tail.add_child(tm)
	# feet tucked
	for sx: float in [-1.0, 1.0]:
		_sphere(body_root, Vector3(sx * 0.15, -0.38, 0.15), Vector3(0.8, 0.5, 1.4), BEAK, 0.1, 8, 5)
	# wings
	var wl := _build_wing(-1.0)
	var wr := _build_wing(1.0)
	wing_pivot_l = wl[0]
	wing_tip_l = wl[1]
	wing_pivot_r = wr[0]
	wing_tip_r = wr[1]
	body_root.add_child(wing_pivot_l)
	body_root.add_child(wing_pivot_r)
	for n in find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## Wing angle for an arm pointing from shoulder to wrist (dx sideways, dy up), radians.
static func wing_angle_from_arm(dx: float, dy: float) -> float:
	var ang := atan2(dy, absf(dx) + 0.04)
	return clampf(ang * (0.3 if ang < 0.0 else 0.95), -0.5, 1.25)


func set_arms(left: float, right: float) -> void:
	arm_l = left
	arm_r = right


func sneeze() -> void:
	sneeze_t = 0.6


func _process(dt: float) -> void:
	_t += dt
	if auto_flap_hz > 0.0:
		var a := sin(_t * TAU * auto_flap_hz) * 0.75 + 0.1
		arm_l = a
		arm_r = a
	var k := clampf(dt * 22.0, 0.0, 1.0)
	_a_l = lerpf(_a_l, arm_l, k)
	_a_r = lerpf(_a_r, arm_r, k)
	# outer wing lags behind the inner one: a feathery bend
	_tip_l = lerpf(_tip_l, _a_l * 0.45 - (arm_l - _a_l) * 0.5, clampf(dt * 14.0, 0.0, 1.0))
	_tip_r = lerpf(_tip_r, _a_r * 0.45 - (arm_r - _a_r) * 0.5, clampf(dt * 14.0, 0.0, 1.0))
	wing_pivot_l.rotation.z = -_a_l
	wing_pivot_r.rotation.z = _a_r
	wing_tip_l.rotation.z = -_tip_l
	wing_tip_r.rotation.z = _tip_r
	tail.rotation.x = -0.15 + (_a_l + _a_r) * -0.08
	if sneeze_t > 0.0:
		sneeze_t -= dt
		var p := 1.0 - sneeze_t / 0.6
		head.rotation.x = sin(p * PI) * 0.7
		body_root.scale = Vector3.ONE * (1.0 + sin(p * PI * 2.0) * 0.08)
	else:
		head.rotation.x = lerpf(head.rotation.x, 0.0, k)
		body_root.scale = body_root.scale.lerp(Vector3.ONE, k)
