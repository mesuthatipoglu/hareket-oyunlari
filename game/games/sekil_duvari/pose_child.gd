class_name SekilPoseChild
extends VirtualChild
## VirtualChild that can strike any pose of "Şekil Duvarı" (arms by angle, leg spread/lift, lean,
## crouch). Blends smoothly from the previous pose. Lane changes use the normal step_to().

var _from: Dictionary = SekilPoses.REST.duplicate()
var _to: Dictionary = SekilPoses.REST.duplicate()
var _k := 1.0
var blend_time := 0.5
var pose_id := ""


func _init(height := 1.15, seed := 1) -> void:
	super._init(height, seed)
	var r := SekilPoseRig.new()
	r.height = height
	r.p = SekilPoses.REST.duplicate()
	rig = r


func set_pose(id: String, time := 0.5) -> void:
	var r := rig as SekilPoseRig
	_from = SekilPoses.lerp_params(_from, _to, _k)
	_to = SekilPoses.params(id) if id != "" else SekilPoses.REST.duplicate()
	_k = 0.0
	blend_time = maxf(time, 0.01)
	pose_id = id
	r.p = _from


func advance(dt: float) -> void:
	_k = minf(1.0, _k + dt / blend_time)
	var u := _k * _k * (3.0 - 2.0 * _k)
	(rig as SekilPoseRig).p = SekilPoses.lerp_params(_from, _to, u)
	super.advance(dt)
