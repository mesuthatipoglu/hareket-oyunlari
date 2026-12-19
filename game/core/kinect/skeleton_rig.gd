class_name SkeletonRig
extends RefCounted
## Procedural child skeleton used by the simulator and the automated tests.
## Produces joints in *world* space (floor y = 0, x to the player's right, z away from the sensor),
## then converts to Kinect camera space using a configurable sensor height and tilt.

## Standing height of the virtual child in metres (≈1.05 for a 4 year old, ≈1.28 for an 8 year old).
var height := 1.15
## Where the child stands (x lateral, z distance from sensor).
var root := Vector3(0.0, 0.0, 2.3)
## Vertical offset of the whole body (jumping), metres.
var lift := 0.0
## 0 = standing, 1 = deep crouch.
var crouch := 0.0
## Forward bend of the torso in radians (positive = towards the sensor).
var bend := 0.0
## Hand targets relative to the shoulder of the same side, in world axes (metres).
## null means "rest" (arm hanging down).
var hand_target_l = null
var hand_target_r = null
## Body yaw in radians (turning), small values only.
var yaw := 0.0

## Sensor placement.
var sensor_height := 0.95
var sensor_x := 0.0
var sensor_tilt_deg := -8.0  # negative = looking down


func _seg(a: Vector3, dir: Vector3, length: float) -> Vector3:
	return a + dir.normalized() * length


## Two-bone IK; returns elbow position for shoulder s reaching for target t.
func _elbow(s: Vector3, t: Vector3, upper: float, lower: float, side: float) -> Vector3:
	var d := t - s
	var dist := clampf(d.length(), 0.01, upper + lower - 0.001)
	var dir := d.normalized() if d.length() > 0.0001 else Vector3.DOWN
	var cos_a := clampf((upper * upper + dist * dist - lower * lower) / (2.0 * upper * dist), -1.0, 1.0)
	var a := acos(cos_a)
	# Elbows point outwards and down.
	var pole := Vector3(side * 0.7, -1.0, 0.2)
	var perp := pole - dir * pole.dot(dir)
	if perp.length() < 0.001:
		perp = Vector3(side, 0, 0)
	perp = perp.normalized()
	return s + dir * (upper * cos(a)) + perp * (upper * sin(a))


