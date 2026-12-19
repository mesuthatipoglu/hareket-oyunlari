class_name DanceMascot
extends Node3D
## "Disko Uzay" – the dancing mascot. A mini-character whose skeleton is posed by script so it
## demonstrates the next move, with squash & stretch on every beat.

const MODEL := "res://assets/kenney/mini-characters/character-alien.glb"

var _model: Node3D
var _sk: Skeleton3D
var _b_armL := -1   # character's left arm = right of the screen = the child's right arm
var _b_armR := -1
var _b_legL := -1
var _b_legR := -1
var _b_head := -1
var _b_torso := -1
var _move := ""
## Current arm angles in degrees (0 hanging, 90 sideways, 180 up) for the screen-right / screen-left arm.
var _a_r := 10.0
var _a_l := 10.0
var _fwd := 0.0
var _hat: Node3D
var beat_pulse := 0.0
var beat_phase := 0.0
var beat_no := 0
var _t := 0.0
var _jump_k := -1.0
var _shift := 0.0
var _crouch := 0.0


func _ready() -> void:
	var packed: PackedScene = load(MODEL)
	_model = packed.instantiate()
	add_child(_model)
	_sk = _model.find_children("*", "Skeleton3D", true, false)[0]
	var ap := _model.find_children("*", "AnimationPlayer", true, false)
	if ap.size() > 0:
		(ap[0] as AnimationPlayer).stop()
		ap[0].queue_free()
	_b_armL = _sk.find_bone("arm-left")
	_b_armR = _sk.find_bone("arm-right")
	_b_legL = _sk.find_bone("leg-left")
	_b_legR = _sk.find_bone("leg-right")
	_b_head = _sk.find_bone("head")
	_b_torso = _sk.find_bone("torso")
	_add_hat()


func _add_hat() -> void:
	var att := BoneAttachment3D.new()
	_sk.add_child(att)
	att.bone_name = "head"
	_hat = Node3D.new()
	att.add_child(_hat)
	var cone := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = 0.085
	cm.height = 0.2
	cm.radial_segments = 14
	cone.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("ff5d8f")
	mat.emission_enabled = true
	mat.emission = Color("ff5d8f")
	mat.emission_energy_multiplier = 0.35
	cone.material_override = mat
	cone.position = Vector3(0, 0.355, 0.0)
	_hat.add_child(cone)
	var pom := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.04
	sm.height = 0.08
	sm.radial_segments = 10
	sm.rings = 5
	pom.mesh = sm
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color("ffe45c")
	pm.emission_enabled = true
	pm.emission = Color("ffe45c")
	pom.material_override = pm
	pom.position = Vector3(0, 0.46, 0.0)
	_hat.add_child(pom)


func show_move(move: String) -> void:
	_move = move
	if move == "jump":
		_jump_k = 0.0


func _targets() -> Array:
	# [angle for screen-right arm, angle for screen-left arm, forward swing, crouch 0..1, shift]
	match _move:
		"v_up":
			return [140.0, 140.0, 0.0, 0.0, 0.0]
		"t_pose":
			return [90.0, 90.0, 0.0, 0.0, 0.0]
		"right_up":
			return [142.0, 6.0, 0.0, 0.0, 0.0]
		"left_up":
			return [6.0, 142.0, 0.0, 0.0, 0.0]
		"hips":
			return [48.0, 48.0, 0.0, 0.0, 0.0]
		"clap":
			return [28.0, 28.0, 75.0, 0.0, 0.0]
		"step_l":
			return [25.0, 25.0, 0.0, 0.0, -0.9]
		"step_r":
			return [25.0, 25.0, 0.0, 0.0, 0.9]
		"jump":
			return [120.0, 120.0, 0.0, 0.0, 0.0]
		"crouch":
			return [30.0, 30.0, 40.0, 1.0, 0.0]
		"wave":
			return [150.0 + sin(_t * 12.0) * 22.0, 6.0, 0.0, 0.0, 0.0]
		"point":
			return [140.0, 48.0, 0.0, 0.0, 0.0]
	return [12.0, 12.0, 0.0, 0.0, 0.0]


func _process(dt: float) -> void:
	if _sk == null:
		return
	_t += dt
	var tg := _targets()
	var k := clampf(dt * 12.0, 0.0, 1.0)
	_a_r = lerpf(_a_r, tg[0], k)
	_a_l = lerpf(_a_l, tg[1], k)
	_fwd = lerpf(_fwd, tg[2], k)
	_crouch = lerpf(_crouch, tg[3], clampf(dt * 10.0, 0.0, 1.0))
	_shift = lerpf(_shift, tg[4], clampf(dt * 8.0, 0.0, 1.0))
	# The model's rest pose is a T-pose: 0 rad = arms sideways, negative = down, positive = up.
	var ar := deg_to_rad(_a_r - 90.0)
	var al := deg_to_rad(_a_l - 90.0)
	var fw := deg_to_rad(_fwd)
	var sway := sin(beat_phase * PI) * 0.0
	if _move == "clap":
		# hands come together on every beat
		fw = deg_to_rad(_fwd)
		ar = deg_to_rad(_a_r - 90.0 - 18.0 * beat_pulse)
		al = deg_to_rad(_a_l - 90.0 - 18.0 * beat_pulse)
	# character's left arm (bone arm-left) is on the right of the screen
	_sk.set_bone_pose_rotation(_b_armL, Quaternion(Vector3.BACK, ar) * Quaternion(Vector3.RIGHT, -fw))
	_sk.set_bone_pose_rotation(_b_armR, Quaternion(Vector3.BACK, -al) * Quaternion(Vector3.RIGHT, -fw))
	# legs alternate on each beat
	var swing := sin((float(beat_no) + beat_phase) * PI) * 0.45
	if _crouch > 0.5:
		swing = 0.0
	_sk.set_bone_pose_rotation(_b_legL, Quaternion(Vector3.RIGHT, swing * (1.0 - _crouch)))
	_sk.set_bone_pose_rotation(_b_legR, Quaternion(Vector3.RIGHT, -swing * (1.0 - _crouch)))
	# head bob
	_sk.set_bone_pose_rotation(_b_head, Quaternion(Vector3.BACK, sin(_t * 3.0) * 0.12) * Quaternion(Vector3.RIGHT, 0.12 * beat_pulse))
	# body: squash on beat, jump, shift
	var squash := 1.0 - 0.10 * beat_pulse - 0.28 * _crouch
	var y := 0.0
	if _jump_k >= 0.0:
		_jump_k += dt / 0.6
		if _jump_k >= 1.0:
			_jump_k = -1.0
		else:
			y = 4.0 * 0.5 * _jump_k * (1.0 - _jump_k) * 1.0
	elif _move == "jump":
		y = 0.18 * beat_pulse
	_model.position = Vector3(_shift * 0.45, y, 0)
	_model.scale = Vector3(1.0 + (1.0 - squash) * 0.5, squash, 1.0 + (1.0 - squash) * 0.5)
	_model.rotation.z = -_shift * 0.18 + sin(_t * 2.2) * 0.05 + sway
	_model.rotation.y = sin(_t * 1.5) * 0.12
