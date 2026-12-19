class_name ExitGesture
extends RefCounted
## "Hands together above the head" held for `hold_time` seconds.
## progress goes 0..1; `triggered` fires once when it reaches 1.
## Deliberately unusual for kids' play so it is not done by accident; games must not ask for it.

signal triggered

var hold_time := 2.0
var progress := 0.0
## Max distance between the wrists, as a fraction of height.
var together_frac := 0.25
var _fired := false
var _grace := 0.0


static func pose_ok(b: BodyState, together_frac := 0.25) -> bool:
	if not b.tracked or not b.has_baseline:
		return false
	for j in [KJ.WRIST_L, KJ.WRIST_R, KJ.HEAD]:
		if not b.is_visible(j):
			return false
	var head_y := b.joints[KJ.HEAD].y
	var wl := b.joints[KJ.WRIST_L]
	var wr := b.joints[KJ.WRIST_R]
	var above := wl.y > head_y + 0.01 * b.height and wr.y > head_y + 0.01 * b.height
	var close := Vector2(wl.x - wr.x, wl.y - wr.y).length() < together_frac * b.height
	return above and close


func update(b: BodyState, dt: float) -> float:
	if pose_ok(b, together_frac):
		_grace = 0.25
		progress = minf(1.0, progress + dt / hold_time)
	else:
		_grace -= dt
		if _grace <= 0.0:
			progress = maxf(0.0, progress - dt / hold_time * 2.5)
			if progress <= 0.0:
				_fired = false
	if progress >= 1.0 and not _fired:
		_fired = true
		triggered.emit()
	return progress


func reset() -> void:
	progress = 0.0
	_fired = false
	_grace = 0.0