## Returns world-space joint positions (25).
func world_joints() -> PackedVector3Array:
	var h := height
	var j := PackedVector3Array()
	j.resize(KJ.COUNT)
	var c := clampf(crouch, 0.0, 1.0)
	var drop := c * 0.30 * h           # pelvis drop when crouching
	var knee_fwd := c * 0.16 * h       # knees move towards the sensor
	var base_y := 0.53 * h - drop + lift
	var torso_pitch := bend + c * 0.45  # lean forward when crouching
	var ox := root.x
	var oz := root.z

	var pelvis := Vector3(ox, base_y, oz)
	# Torso direction (up, tilted towards sensor by torso_pitch).
	var up := Vector3(0, cos(torso_pitch), -sin(torso_pitch))
	var spine_len := 0.28 * h
	j[KJ.SPINE_BASE] = pelvis
	j[KJ.SPINE_MID] = pelvis + up * (spine_len * 0.45)
	j[KJ.SPINE_SHOULDER] = pelvis + up * spine_len
	j[KJ.NECK] = pelvis + up * (spine_len + 0.035 * h)
	j[KJ.HEAD] = pelvis + up * (spine_len + 0.12 * h)

	var right := Vector3(cos(yaw), 0, sin(yaw))
	var sw := 0.115 * h
	j[KJ.SHOULDER_L] = j[KJ.SPINE_SHOULDER] - right * sw + Vector3(0, -0.015 * h, 0)
	j[KJ.SHOULDER_R] = j[KJ.SPINE_SHOULDER] + right * sw + Vector3(0, -0.015 * h, 0)

	var upper := 0.165 * h
	var lower := 0.145 * h
	for side: float in [-1.0, 1.0]:
		var s: Vector3 = j[KJ.SHOULDER_L] if side < 0 else j[KJ.SHOULDER_R]
		var target = hand_target_l if side < 0 else hand_target_r
		var hand: Vector3
		var elbow: Vector3
		if target == null:
			elbow = s + Vector3(side * 0.03 * h, -upper, 0.0)
			hand = elbow + Vector3(side * 0.02 * h, -lower, -0.02 * h)
		else:
			hand = s + (target as Vector3)
			var reach := upper + lower - 0.002
			if (hand - s).length() > reach:
				hand = s + (hand - s).normalized() * reach
			elbow = _elbow(s, hand, upper, lower, side)
			# Re-project hand so forearm length is preserved.
			hand = elbow + (hand - elbow).normalized() * lower
		var wrist := elbow + (hand - elbow) * 0.9
		var handj := elbow + (hand - elbow).normalized() * (lower + 0.035 * h)
		var tip := elbow + (hand - elbow).normalized() * (lower + 0.075 * h)
		if side < 0:
			j[KJ.ELBOW_L] = elbow; j[KJ.WRIST_L] = wrist; j[KJ.HAND_L] = handj
			j[KJ.HANDTIP_L] = tip; j[KJ.THUMB_L] = handj + Vector3(0.02 * h, 0, -0.01)
		else:
			j[KJ.ELBOW_R] = elbow; j[KJ.WRIST_R] = wrist; j[KJ.HAND_R] = handj
			j[KJ.HANDTIP_R] = tip; j[KJ.THUMB_R] = handj + Vector3(-0.02 * h, 0, -0.01)

	# Legs.
	var hip_w := 0.065 * h
	for side: float in [-1.0, 1.0]:
		var hip := pelvis + right * (side * hip_w) + Vector3(0, -0.02 * h, 0)
		var ankle := Vector3(ox + side * 0.07 * h, 0.045 * h + lift, oz)
		var knee := (hip + ankle) * 0.5 + Vector3(0, 0, -knee_fwd)
		# keep thigh/shin lengths plausible when standing
		if c < 0.01:
			knee = Vector3(hip.x, (hip.y + ankle.y) * 0.5, oz - 0.01 * h)
		var foot := ankle + Vector3(0, -0.025 * h, -0.07 * h)
		if side < 0:
			j[KJ.HIP_L] = hip; j[KJ.KNEE_L] = knee; j[KJ.ANKLE_L] = ankle; j[KJ.FOOT_L] = foot
		else:
			j[KJ.HIP_R] = hip; j[KJ.KNEE_R] = knee; j[KJ.ANKLE_R] = ankle; j[KJ.FOOT_R] = foot
	return j


## Floor plane as Kinect reports it for this sensor placement.
func floor_plane() -> Vector4:
	var th := deg_to_rad(-sensor_tilt_deg)  # positive = looking down
	return Vector4(0.0, cos(th), -sin(th), sensor_height)


## World -> Kinect camera space.
func to_camera(p: Vector3) -> Vector3:
	var th := deg_to_rad(-sensor_tilt_deg)
	var v := p - Vector3(sensor_x, sensor_height, 0)
	return Vector3(v.x, v.y * cos(th) + v.z * sin(th), -v.y * sin(th) + v.z * cos(th))


## Build a BodyFrame in camera space, optionally with sensor-like noise.
func make_frame(id: String, rng: RandomNumberGenerator = null, noise := 0.0) -> BodyFrame:
	var f := BodyFrame.new()
	f.id = id
	var w := world_joints()
	for i in KJ.COUNT:
		var p := to_camera(w[i])
		var st := KJ.TRACKED
		if rng != null and noise > 0.0:
			var n := noise
			# Hands, feet and tips are noisier on a real sensor.
			if i in [KJ.HAND_L, KJ.HAND_R, KJ.HANDTIP_L, KJ.HANDTIP_R, KJ.THUMB_L, KJ.THUMB_R, KJ.FOOT_L, KJ.FOOT_R]:
				n *= 2.0
			p += Vector3(rng.randfn(0, n), rng.randfn(0, n), rng.randfn(0, n * 1.5))
			if rng.randf() < 0.02:
				st = KJ.INFERRED
		f.joints[i] = p
		f.states[i] = st
	f.hand_left = KJ.HAND_OPEN
	f.hand_right = KJ.HAND_OPEN
	return f
