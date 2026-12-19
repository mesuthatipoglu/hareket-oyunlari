class_name VirtualChild
extends RefCounted
## A scripted (or keyboard-driven) virtual player that animates a SkeletonRig.
## Used by the simulator source and by automated gesture tests.
##
## Actions are queued and played in order; each is a Dictionary with "type" and "dur".

var rig := SkeletonRig.new()
var rng := RandomNumberGenerator.new()
## Sensor noise std-dev in metres (real Kinect v2 trunk jitter is ~5-10 mm).
var noise := 0.008
var id := "sim-1"
var time := 0.0

var _queue: Array[Dictionary] = []
var _cur: Dictionary = {}
var _t := 0.0
var _start := {}
## Natural sway so the "idle" child is never perfectly still.
var sway := 0.012

# Interactive state (keyboard simulator)
var target_x := 0.0
var _jump_t := -1.0
var _jump_h := 0.12
var crouch_target := 0.0
var hands_up := false
var flapping := false
var mouse_hand = null  # Vector3 relative to right shoulder, or null


func _init(height := 1.15, seed := 1) -> void:
	rig.height = height
	rng.seed = seed


static func age4() -> VirtualChild:
	return VirtualChild.new(1.04, 4)


static func age8() -> VirtualChild:
	return VirtualChild.new(1.28, 8)


func queue(action: Dictionary) -> VirtualChild:
	_queue.append(action)
	return self


func idle(dur: float) -> VirtualChild:
	return queue({"type": "idle", "dur": dur})


func step_to(x: float, dur := 0.35) -> VirtualChild:
	return queue({"type": "step", "x": x, "dur": dur})


func jump(h := 0.12, dur := 0.5) -> VirtualChild:
	return queue({"type": "jump", "h": h, "dur": dur})


func crouch(amount := 0.8, hold := 0.6, dur_in := 0.25) -> VirtualChild:
	return queue({"type": "crouch", "amount": amount, "hold": hold, "dur": dur_in * 2.0 + hold, "in": dur_in})


func hands_together_up(hold := 2.5) -> VirtualChild:
	return queue({"type": "hands_up", "dur": hold + 0.6, "hold": hold, "together": true})


func hands_up_apart(hold := 2.5) -> VirtualChild:
	return queue({"type": "hands_up", "dur": hold + 0.6, "hold": hold, "together": false})


func wave(dur := 2.0, side := 1.0) -> VirtualChild:
	return queue({"type": "wave", "dur": dur, "side": side})


func flap(dur := 2.0, rate := 2.0) -> VirtualChild:
	return queue({"type": "flap", "dur": dur, "rate": rate})


## Move one hand (side -1 left, +1 right) to a target relative to its shoulder.
func reach(side: float, target: Vector3, dur := 0.5, hold := 0.5) -> VirtualChild:
	return queue({"type": "reach", "side": side, "target": target, "dur": dur + hold, "move": dur})


## Walk-in-place / fidget: random small motions that must NOT trigger gestures.
func fidget(dur := 3.0) -> VirtualChild:
	return queue({"type": "fidget", "dur": dur})


func busy() -> bool:
	return not _cur.is_empty() or not _queue.is_empty()


func advance(dt: float) -> void:
	time += dt
	if _cur.is_empty() and not _queue.is_empty():
		_cur = _queue.pop_front()
		_t = 0.0
		_start = {"x": rig.root.x, "crouch": rig.crouch,
			"hl": rig.hand_target_l, "hr": rig.hand_target_r}
	if not _cur.is_empty():
		_t += dt
		_apply(_cur, _t)
		if _t >= float(_cur["dur"]):
			_finish(_cur)
			_cur = {}
	else:
		_interactive(dt)
	# Natural sway.
	rig.root.x += sin(time * 1.3) * sway * dt
	rig.bend = sin(time * 0.7) * 0.02


