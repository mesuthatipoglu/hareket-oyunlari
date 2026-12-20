class_name LaneTracker
extends RefCounted
## Maps where the player stands to a lane: -1 (left), 0 (middle), 1 (right).
## Position-based ("stand in the lane you want") which is the most natural for 4-8 year olds.
## Thresholds scale with body height and use hysteresis so swaying does not flip lanes.

signal lane_changed(lane: int)

var lane := 0
## Enter a side lane when the hips move this fraction of body height away from home.
var enter_frac := 0.10
## Return to the middle when back within this fraction.
var exit_frac := 0.05
## Slowly re-centre "home" while standing in the middle (kids drift around the room).
var drift_correction := true
## Early switch: a clear sideways movement (hip speed above MOVE_SPEED body heights per second)
## that has already covered EARLY of the threshold switches the lane without waiting for the rest
## of the step. Saves ~0.1-0.2 s per lane change.
const EARLY := 0.7
const MOVE_SPEED := 0.45


func update(b: BodyState, dt: float) -> int:
	if not b.tracked or not b.has_baseline:
		return lane
	var o := b.lateral_offset() / b.height
	# Widen the dead zone for noisy sources.
	var base := enter_frac
	if b.step_hint > 0.0:
		# Calibrated: half of this child's own step, within sane limits.
		base = clampf(0.45 * b.step_hint / b.height, 0.08, 0.14)
	var enter := maxf(base, (0.035 + 3.0 * b.noise) / b.height)
	var exit := maxf(exit_frac, enter * 0.5)
	var v := b.velocity[KJ.SPINE_BASE].x / b.height
	var right := o > enter or (o > enter * EARLY and v > MOVE_SPEED)
	var left := o < -enter or (o < -enter * EARLY and v < -MOVE_SPEED)
	var new_lane := lane
	match lane:
		0:
			if left:
				new_lane = -1
			elif right:
				new_lane = 1
		-1:
			if right:
				new_lane = 1
			elif o > -exit or (o > -exit - (enter - exit) * (1.0 - EARLY) and v > MOVE_SPEED):
				new_lane = 0
		1:
			if left:
				new_lane = -1
			elif o < exit or (o < exit + (enter - exit) * (1.0 - EARLY) and v < -MOVE_SPEED):
				new_lane = 0
	if drift_correction and new_lane == 0 and absf(o) < exit * 0.8 and not b.center_locked:
		b.center_x = lerpf(b.center_x, b.joints[KJ.SPINE_BASE].x, clampf(dt * 0.15, 0.0, 1.0))
	if new_lane != lane:
		lane = new_lane
		lane_changed.emit(lane)
	return lane
