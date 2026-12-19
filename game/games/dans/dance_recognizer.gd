class_name DanceRecognizer
extends RefCounted
## Recognises the dance poses from a BodyState. Stateless per frame except for the hold timers,
## the wave history and the jump event. All thresholds are fractions of the body height so it
## works for a 4 and an 8 year old, and are forgiving (real children are imprecise).
##
## Usage: call update(body, dt, lane, crouching) every frame, notify_jump() on the jump signal,
## then ready(move) / since(move) tell whether a move is currently held.

## Seconds a pose must be held before it counts.
const HOLD := 0.10
## Brief dropouts (noise) shorter than this do not reset the hold timer.
const GRACE := 0.14
const JUMP_KEEP := 0.7

var time := 0.0
## Instantaneous match flags per move.
var raw_match := {}
## Time when the current continuous match started, -1 if not matching.
var _since := {}
var _last_true := {}
var _wave_t: Array[float] = []
var _wave_x: Array[float] = []
var _wave_side := 0
var jump_time := -100.0
var _crouch_time := -100.0
## Per-frame arm descriptors, index 0 = left, 1 = right.
var up := [false, false]
var out := [false, false]
var hips := [false, false]
var down := [false, false]
var raised := [false, false]
var hands_gap := 1.0
var _reach_s := [0.34, 0.34]
var _dt := 0.016
var debug := ""


func _init() -> void:
	for m: String in DanceData.MOVES:
		raw_match[m] = false
		_since[m] = -1.0
		_last_true[m] = -100.0


func reset() -> void:
	time = 0.0
	jump_time = -100.0
	_crouch_time = -100.0
	_wave_t.clear()
	_wave_x.clear()
	for m: String in DanceData.MOVES:
		raw_match[m] = false
		_since[m] = -1.0
		_last_true[m] = -100.0


func notify_jump() -> void:
	# Standing up from a crouch is not a jump.
	if time - _crouch_time > 0.6:
		jump_time = time


## Time when the move became stable, or -1.
func since(move: String) -> float:
	return _since[move]


## True once the move has been held for HOLD seconds (jump: immediately after take-off).
func ready(move: String) -> bool:
	var s: float = _since[move]
	if s < 0.0:
		return false
	if move == "jump":
		return true
	return time - s >= HOLD


func any_ready() -> String:
	for m: String in DanceData.MOVES:
		if ready(m):
			return m
	return ""


func update(b: BodyState, dt: float, lane: int, crouching: bool) -> void:
	time += dt
	if b == null or not b.tracked:
		for m: String in DanceData.MOVES:
			raw_match[m] = false
		_expire()
		return
	_dt = dt
	if crouching:
		_crouch_time = time
	_describe(b)
	var l := 0
	var r := 1
	var m_ := raw_match
	m_["v_up"] = up[l] and up[r] and hands_gap > 0.30
	m_["t_pose"] = out[l] and out[r]
	m_["right_up"] = up[r] and down[l] and not up[l]
	m_["left_up"] = up[l] and down[r] and not up[r]
	m_["hips"] = hips[l] and hips[r]
	m_["clap"] = _clap(b)
	m_["point"] = (up[r] and hips[l]) or (up[l] and hips[r])
	m_["step_l"] = lane < 0
	m_["step_r"] = lane > 0
	m_["crouch"] = crouching
	m_["wave"] = _wave(b, dt)
	m_["jump"] = time - jump_time < JUMP_KEEP
	_expire()


func _expire() -> void:
	for m: String in DanceData.MOVES:
		if raw_match[m]:
			_last_true[m] = time
			if _since[m] < 0.0:
				_since[m] = (jump_time if m == "jump" else time)
		elif _since[m] >= 0.0 and time - float(_last_true[m]) > GRACE:
			_since[m] = -1.0


func _describe(b: BodyState) -> void:
	var h := maxf(b.height, 0.8)
	var head_y := b.joint(KJ.HEAD).y
	var hip := b.joint(KJ.SPINE_BASE)
	var hl := b.joint(KJ.HAND_L)
	var hr := b.joint(KJ.HAND_R)
	hands_gap = Vector2(hl.x - hr.x, hl.y - hr.y).length() / h
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var sh := b.joint(KJ.SHOULDER_L if i == 0 else KJ.SHOULDER_R)
		var ha := b.joint(KJ.HAND_L if i == 0 else KJ.HAND_R)
		var d_sh := ha - sh
		var outward := d_sh.x * side / h
		var rel_y := d_sh.y / h
		up[i] = ha.y > head_y + 0.08 * h and outward < 0.55
		raised[i] = rel_y > 0.0
		out[i] = absf(rel_y) < 0.14 and outward > 0.20
		# Hand resting on the hip: arm bent (hand close to the shoulder) and near hip height.
		_reach_s[i] = lerpf(_reach_s[i], d_sh.length() / h, clampf(_dt / 0.18, 0.0, 1.0))
		var reach: float = _reach_s[i]
		var hip_out := (ha.x - hip.x) * side / h
		var hip_dy := (ha.y - hip.y) / h
		var hips_reach := 0.32 if hips[i] else 0.295
		hips[i] = reach < hips_reach and rel_y < -0.12 and hip_out > 0.035 and hip_out < 0.20 \
			and hip_dy < 0.07 and hip_dy > -0.15 and not up[i]
		down[i] = rel_y < -0.15 and reach > (0.30 if down[i] else 0.325) and not up[i]


func _clap(b: BodyState) -> bool:
	var h := maxf(b.height, 0.8)
	var hl := b.joint(KJ.HAND_L)
	var hr := b.joint(KJ.HAND_R)
	var gap := (hl - hr).length() / h
	var mid_y := (hl.y + hr.y) * 0.5
	# Together in front of the chest: between hips and the chin – never above the head.
	var lo := b.joint(KJ.SPINE_BASE).y + 0.085 * h
	var hi := b.joint(KJ.HEAD).y - 0.07 * h
	return gap < 0.12 and mid_y > lo and mid_y < hi


## A hand at about shoulder-to-head height that swings side to side.
func _wave(b: BodyState, dt: float) -> bool:
	var h := maxf(b.height, 0.8)
	var best := -1
	for i in 2:
		var ha := b.joint(KJ.HAND_L if i == 0 else KJ.HAND_R)
		var sh := b.joint(KJ.SHOULDER_L if i == 0 else KJ.SHOULDER_R)
		var other := 1 - i
		if ha.y > sh.y + 0.0 * h and not up[i] and (down[other] or hips[other]):
			best = i
	if best != _wave_side:
		_wave_side = best
		_wave_t.clear()
		_wave_x.clear()
	if best < 0:
		return false
	var ha := b.joint(KJ.HAND_L if best == 0 else KJ.HAND_R)
	_wave_t.append(time)
	_wave_x.append(ha.x)
	while _wave_t.size() > 1 and time - _wave_t[0] > 0.9:
		_wave_t.remove_at(0)
		_wave_x.remove_at(0)
	if time - _wave_t[0] < 0.45:
		return false
	var lo := 1e9
	var hi := -1e9
	for x in _wave_x:
		lo = minf(lo, x)
		hi = maxf(hi, x)
	return (hi - lo) / h > 0.10
