class_name BodyState
extends RefCounted
## The active player's body in floor-aligned world space, with smoothed joints and
## self-calibrating body metrics. All gesture detectors read from this.
##
## World space: y = metres above the floor, x = metres to the player's right
## (as seen in a mirror on the TV), z = metres away from the sensor.

signal baseline_ready

var id := ""
var tracked := false
## Seconds since this body was first tracked.
var age := 0.0
## Game time of the last update (seconds).
var time := 0.0

## Smoothed joints (light filter, low latency) – use for gestures.
var joints := PackedVector3Array()
## Raw (unfiltered) floor-aligned joints.
var raw := PackedVector3Array()
var states := PackedInt32Array()
## Joint velocities from the smoothed signal (m/s).
var velocity := PackedVector3Array()
var hand_left := KJ.HAND_UNKNOWN
var hand_right := KJ.HAND_UNKNOWN

# --- Body metrics (self-calibrating) -------------------------------------------------
## Standing height estimate (floor to top of head), metres.
var height := 1.15
var shoulder_width := 0.27
## Standing baselines, updated while the player stands still.
var standing_hip_y := 0.6
var standing_head_y := 1.07
var standing_feet_y := 0.03
## Lateral "home" position (the middle lane), metres.
var center_x := 0.0
var has_baseline := false
## From the player's calibration (metres, 0 = unknown): how far they step sideways and how high they jump.
var step_hint := 0.0
var jump_hint := 0.0
## True if the active calibration profile fixed the centre (calibration screen).
var center_locked := false

## Estimated sensor jitter (metres, per-axis std-dev) – webcams are noisier than the Kinect.
var noise := 0.008

var _filters: Array[OneEuroVec3] = []
var _base_cutoff := PackedFloat32Array()
var _base_beta := PackedFloat32Array()
## One Euro filter settings (beta in 1/m: the cutoff rises by beta Hz per m/s of speed).
const TRUNK_CUTOFF := 2.5
const TRUNK_BETA := 3.0
const HAND_CUTOFF := 1.8
const HAND_BETA := 5.0
const D_CUTOFF := 1.3
const K_MIN := 0.45
## How much of the noise-based smoothing also lowers beta (0 = none, 1 = fully).
const BETA_NOISE := 1.0
var _raw_prev2 := PackedVector3Array()
var _prev := PackedVector3Array()
var _still_time := 0.0
var _slow_trunk := OneEuroVec3.new(0.6, 0.0, 1.0)
var _slow_prev := Vector3.ZERO
var _trunk_speed := 0.0
var _height_samples: Array[float] = []


func _init() -> void:
	joints.resize(KJ.COUNT)
	raw.resize(KJ.COUNT)
	states.resize(KJ.COUNT)
	velocity.resize(KJ.COUNT)
	_prev.resize(KJ.COUNT)
	_raw_prev2.resize(KJ.COUNT)
	for i in KJ.COUNT:
		# Hands get a bit more smoothing; the trunk stays responsive for jump/duck.
		# Higher beta = less lag while moving (the filter opens up with speed); jitter at rest is
		# still removed by min_cutoff.
		var mc := TRUNK_CUTOFF
		var beta := TRUNK_BETA
		if i in [KJ.HAND_L, KJ.HAND_R, KJ.HANDTIP_L, KJ.HANDTIP_R, KJ.THUMB_L, KJ.THUMB_R, KJ.WRIST_L, KJ.WRIST_R]:
			mc = HAND_CUTOFF
			beta = HAND_BETA
		_filters.append(OneEuroVec3.new(mc, beta, D_CUTOFF))
		_base_cutoff.append(mc)
		_base_beta.append(beta)


func reset(new_id: String) -> void:
	id = new_id
	tracked = true
	age = 0.0
	has_baseline = false
	center_locked = false
	_still_time = 0.0
	var tree := Engine.get_main_loop() as SceneTree
	var cfg: Node = tree.root.get_node_or_null("/root/Config") if tree != null else null
	if cfg != null:
		var prof: Dictionary = cfg.profile_data()
		step_hint = float(prof.get("step", 0.0))
		jump_hint = float(prof.get("jump", 0.0))
	_height_samples.clear()
	_slow_trunk.reset()
	_trunk_speed = 0.0
	for f in _filters:
		f.reset()
	noise = 0.008


func joint(i: int) -> Vector3:
	return joints[i]


func is_tracked(i: int) -> bool:
	return states[i] == KJ.TRACKED


func is_visible(i: int) -> bool:
	return states[i] != KJ.NOT_TRACKED


## Lateral offset from the home position, in metres.
func lateral_offset() -> float:
	return joints[KJ.SPINE_BASE].x - center_x


## Hip (spine base) rise above the standing baseline, metres.
func hip_rise() -> float:
	return joints[KJ.SPINE_BASE].y - standing_hip_y


## How far the head is below its standing height, metres (positive = lower).
func head_drop() -> float:
	return standing_head_y - joints[KJ.HEAD].y


## How far both feet are above their standing height (metres).
func feet_rise() -> float:
	return feet_y() - standing_feet_y


## Lowest foot height above floor.
func feet_y() -> float:
	return minf(joints[KJ.FOOT_L].y, joints[KJ.FOOT_R].y)


