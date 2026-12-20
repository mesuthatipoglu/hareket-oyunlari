extends RefCounted
## Randomised gesture accuracy benchmark on virtual children of different sizes,
## sensor placements and noise levels. Runs without any camera.
##
## For each trial a scripted child performs a sequence of moves; we count expected
## detections (true positives) and unexpected ones (false positives).

const KinectInputScript := preload("res://core/kinect/kinect_input.gd")

var results := {}  # gesture -> {"expected": n, "hit": n, "false": n}
var log_lines: PackedStringArray = []
var debug_jump := false
var debug_from := 0.0
var debug_to := 0.0


func _stat(name: String) -> Dictionary:
	if not results.has(name):
		results[name] = {"expected": 0, "hit": 0, "false": 0, "lat": 0.0}
	return results[name]


## Runs `child` through its queue inside a private KinectInput and records detector events
## with timestamps. Returns Array of [time, event].
func _simulate(host: Node, child: VirtualChild, sensors: Array = [], webcam_primary := false, extra_time := 0.5) -> Array:
	var ki: Node = KinectInputScript.new()
	ki.port = 0
	host.add_child(ki)
	ki.set_process(false)
	ki.use_script_child(child, sensors)
	if webcam_primary:
		ki.sim_primary_floor = false
		ki.sim_primary_z_scale = 1.1
	var lane := LaneTracker.new()
	var jump := JumpDetector.new()
	var crouch := CrouchDetector.new()
	var exitg := ExitGesture.new()
	var events: Array = []
	var t := 0.0
	var dt := 1.0 / 60.0
	var tail := extra_time
	var last_lane := 0
	var was_crouch := false
	while child.busy() or tail > 0.0:
		if not child.busy():
			tail -= dt
		ki.step(dt)
		t += dt
		var b: BodyState = ki.body
		var l := lane.update(b, dt)
		if l != last_lane:
			events.append([t, "lane%d" % l])
			last_lane = l
		if debug_jump and b.has_baseline and t > debug_from and t < debug_to:
			print("t=%.2f rise=%.3f vy=%.2f feet=%.3f noise=%.4f H=%.2f" % [t, b.hip_rise(), b.velocity[KJ.SPINE_BASE].y, b.feet_rise(), b.noise, b.height])
		if jump.update(b, dt):
			events.append([t, "jump"])
		var c := crouch.update(b, dt)
		if c and not was_crouch:
			events.append([t, "crouch"])
		was_crouch = c
		var before := exitg.progress
		exitg.update(b, dt)
		if exitg.progress >= 1.0 and before < 1.0:
			events.append([t, "exit"])
		if t > 120.0:
			break
	ki.queue_free()
	return events


func _count(events: Array, name: String, t0: float, t1: float) -> int:
	var n := 0
	for e in events:
		if e[1] == name and e[0] >= t0 and e[0] <= t1:
			n += 1
	return n


## Records the last `n` queued actions of `child` as one segment; returns the new time.
func _seg(segs: Array, child: VirtualChild, t: float, n: int, tag: String, expect: String) -> float:
	var dur := 0.0
	for i in n:
		dur += float(child._queue[child._queue.size() - 1 - i]["dur"])
	segs.append([tag, t, t + dur, expect])
	return t + dur


