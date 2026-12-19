extends Node
## Pose recogniser test (no camera):
##   godot --headless --path game res://games/dans/tests/test_poses.tscn
## For every move and heights 1.04/1.28 and noise 0.008/0.02 asserts that the move is recognised
## and no other move is recognised while it is held. Prints a confusion matrix.

var failures := 0
var matrix := {}  # expected -> {recognised -> count}
var trials := 0
var misses := {}
var false_pos := {}


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures += 1
		print("  FAIL: ", msg)


func _ready() -> void:
	Kinect.set_process(false)
	var moves: Array = DanceData.MOVES.keys()
	for m: String in moves:
		matrix[m] = {}
	var seeds := 3
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seeds="):
			seeds = int(a.substr(8))
	for m: String in moves:
		for h in [1.04, 1.28]:
			for noise in [0.008, 0.02]:
				for sd in seeds:
					_trial(m, h, noise, 100 + sd * 7)
	_report(moves)
	print("poses: %d trials, %d failures" % [trials, failures])
	get_tree().quit(1 if failures > 0 else 0)


func _trial(move: String, h: float, noise: float, sd: int) -> void:
	var c := VirtualChild.new(h, sd)
	c.noise = noise
	c.idle(1.6)
	DancePoseScript.queue_pose(c, move, 1.6)
	c.idle(0.4)
	Kinect.use_script_child(c)
	var lane_t := LaneTracker.new()
	var jump_d := JumpDetector.new()
	var crouch_d := CrouchDetector.new()
	var rec := DanceRecognizer.new()
	jump_d.jumped.connect(rec.notify_jump)
	var dt := 1.0 / 60.0
	var t := 0.0
	var pose_start := 1.6 + 0.9  # reach takes ~0.9 s (two arms) / steps 0.35 s
	var got := {}
	var total := 1.6 + 0.9 + 1.6 + 0.4
	while t < total:
		Kinect.step(dt)
		var b := Kinect.body
		lane_t.update(b, dt)
		jump_d.update(b, dt)
		crouch_d.update(b, dt)
		rec.update(b, dt, lane_t.lane, crouch_d.crouching)
		t += dt
		if t > pose_start + 0.35 or (move == "jump" and t > 1.7):
			# steady-state window (or the whole motion for events)
			for m: String in DanceData.MOVES:
				if rec.ready(m):
					got[m] = true
	trials += 1
	var exp_ok: bool = got.has(move)
	var tag := "%s h=%.2f n=%.3f s=%d" % [move, h, noise, sd]
	if not exp_ok:
		misses[tag] = true
		check(false, "%s not recognised (got %s)" % [tag, str(got.keys())])
	for g: String in got:
		matrix[move][g] = int(matrix[move].get(g, 0)) + 1
		if g != move:
			false_pos[tag] = g
			check(false, "%s also recognised %s" % [tag, g])


func _report(moves: Array) -> void:
	print("Confusion matrix (rows: performed move, columns: recognised; counts of trials)")
	var hdr := "%-9s" % ""
	for m: String in moves:
		hdr += "%-9s" % m.substr(0, 8)
	print(hdr)
	for m: String in moves:
		var line := "%-9s" % m.substr(0, 8)
		for g: String in moves:
			line += "%-9d" % int(matrix[m].get(g, 0))
		print(line)
