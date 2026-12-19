class_name SekilWall
extends Node3D
## One pooled jelly wall: two stacked quads (front + darker back layer give a little depth).

const SIZE := Vector2(8.0, 4.1)
const CENTER_Y := 1.65
const WALL_SHADER := preload("res://games/sekil_duvari/wall.gdshader")

var front: MeshInstance3D
var back: MeshInstance3D
var _mat_f: ShaderMaterial
var _mat_b: ShaderMaterial
var pose := ""
var lane := 0
var impact_t := 0.0
var matched := false
var resolved := false
var tint := Color.WHITE
var fade := 0.0
var glow := 0.0
var age := 0.0


func _init() -> void:
	var qm := QuadMesh.new()
	qm.size = SIZE
	front = MeshInstance3D.new()
	front.mesh = qm
	back = MeshInstance3D.new()
	back.mesh = qm
	back.position.z = -0.45
	_mat_f = ShaderMaterial.new()
	_mat_f.shader = WALL_SHADER
	_mat_b = ShaderMaterial.new()
	_mat_b.shader = WALL_SHADER
	_mat_b.set_shader_parameter("inset", 0.10)
	_mat_b.set_shader_parameter("darken", 0.6)
	front.material_override = _mat_f
	back.material_override = _mat_b
	front.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(back)
	add_child(front)
	visible = false


func setup(pose_id: String, lane_x: float, c: Color) -> void:
	pose = pose_id
	tint = c
	matched = false
	resolved = false
	age = 0.0
	fade = 0.0
	glow = 0.0
	var segs := SekilPoses.segments(pose_id, 1.7, 0.13)
	var ab := PackedVector4Array()
	var rr := PackedFloat32Array()
	ab.resize(16)
	rr.resize(16)
	for i in mini(segs.size(), 16):
		var s: Array = segs[i]
		ab[i] = Vector4(s[0] + lane_x, s[1] - CENTER_Y, s[2] + lane_x, s[3] - CENTER_Y)
		rr[i] = s[4]
	for m in [_mat_f, _mat_b]:
		m.set_shader_parameter("seg_ab", ab)
		m.set_shader_parameter("seg_r", rr)
		m.set_shader_parameter("seg_n", mini(segs.size(), 16))
		m.set_shader_parameter("half_size", SIZE * 0.5)
		m.set_shader_parameter("tint", c)
		m.set_shader_parameter("glow", 0.0)
		m.set_shader_parameter("fade", 0.0)
	scale = Vector3.ONE
	position.y = CENTER_Y


func set_glow(g: float) -> void:
	glow = g
	_mat_f.set_shader_parameter("glow", g)
	_mat_b.set_shader_parameter("glow", g * 0.5)


func set_fade(f: float) -> void:
	fade = f
	_mat_f.set_shader_parameter("fade", f)
	_mat_b.set_shader_parameter("fade", f)