## mode: "kinect" (Kinect only), "webcam" (one webcam-like source), "fused" (Kinect + webcam),
## "two_webcams".
func run(host: Node, trials := 60, seed := 12345, mode := "kinect") -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for trial in trials:
		# Children (4-8) and adults: 0.98 m – 1.90 m.
		var height := rng.randf_range(0.98, 1.38) if rng.randf() < 0.6 else rng.randf_range(1.5, 1.9)
		var child := VirtualChild.new(height, rng.randi())
		child.noise = rng.randf_range(0.004, 0.014)
		child.rig.sensor_height = rng.randf_range(0.55, 1.4)
		child.rig.sensor_tilt_deg = rng.randf_range(-16.0, 6.0)
		child.rig.root = Vector3(rng.randf_range(-0.3, 0.3), 0.0, rng.randf_range(1.8, 3.2))
		var home := child.rig.root.x
		# Build the script; segs = [tag, t_start, t_end, expected_event or ""].
		var segs: Array = []
		var t := 0.0
		child.idle(1.2); t += 1.2
		var step := rng.randf_range(0.17, 0.32) * height / 1.15
		t = _seg(segs, child.step_to(home + step, rng.randf_range(0.25, 0.5)).idle(0.8), t, 2, "step_r", "lane1")
		t = _seg(segs, child.step_to(home, 0.4).idle(0.8), t, 2, "back_c", "lane0")
		t = _seg(segs, child.step_to(home - step, rng.randf_range(0.25, 0.5)).idle(0.8), t, 2, "step_l", "lane-1")
		t = _seg(segs, child.step_to(home, 0.4).idle(1.0), t, 2, "back_c2", "lane0")
		# Webcams cannot measure depth, so very small hops are not reliable there: test real jumps.
		var jh := (rng.randf_range(0.05, 0.14) if mode in ["kinect", "fused"] else rng.randf_range(0.08, 0.16)) * maxf(1.0, height / 1.2)
		t = _seg(segs, child.jump(jh, rng.randf_range(0.4, 0.6)).idle(0.8), t, 2, "jump(%.2fm)" % jh, "jump")
		t = _seg(segs, child.crouch(rng.randf_range(0.55, 0.9), rng.randf_range(0.4, 1.0), rng.randf_range(0.2, 0.35)).idle(0.8), t, 2, "crouch", "crouch")
		t = _seg(segs, child.fidget(3.0), t, 1, "fidget", "")
		t = _seg(segs, child.idle(0.6), t, 1, "idle2", "")
		t = _seg(segs, child.wave(2.0, 1.0 if rng.randf() < 0.5 else -1.0), t, 1, "wave", "")
		t = _seg(segs, child.hands_up_apart(2.5).idle(0.6), t, 2, "hands_apart", "")
		t = _seg(segs, child.hands_together_up(2.6).idle(0.5), t, 2, "exit", "exit")
		var sensors: Array = []
		match mode:
			"webcam", "two_webcams":
				# Webcam-like: noisier, depth estimated (scale error), no measured floor.
				child.noise *= 2.0
				child.rig.sensor_tilt_deg = rng.randf_range(-8.0, 8.0)
			"fused":
				sensors = [{"src": "cam0", "height": rng.randf_range(0.5, 1.3), "tilt": 0.0, "x": rng.randf_range(-0.6, 0.6),
					"noise": child.noise * 2.0, "z_scale": rng.randf_range(0.85, 1.15), "floor": false}]
		if mode == "two_webcams":
			sensors = [{"src": "cam1", "height": rng.randf_range(0.5, 1.3), "tilt": 0.0, "x": rng.randf_range(-0.6, 0.6),
				"noise": child.noise, "z_scale": rng.randf_range(0.85, 1.15), "floor": false}]
		var events := _simulate(host, child, sensors, mode in ["webcam", "two_webcams"])
		# Score: each expected event must occur exactly once in its segment; any other events are false.
		var used := {}
		for s in segs:
			if s[3] == "":
				continue
			var st := _stat(s[3].trim_suffix("-1").trim_suffix("1").trim_suffix("0") if s[3].begins_with("lane") else s[3])
			st["expected"] += 1
			var n := _count(events, s[3], s[1], s[2] + 0.05)
			if n >= 1:
				st["hit"] += 1
				# Time from the start of the movement to the detection (includes the movement itself).
				for e in events:
					if e[1] == s[3] and e[0] >= s[1]:
						st["lat"] += e[0] - s[1]
						break
			else:
				log_lines.append("MISS trial=%d %s h=%.2f noise=%.3f tilt=%.1f sens=%.2f z=%.2f" % [
					trial, s[0], height, child.noise, child.rig.sensor_tilt_deg, child.rig.sensor_height, child.rig.root.z])
			for e in events:
				if e[1] == s[3] and e[0] >= s[1] and e[0] <= s[2] + 0.05 and not used.has(e) and n >= 1:
					used[e] = true
					break
		for e in events:
			if used.has(e):
				continue
			var st2 := _stat(e[1].trim_suffix("-1").trim_suffix("1").trim_suffix("0") if e[1].begins_with("lane") else e[1])
			st2["false"] += 1
			var seg_name := "?"
			for s in segs:
				if e[0] >= s[1] and e[0] <= s[2]:
					seg_name = s[0]
			log_lines.append("FALSE trial=%d %s at %.2fs during %s h=%.2f noise=%.3f" % [trial, e[1], e[0], seg_name, height, child.noise])
	return results
