class_name HandCursor
extends RefCounted
## Maps the raised hand to a screen position (0..1, 0..1) using a body-relative
## "interaction box" next to the shoulder, so small children reach every corner without stretching.

## Which hand drives the cursor: -1 left, 1 right, 0 none.
var hand := 0
var active := false
var position := Vector2(0.5, 0.5)
## Box size as a fraction of body height.
var box_w := 0.50
var box_h := 0.42
var _filter := OneEuroVec3.new(0.9, 3.0, 1.0)
var _switch_t := 0.0


## Hand position (world) -> normalized screen coordinate, for a given side.
static func map_hand(b: BodyState, side: int, box_w := 0.50, box_h := 0.42) -> Vector2:
	var h := b.height
	var sh := b.joints[KJ.SHOULDER_R if side > 0 else KJ.SHOULDER_L]
	var hp := b.joints[KJ.HAND_R if side > 0 else KJ.HAND_L]
	var cx := sh.x + side * 0.08 * h
	var cy := sh.y - 0.02 * h
	var u := (hp.x - (cx - box_w * 0.5 * h)) / (box_w * h)
	var v := ((cy + box_h * 0.5 * h) - hp.y) / (box_h * h)
	return Vector2(u, v)


## Inverse of map_hand for the right hand: screen coordinate -> hand target relative to the right shoulder.
## Used by the simulator so the mouse drives the virtual hand exactly where the cursor should be.
static func screen_to_right_hand_offset(uv: Vector2, height: float, box_w := 0.50, box_h := 0.42) -> Vector3:
	var x := uv.x * box_w * height - box_w * 0.5 * height + 0.08 * height
	var y := box_h * 0.5 * height - uv.y * box_h * height - 0.02 * height
	return Vector3(x, y, -0.18 * height)


func _raised(b: BodyState, side: int) -> bool:
	var j := KJ.HAND_R if side > 0 else KJ.HAND_L
	return b.is_visible(j) and b.joints[j].y > b.joints[KJ.SPINE_MID].y


func update(b: BodyState, dt: float) -> void:
	if not b.tracked or not b.has_baseline:
		active = false
		hand = 0
		return
	var r := _raised(b, 1)
	var l := _raised(b, -1)
	var want := 0
	if r and l:
		want = 1 if b.joints[KJ.HAND_R].y >= b.joints[KJ.HAND_L].y - 0.05 * b.height else -1
	elif r:
		want = 1
	elif l:
		want = -1
	if want != hand:
		_switch_t += dt
		# Switch immediately from "none", otherwise after a short hold to avoid ping-pong.
		if hand == 0 or want == 0 and _switch_t > 0.35 or _switch_t > 0.3:
			hand = want
			_switch_t = 0.0
			_filter.reset()
	else:
		_switch_t = 0.0
	active = hand != 0
	if active:
		var uv := map_hand(b, hand, box_w, box_h)
		uv = uv.clamp(Vector2(-0.05, -0.05), Vector2(1.05, 1.05))
		var f := _filter.filter(Vector3(uv.x, uv.y, 0.0), dt)
		position = Vector2(clampf(f.x, 0.0, 1.0), clampf(f.y, 0.0, 1.0))
