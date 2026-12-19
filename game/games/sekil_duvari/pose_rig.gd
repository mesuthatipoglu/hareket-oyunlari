class_name SekilPoseRig
extends SkeletonRig
## SkeletonRig that can also spread/lift legs, lean the torso and place the arms by angle.
## Used by the simulated child in tests and to build the pose silhouettes (hole + card) at h = 1.7.
## Arm angles are in the "right arm" convention, relative to the torso: 0 = out to the side,
## 90 = straight up, -90 = down. The left arm is mirrored.

## Current pose parameters (see SekilPoses.params); empty = plain SkeletonRig.
var p: Dictionary = {}


func _dir(side: float, ang_deg: float, lean: float) -> Vector3:
	var a := deg_to_rad(ang_deg)
	var x := cos(a) * side
	var y := sin(a)
	# Rotate with the torso (positive lean = clockwise = towards +x).
	return Vector3(x * cos(lean) + y * sin(lean), -x * sin(lean) + y * cos(lean), 0.0)


func world_joints() -> PackedVector3Array:
	crouch = float(p.get("crouch", crouch)) if not p.is_empty() else crouch
	var j := super.world_joints()
	if p.is_empty():
		return j
	var h := height
	var lean := deg_to_rad(float(p.get("lean", 0.0)))
	var pelvis := j[KJ.SPINE_BASE]
	for idx: int in [KJ.SPINE_MID, KJ.SPINE_SHOULDER, KJ.NECK, KJ.HEAD, KJ.SHOULDER_L, KJ.SHOULDER_R]:
		var d := j[idx] - pelvis
		j[idx] = pelvis + Vector3(d.x * cos(lean) + d.y * sin(lean), -d.x * sin(lean) + d.y * cos(lean), d.z)
	var upper := 0.165 * h
	var lower := 0.145 * h
	for side: float in [-1.0, 1.0]:
		var key := "l" if side < 0 else "r"
		var s: Vector3 = j[KJ.SHOULDER_L] if side < 0 else j[KJ.SHOULDER_R]
		var du := _dir(side, float(p.get("u" + key, -85.0)), lean)
		var df := _dir(side, float(p.get("f" + key, -85.0)), lean)
		var elbow := s + du * upper
		var wrist := elbow + df * lower
		var hand := wrist + df * (0.035 * h)
		var tip := wrist + df * (0.075 * h)
		var thumb := hand + Vector3(-side * 0.02 * h, 0.0, -0.01 * h)
		elbow.z = s.z - 0.01 * h
		wrist.z = s.z - 0.02 * h
		hand.z = wrist.z
		tip.z = wrist.z
		thumb.z = wrist.z
		if side < 0:
			j[KJ.ELBOW_L] = elbow; j[KJ.WRIST_L] = wrist; j[KJ.HAND_L] = hand
			j[KJ.HANDTIP_L] = tip; j[KJ.THUMB_L] = thumb
		else:
			j[KJ.ELBOW_R] = elbow; j[KJ.WRIST_R] = wrist; j[KJ.HAND_R] = hand
			j[KJ.HANDTIP_R] = tip; j[KJ.THUMB_R] = thumb
	# Legs: spread and lift.
	var spread := float(p.get("spread", 0.07))
	for side: float in [-1.0, 1.0]:
		var lift := float(p.get("lift_l" if side < 0 else "lift_r", 0.0))
		var hip: Vector3 = j[KJ.HIP_L] if side < 0 else j[KJ.HIP_R]
		var ankle: Vector3 = j[KJ.ANKLE_L] if side < 0 else j[KJ.ANKLE_R]
		var knee: Vector3 = j[KJ.KNEE_L] if side < 0 else j[KJ.KNEE_R]
		var crouch_k := clampf(crouch, 0.0, 1.0)
		ankle.x = root.x + side * spread * h
		ankle.y += lift * h
		var foot := ankle + Vector3(side * 0.01 * h, -0.025 * h, -0.07 * h)
		if crouch_k < 0.01:
			knee = (hip + ankle) * 0.5 + Vector3(side * (0.0 if lift < 0.01 else 0.10 * h), 0.0, -0.01 * h)
			if lift > 0.01:
				knee.y = hip.y - 0.17 * h
		else:
			knee.x = (hip.x + ankle.x) * 0.5 + side * 0.04 * h
		if side < 0:
			j[KJ.KNEE_L] = knee; j[KJ.ANKLE_L] = ankle; j[KJ.FOOT_L] = foot
		else:
			j[KJ.KNEE_R] = knee; j[KJ.ANKLE_R] = ankle; j[KJ.FOOT_R] = foot
	return j
