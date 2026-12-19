class_name SekilFigure
extends Node3D
## The player as a chubby cartoon mannequin driven by the filtered joints (2.5D: the child's
## lateral/vertical movement is shown, depth is ignored). Limbs can glow green when they match.

const HEIGHT := 1.7
const LEN := {"torso": 0.3, "shoulders": 0.38, "ua": 0.27, "fa": 0.25, "th": 0.4, "sh": 0.4}
var shirt := Color("ff8a3d")
var pants := Color("3fa9f5")
var skin := Color("ffd2a1")
var hat := Color("ff5d8f")

var _parts: Dictionary = {}     # name -> MeshInstance3D
var _mats: Dictionary = {}      # name -> StandardMaterial3D
var _groups := {"arm_l": ["ua_l", "fa_l", "hand_l"], "arm_r": ["ua_r", "fa_r", "hand_r"],
	"legs": ["th_l", "sh_l", "th_r", "sh_r", "foot_l", "foot_r"], "torso": ["torso", "pelvis"]}
var _base_col := {}
var _glow := {"arm_l": 0.0, "arm_r": 0.0, "legs": 0.0, "torso": 0.0}
var _glow_target := {"arm_l": 0.0, "arm_r": 0.0, "legs": 0.0, "torso": 0.0}
var all_glow := 0.0
var _head: Node3D
var _smile: Node3D
var _fx_scale := 1.0
var cam_node: Node3D


func _ready() -> void:
	_add("torso", CapsuleMesh.new(), shirt, 0.23)
	_add("pelvis", SphereMesh.new(), pants, 0.2)
	for s: String in ["l", "r"]:
		_add("ua_" + s, CapsuleMesh.new(), shirt, 0.085)
		_add("fa_" + s, CapsuleMesh.new(), skin, 0.075)
		_add("hand_" + s, SphereMesh.new(), skin, 0.105)
		_add("th_" + s, CapsuleMesh.new(), pants, 0.105)
		_add("sh_" + s, CapsuleMesh.new(), pants, 0.095)
		_add("foot_" + s, SphereMesh.new(), Color("ffffff"), 0.12)
	_add("shoulders", CapsuleMesh.new(), shirt, 0.11)
	# head with a face and a beanie
	_head = Node3D.new()
	add_child(_head)
	var hm := _add_to(_head, SphereMesh.new(), skin, 0.2)
	_parts["head"] = hm
	var eye_l := _add_to(_head, SphereMesh.new(), Color("23214f"), 0.032)
	eye_l.position = Vector3(-0.075, 0.03, 0.17)
	var eye_r := _add_to(_head, SphereMesh.new(), Color("23214f"), 0.032)
	eye_r.position = Vector3(0.075, 0.03, 0.17)
	for cheek_x in [-0.12, 0.12]:
		var ch := _add_to(_head, SphereMesh.new(), Color("ff9aa8"), 0.03)
		ch.position = Vector3(cheek_x, -0.04, 0.155)
		ch.scale = Vector3(1.4, 0.8, 0.5)
	for k in 5:
		var u := (k - 2) / 2.0
		var m := _add_to(_head, SphereMesh.new(), Color("23214f"), 0.014)
		m.position = Vector3(u * 0.05, -0.075 - (1.0 - u * u) * -0.0 + (u * u) * 0.018, 0.18)
	var cap := _add_to(_head, SphereMesh.new(), hat, 0.205)
	cap.position = Vector3(0, 0.07, -0.015)
	cap.scale = Vector3(1.0, 0.62, 1.0)
	var pom := _add_to(_head, SphereMesh.new(), Color("ffffff"), 0.06)
	pom.position = Vector3(0, 0.25, 0)


var _next_len := 0.3


func _len_for(_mesh: Mesh) -> float:
	return _next_len


func _mk(mesh: Mesh, r: float) -> void:
	if mesh is SphereMesh:
		(mesh as SphereMesh).radius = r
		(mesh as SphereMesh).height = r * 2.0
		(mesh as SphereMesh).radial_segments = 20
		(mesh as SphereMesh).rings = 10
	elif mesh is CapsuleMesh:
		(mesh as CapsuleMesh).radius = r
		(mesh as CapsuleMesh).height = r * 2.0 + _len_for(mesh)
		(mesh as CapsuleMesh).radial_segments = 14
		(mesh as CapsuleMesh).rings = 4


