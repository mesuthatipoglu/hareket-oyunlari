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


func update(b: BodyState, dt: float) -> int:
	if not b.tracked or not b.has_baseline:
		return lane
	var o := b.lateral_offset() / b.height
	var new_lane := lane
	match lane:
		0:
			if o < -enter_frac:
				new_lane = -1
			elif o > enter_frac:
				new_lane = 1
		-1:
			if o > enter_frac:
				new_lane = 1
			elif o > -exit_frac:
				new_lane = 0
		1:
			if o < -enter_frac:
				new_lane = -1
			elif o < exit_frac:
				new_lane = 0
	if drift_correction and new_lane == 0 and absf(o) < exit_frac * 0.8 and not b.center_locked:
		b.center_x = lerpf(b.center_x, b.joints[KJ.SPINE_BASE].x, clampf(dt * 0.15, 0.0, 1.0))
	if new_lane != lane:
		lane = new_lane
		lane_changed.emit(lane)
	return lane
