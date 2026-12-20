class_name HandCursor
extends RefCounted
## Maps the raised hand to a screen position (0..1, 0..1) using a body-relative
## "interaction box" next to the shoulder, so small children reach every corner without stretching.
##
## The box spans from just above the hip (bottom of the screen) to about the top of the head
## (top of the screen), so every part of the screen - including the bottom row of buttons - can be
## reached while the hand is clearly "raised". A hand hanging at the side (~0.48 x height) is below
## the box and shows no cursor.

## Which hand drives the cursor: -1 left, 1 right, 0 none.
var hand := 0
var active := false
var position := Vector2(0.5, 0.5)
## Box size as a fraction of body height.
var box_w := BOX_W
var box_h := BOX_H
## Unfiltered (but clamped) position of the last update; useful for drawing a "ghost" hand.
var raw_position := Vector2(0.5, 0.5)
## Light, fast filter: the hand joint is read unfiltered (raw), so this is the only smoothing stage.
var _filter := OneEuroVec3.new(1.3, 6.0, 1.0)
var _switch_t := 0.0

const BOX_W := 0.46
const BOX_H := 0.36
## Box centre relative to the shoulder of the same side (fractions of body height).
const BOX_OUT := 0.07
const BOX_UP := 0.0
## Hand counts as raised above SPINE_BASE + this (x height); drops out below SPINE_BASE + RAISE_OFF.
const RAISE_ON := 0.07
const RAISE_OFF := 0.03


## Hand position (world) -> normalized screen coordinate, for a given side.
static func map_hand(b: BodyState, side: int, p_box_w := BOX_W, p_box_h := BOX_H, use_raw := false) -> Vector2:
	var h := b.height
	var sh := b.joints[KJ.SHOULDER_R if side > 0 else KJ.SHOULDER_L]
	var hj := KJ.HAND_R if side > 0 else KJ.HAND_L
	var hp := b.raw[hj] if use_raw else b.joints[hj]
	var cx := sh.x + side * BOX_OUT * h
	var cy := sh.y + BOX_UP * h
	var u := (hp.x - (cx - p_box_w * 0.5 * h)) / (p_box_w * h)
	var v := ((cy + p_box_h * 0.5 * h) - hp.y) / (p_box_h * h)
	return Vector2(u, v)


## Inverse of map_hand for the right hand: screen coordinate -> hand target relative to the right shoulder.
## Used by the simulator so the mouse drives the virtual hand exactly where the cursor should be.
static func screen_to_right_hand_offset(uv: Vector2, height: float, p_box_w := BOX_W, p_box_h := BOX_H) -> Vector3:
	var x := uv.x * p_box_w * height - p_box_w * 0.5 * height + BOX_OUT * height
	var y := p_box_h * 0.5 * height - uv.y * p_box_h * height + BOX_UP * height
	return Vector3(x, y, -0.18 * height)


func _raised(b: BodyState, side: int) -> bool:
	var j := KJ.HAND_R if side > 0 else KJ.HAND_L
	if not b.is_visible(j):
		return false
	var lim := RAISE_OFF if hand == side else RAISE_ON
	return b.raw[j].y > b.joints[KJ.SPINE_BASE].y + lim * b.height


func update(b: BodyState, dt: float) -> void:
	if not b.tracked or not b.has_baseline:
		active = false
		hand = 0
		return
	var r := _raised(b, 1)
	var l := _raised(b, -1)
	var want := 0
	if r and l:
		# Both up: keep the current hand unless the other one is clearly higher.
		var hr := b.raw[KJ.HAND_R].y
		var hl := b.raw[KJ.HAND_L].y
		if hand == -1:
			want = 1 if hr > hl + 0.08 * b.height else -1
		else:
			want = -1 if hl > hr + 0.08 * b.height else 1
	elif r:
		want = 1
	elif l:
		want = -1
	if want != hand:
		_switch_t += dt
		# Switch immediately from "none"; drop out after a short grace (tracking hiccups);
		# change hands after a short hold to avoid ping-pong.
		if hand == 0 or (want == 0 and _switch_t > 0.2) or _switch_t > 0.25:
			hand = want
			_switch_t = 0.0
			_filter.reset()
	else:
		_switch_t = 0.0
	active = hand != 0
	if active:
		var uv := map_hand(b, hand, box_w, box_h, true)
		uv = uv.clamp(Vector2(-0.05, -0.05), Vector2(1.05, 1.05))
		raw_position = Vector2(clampf(uv.x, 0.0, 1.0), clampf(uv.y, 0.0, 1.0))
		# Webcams are noisier: a bit more smoothing at rest, still fast when moving.
		_filter.min_cutoff = clampf(1.3 * 0.012 / maxf(b.noise, 0.006), 0.7, 1.6)
		var f := _filter.filter(Vector3(uv.x, uv.y, 0.0), dt)
		position = Vector2(clampf(f.x, 0.0, 1.0), clampf(f.y, 0.0, 1.0))
