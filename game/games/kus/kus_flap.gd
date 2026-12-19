extends RefCounted
## Kanat çırpma (arm flap) detector.
##
## Signal: mean wrist height relative to the shoulders, in body heights (m = wrists - shoulders).
## Arms hanging down give m ≈ -0.28, arms held out sideways m ≈ 0, a flap swings m between
## about +0.12 and -0.12. A flap is a *down-stroke*: both arms were up (m > up_thr and both wrists
## near or above the shoulders) and then drop quickly below down_thr (hysteresis band).
## Standing, fidgeting, waving with one hand and stepping never bring both arms up, so they
## never flap. Held-up arms that are lowered slowly do not count either.

signal flapped(strength: float)

var up_thr := 0.035
var down_thr := -0.045
## The weaker arm may be this much below the shoulder while "up".
var min_arm_thr := -0.05
var max_stroke_time := 0.8
var min_interval := 0.17

## Smoothed flaps per second (last ~1.6 s).
var rate := 0.0
var flap_count := 0
var up := false
## Debug values.
var level_m := 0.0
var rel_l := 0.0
var rel_r := 0.0
## Seconds since the last flap.
var since_flap := 99.0

var _t := 0.0
var _last_above := -99.0
var _peak := 0.0
var _last_flap_t := -99.0
var _times: Array[float] = []


func reset() -> void:
	up = false
	rate = 0.0
	since_flap = 99.0
	_times.clear()
	_last_flap_t = -99.0


## Returns true on the frame a flap (down-stroke) is detected.
func update(b: BodyState, dt: float) -> bool:
	_t += dt
	since_flap = _t - _last_flap_t
	_decay_rate()
	if not b.tracked:
		up = false
		return false
	var h := maxf(b.height, 0.8)
	var sh_y := (b.joint(KJ.SHOULDER_L).y + b.joint(KJ.SHOULDER_R).y) * 0.5
	rel_l = (b.joint(KJ.WRIST_L).y - sh_y) / h
	rel_r = (b.joint(KJ.WRIST_R).y - sh_y) / h
	level_m = (rel_l + rel_r) * 0.5
	var lo := minf(rel_l, rel_r)
	var fired := false
	if level_m > up_thr and lo > min_arm_thr:
		if not up:
			up = true
			_peak = level_m
		_peak = maxf(_peak, level_m)
		_last_above = _t
	elif up and level_m < down_thr:
		up = false
		var stroke := _t - _last_above
		var amp := _peak - level_m
		if stroke < max_stroke_time and _t - _last_flap_t >= min_interval and amp > 0.07:
			_last_flap_t = _t
			since_flap = 0.0
			flap_count += 1
			_times.append(_t)
			_decay_rate()
			flapped.emit(clampf(0.75 + amp * 2.2, 0.8, 1.35))
			fired = true
	elif up and _t - _last_above > 1.2:
		# arms hovering in the band for too long: not a flap in progress
		up = false
	return fired


func _decay_rate() -> void:
	while _times.size() > 0 and _t - _times[0] > 1.6:
		_times.pop_front()
	rate = float(_times.size()) / 1.6