func _material(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.45
	m.rim_enabled = true
	m.rim = 0.5
	m.rim_tint = 0.4
	m.emission_enabled = true
	m.emission = Color("2fd16b")
	m.emission_energy_multiplier = 0.0
	return m


func _add(nm: String, mesh: Mesh, c: Color, r: float) -> MeshInstance3D:
	_next_len = LEN.get(nm.substr(0, 2) if nm.length() > 2 and nm[2] == "_" else nm, 0.3)
	var mi := _add_to(self, mesh, c, r)
	_parts[nm] = mi
	_mats[nm] = mi.material_override
	_base_col[nm] = c
	return mi


func _add_to(parent: Node3D, mesh: Mesh, c: Color, r: float) -> MeshInstance3D:
	_mk(mesh, r)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _material(c)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _bone(nm: String, a: Vector3, b: Vector3, _rest_len := 0.0) -> void:
	var mi: MeshInstance3D = _parts[nm]
	var d := b - a
	var l := d.length()
	if l < 0.001:
		return
	var cm := mi.mesh as CapsuleMesh
	var q := Quaternion(Vector3.UP, d / l)
	mi.transform = Transform3D(Basis(q).scaled(Vector3(1, (l + 2.0 * cm.radius) / cm.height, 1)), (a + b) * 0.5)


func _pt(body: BodyState, j: int, s: float, floor_y: float, ox: float) -> Vector3:
	var p := body.joint(j)
	return Vector3((p.x - ox) * s, (p.y - floor_y) * s, 0.0)


## Update the pose from the body (joints are in metres).
func update_from(body: BodyState) -> void:
	var h := maxf(body.height, 0.8)
	var s := HEIGHT / h
	var floor_y := body.standing_feet_y - 0.02 * h
	var ox := body.joint(KJ.SPINE_BASE).x
	var P := func(j: int) -> Vector3: return _pt(body, j, s, floor_y, ox)
	var hip: Vector3 = P.call(KJ.SPINE_BASE)
	var sh: Vector3 = P.call(KJ.SPINE_SHOULDER)
	var head: Vector3 = P.call(KJ.HEAD)
	# torso
	var tdir := (sh - hip).normalized()
	_bone("torso", hip + tdir * 0.2, sh - tdir * 0.1)
	(_parts["pelvis"] as MeshInstance3D).position = hip + Vector3(0, -0.02, 0)
	(_parts["pelvis"] as MeshInstance3D).scale = Vector3(1.15, 0.8, 0.9)
	var sl: Vector3 = P.call(KJ.SHOULDER_L)
	var sr: Vector3 = P.call(KJ.SHOULDER_R)
	_bone("shoulders", sl, sr, 0.0)
	_head.position = head + Vector3(0, 0.03, 0)
	_head.rotation.z = clampf((head.x - sh.x) * 0.5, -0.4, 0.4) * -0.5
	for side: String in ["l", "r"]:
		var L: bool = side == "l"
		var shj: Vector3 = sl if L else sr
		var el: Vector3 = P.call(KJ.ELBOW_L if L else KJ.ELBOW_R)
		var wr: Vector3 = P.call(KJ.WRIST_L if L else KJ.WRIST_R)
		var hd: Vector3 = P.call(KJ.HAND_L if L else KJ.HAND_R)
		_bone("ua_" + side, shj, el, 0.2)
		_bone("fa_" + side, el, wr, 0.2)
		(_parts["hand_" + side] as MeshInstance3D).position = wr.lerp(hd, 0.7)
		var hp: Vector3 = P.call(KJ.HIP_L if L else KJ.HIP_R)
		var kn: Vector3 = P.call(KJ.KNEE_L if L else KJ.KNEE_R)
		var an: Vector3 = P.call(KJ.ANKLE_L if L else KJ.ANKLE_R)
		_bone("th_" + side, hp, kn, 0.3)
		_bone("sh_" + side, kn, an, 0.3)
		var ft := (_parts["foot_" + side] as MeshInstance3D)
		ft.position = an + Vector3(0.0, -0.05, 0.08)
		ft.scale = Vector3(1.0, 0.6, 1.5)


## state per limb: -1 neutral, 0 not yet, 1 matches (glows green)
func set_limb_states(res: Dictionary, all_ok: bool) -> void:
	for k in _groups.keys():
		var v := int(res.get(k, -1))
		_glow_target[k] = 1.0 if (v == 1 or all_ok) else 0.0
	all_glow = 1.0 if all_ok else 0.0


func clear_limb_states() -> void:
	for k in _groups.keys():
		_glow_target[k] = 0.0


func animate(dt: float) -> void:
	for k in _groups.keys():
		_glow[k] = move_toward(float(_glow[k]), float(_glow_target[k]), dt * 6.0)
		for nm in _groups[k]:
			var m := _mats[nm] as StandardMaterial3D
			var g := float(_glow[k])
			m.emission_energy_multiplier = g * 0.9
			m.albedo_color = (_base_col[nm] as Color).lerp(Color("5be38b"), g * 0.4)