func _ease(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


func _apply(a: Dictionary, t: float) -> void:
	var dur := float(a["dur"])
	var u := t / dur
	var h := rig.height
	match a["type"]:
		"idle":
			pass
		"step":
			rig.root.x = lerpf(_start["x"], a["x"], _ease(u))
			target_x = a["x"]
			# small dip while stepping
			rig.lift = -sin(u * PI) * 0.015
		"jump":
			# Crouch-prepare, take off, land.
			var jh := float(a["h"])
			if u < 0.2:
				rig.crouch = 0.15 * sin(u / 0.2 * PI * 0.5)
				rig.lift = 0.0
			elif u < 0.85:
				var k := (u - 0.2) / 0.65
				rig.crouch = 0.0
				rig.lift = 4.0 * jh * k * (1.0 - k)
			else:
				rig.lift = 0.0
				rig.crouch = 0.12 * sin((u - 0.85) / 0.15 * PI)
		"crouch":
			var tin := float(a["in"])
			var amt := float(a["amount"])
			if t < tin:
				rig.crouch = amt * _ease(t / tin)
			elif t < tin + float(a["hold"]):
				rig.crouch = amt
			else:
				rig.crouch = amt * (1.0 - _ease((t - tin - float(a["hold"])) / tin))
		"hands_up":
			var k := _ease(t / 0.3) * (1.0 - _ease((t - dur + 0.3) / 0.3))
			var together: bool = a["together"]
			var sw := h * 0.115
			var lt := Vector3(sw * 0.85 if together else -0.05 * h, 0.30 * h, -0.02)
			var rt := Vector3(-sw * 0.85 if together else 0.05 * h, 0.30 * h, -0.02)
			rig.hand_target_l = _rest(-1).lerp(lt, k)
			rig.hand_target_r = _rest(1).lerp(rt, k)
		"wave":
			var side := float(a["side"])
			var base := Vector3(side * 0.12 * h, 0.12 * h, -0.05)
			var w := base + Vector3(sin(t * 9.0) * 0.06 * h, 0, 0)
			if side > 0:
				rig.hand_target_r = w
			else:
				rig.hand_target_l = w
		"flap":
			var ph := sin(t * TAU * float(a["rate"]))
			var y := ph * 0.13 * h
			rig.hand_target_l = Vector3(-0.27 * h, y, 0.0)
			rig.hand_target_r = Vector3(0.27 * h, y, 0.0)
		"reach":
			var side := float(a["side"])
			var mv := float(a["move"])
			var from = _start["hl"] if side < 0 else _start["hr"]
			if from == null:
				from = _rest(int(side))
			var p: Vector3 = (from as Vector3).lerp(a["target"], _ease(t / mv))
			if side < 0:
				rig.hand_target_l = p
			else:
				rig.hand_target_r = p
		"fidget":
			# shuffle feet, look around, scratch head, shift weight – all small.
			rig.root.x = _start["x"] + sin(t * 2.1) * 0.035 * h / 1.15
			rig.lift = maxf(0.0, sin(t * 6.0)) * 0.012
			rig.crouch = maxf(0.0, sin(t * 1.7)) * 0.08
			rig.hand_target_r = Vector3(0.05 * h, -0.05 * h + sin(t * 3.0) * 0.08 * h, -0.08)
			rig.bend = sin(t * 1.1) * 0.12


func _finish(a: Dictionary) -> void:
	match a["type"]:
		"jump":
			rig.lift = 0.0
			rig.crouch = 0.0
		"crouch":
			rig.crouch = 0.0
		"step":
			rig.lift = 0.0
		"hands_up", "wave", "flap":
			rig.hand_target_l = null
			rig.hand_target_r = null
		"fidget":
			rig.root.x = _start["x"]
			rig.lift = 0.0
			rig.crouch = 0.0
			rig.hand_target_r = null
			rig.bend = 0.0


func _rest(side: int) -> Vector3:
	var h := rig.height
	return Vector3(side * 0.05 * h, -0.30 * h, -0.02)


## Keyboard-driven behaviour when no scripted action is running.
func _interactive(dt: float) -> void:
	rig.root.x = move_toward(rig.root.x, target_x, dt * 1.4)
	if _jump_t >= 0.0:
		_jump_t += dt
		var k := _jump_t / 0.5
		if k >= 1.0:
			_jump_t = -1.0
			rig.lift = 0.0
		else:
			rig.lift = 4.0 * _jump_h * k * (1.0 - k)
	rig.crouch = move_toward(rig.crouch, crouch_target, dt * 4.0)
	var h := rig.height
	if hands_up:
		rig.hand_target_l = Vector3(0.1 * h, 0.30 * h, -0.02)
		rig.hand_target_r = Vector3(-0.1 * h, 0.30 * h, -0.02)
	elif flapping:
		var y := sin(time * TAU * 2.0) * 0.13 * h
		rig.hand_target_l = Vector3(-0.27 * h, y, 0.0)
		rig.hand_target_r = Vector3(0.27 * h, y, 0.0)
	else:
		rig.hand_target_l = null
		rig.hand_target_r = mouse_hand


func start_jump(h := 0.12) -> void:
	if _jump_t < 0.0:
		_jump_t = 0.0
		_jump_h = h


func frame() -> BodyFrame:
	return rig.make_frame(id, rng, noise)
