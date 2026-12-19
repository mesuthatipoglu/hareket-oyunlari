class_name JumpDetector
extends RefCounted
## Detects jumps from hip rise + upward velocity, relative to the standing baseline.
## Emits `jumped` once per jump, at take-off (low latency).

signal jumped

var airborne := false
## Hip rise (fraction of height) that counts as a jump together with upward speed.
var rise_frac := 0.033
## Hip rise that counts as a jump on its own.
var big_rise_frac := 0.06
## Minimum upward hip speed (m/s) for the combined rule.
var min_speed := 0.3
var _cooldown := 0.0


func update(b: BodyState, dt: float) -> bool:
	_cooldown = maxf(0.0, _cooldown - dt)
	if not b.tracked or not b.has_baseline:
		return false
	var rise := b.hip_rise() / b.height
	# Noise-aware thresholds (webcams jitter more than the Kinect).
	var nf := b.noise / b.height
	var base := rise_frac
	if b.jump_hint > 0.0:
		base = clampf(0.35 * b.jump_hint / b.height, 0.025, rise_frac)
	var rf := maxf(base, nf * 1.6)
	var brf := maxf(big_rise_frac, nf * 2.6)
	var vy := b.velocity[KJ.SPINE_BASE].y
	if airborne:
		if rise < 0.02 and _cooldown <= 0.0:
			airborne = false
		return false
	if _cooldown > 0.0:
		return false
	var feet := b.feet_rise() / b.height
	# Small hops: both hips and feet clearly up and moving upwards.
	var hop := rise > rf * 0.7 and feet > rf * 0.7 and vy > min_speed * 0.8
	if (rise > rf and vy > min_speed) or (rise > brf and vy > 0.1) or hop:
		airborne = true
		_cooldown = 0.3
		jumped.emit()
		return true
	return false
