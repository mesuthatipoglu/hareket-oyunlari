class_name CrouchDetector
extends RefCounted
## Detects ducking / crouching (head goes down clearly) with hysteresis.

signal crouch_started
signal crouch_ended

var crouching := false
## Head drop (fraction of height) + hip drop needed to start a crouch.
var head_frac := 0.13
var hip_frac := 0.05
## Head drop alone that counts (bending forward deeply).
var deep_head_frac := 0.22
## Head drop below which the crouch ends.
var release_frac := 0.07


func update(b: BodyState, _dt: float) -> bool:
	if not b.tracked or not b.has_baseline:
		if crouching:
			crouching = false
			crouch_ended.emit()
		return false
	var hd := b.head_drop() / b.height
	var hipd := -b.hip_rise() / b.height
	if not crouching:
		if (hd > head_frac and hipd > hip_frac) or hd > deep_head_frac:
			crouching = true
			crouch_started.emit()
	else:
		if hd < release_frac:
			crouching = false
			crouch_ended.emit()
	return crouching