## Distance from the sensor (metres).
func distance() -> float:
	return joints[KJ.SPINE_BASE].z


func update(world: PackedVector3Array, p_states: PackedInt32Array, hl: int, hr: int, t: float, dt: float) -> void:
	time = t
	age += dt
	hand_left = hl
	hand_right = hr
	# Jitter estimate from second differences of the trunk: smooth motion cancels out,
	# sensor noise does not (std of x[t] - 2x[t-1] + x[t-2] is sqrt(6)·σ).
	if age > dt * 2.5:
		var dd := 0.0
		for jn in [KJ.SPINE_BASE, KJ.SPINE_SHOULDER]:
			var d2: Vector3 = world[jn] - 2.0 * raw[jn] + _raw_prev2[jn]
			dd += Vector2(d2.x, d2.y).length() / sqrt(6.0) / sqrt(2.0) * 1.25
		var est := minf(dd * 0.5, 0.05)
		noise = lerpf(noise, est, clampf(dt * 0.5, 0.0, 1.0))
	_raw_prev2[KJ.SPINE_BASE] = raw[KJ.SPINE_BASE]
	_raw_prev2[KJ.SPINE_SHOULDER] = raw[KJ.SPINE_SHOULDER]
	# Smooth more when the source is noisy (webcam), keep the Kinect responsive.
	var k := clampf(0.009 / maxf(noise, 0.004), K_MIN, 1.0)
	for i in KJ.COUNT:
		_filters[i].min_cutoff = _base_cutoff[i] * k
		_filters[i].beta = _base_beta[i] * lerpf(1.0, k, BETA_NOISE)
	for i in KJ.COUNT:
		raw[i] = world[i]
		states[i] = p_states[i]
		var filtered := _filters[i].filter(world[i], dt)
		if dt > 0.0 and age > dt:
			velocity[i] = (filtered - _prev[i]) / dt
		else:
			velocity[i] = Vector3.ZERO
		_prev[i] = filtered
		joints[i] = filtered
	_update_metrics(dt)


## Standing height from head to ankles, independent of where the floor is
## (webcams cannot see the floor plane). The head joint is ~0.93·H, ankles ~0.045·H.
func _measure_height() -> float:
	var ank := (joints[KJ.ANKLE_L].y + joints[KJ.ANKLE_R].y) * 0.5
	if is_visible(KJ.ANKLE_L) and is_visible(KJ.ANKLE_R) and joints[KJ.HEAD].y - ank > 0.5:
		return clampf((joints[KJ.HEAD].y - ank) / 0.885, 0.8, 2.1)
	return clampf(joints[KJ.HEAD].y / 0.92, 0.8, 2.1)


func _update_metrics(dt: float) -> void:
	# Stillness from a heavily smoothed trunk point so sensor jitter does not look like motion.
	var trunk := (raw[KJ.SPINE_BASE] + raw[KJ.SPINE_SHOULDER] + raw[KJ.HEAD]) / 3.0
	var slow := _slow_trunk.filter(trunk, dt)
	if age > dt * 1.5 and dt > 0.0:
		_trunk_speed = lerpf(_trunk_speed, (slow - _slow_prev).length() / dt, clampf(dt * 8.0, 0.0, 1.0))
	_slow_prev = slow
	var trunk_speed := _trunk_speed
	var standing_pose := joints[KJ.HEAD].y > joints[KJ.SPINE_BASE].y + 0.25
	if trunk_speed < 0.12 + 4.0 * noise and standing_pose:
		_still_time += dt
	else:
		_still_time = 0.0

	var sw := joints[KJ.SHOULDER_L].distance_to(joints[KJ.SHOULDER_R])
	if sw > 0.12 and sw < 0.6:
		shoulder_width = lerpf(shoulder_width, sw, clampf(dt * 0.5, 0.0, 1.0))

	var head_y := joints[KJ.HEAD].y
	var hip_y := joints[KJ.SPINE_BASE].y

	if not has_baseline:
		# Need ~0.4 s of standing still to establish the first baseline.
		if _still_time > 0.4:
			standing_head_y = head_y
			standing_hip_y = hip_y
			standing_feet_y = feet_y()
			height = _measure_height()
			if not center_locked:
				center_x = _slow_trunk.value().x
			has_baseline = true
			baseline_ready.emit()
		return

	if _still_time > 0.3:
		# Asymmetric adaptation: rising to a taller stance adopts quickly (the child stood up straight),
		# sinking adopts slowly (so a held crouch does not become the new "standing").
		var k_up := clampf(dt * 2.0, 0.0, 1.0)
		var k_down := clampf(dt * 0.08, 0.0, 1.0)
		standing_hip_y = lerpf(standing_hip_y, hip_y, k_up if hip_y > standing_hip_y else k_down)
		standing_head_y = lerpf(standing_head_y, head_y, k_up if head_y > standing_head_y else k_down)
		standing_feet_y = lerpf(standing_feet_y, feet_y(), clampf(dt * 0.5, 0.0, 1.0))
		height = lerpf(height, _measure_height(), clampf(dt * 0.5, 0.0, 1.0))
