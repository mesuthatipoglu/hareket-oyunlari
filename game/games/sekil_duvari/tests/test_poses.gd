extends Node
## Headless pose-matching test:
##   godot --headless --path game res://games/sekil_duvari/tests/test_poses.tscn
## Every pose is performed by a virtual child (heights 1.04 / 1.28, noise 0.008 / 0.02), with
## both the widest and the narrowest tolerance. The pose itself must match, every other pose must not.

const KinectInputScript := preload("res://core/kinect/kinect_input.gd")
var failures := 0
var passes := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
	else:
		failures += 1
		print("  FAIL: ", msg)


func _ready() -> void:
	var ids := SekilPoses.IDS
	# confusion[tol_name][performed][target] = number of runs in which the target matched
	var conf := {"wide": {}, "narrow": {}}
	var runs := 0
	var seed := 1
	for tolname in ["wide", "narrow"]:
		for id in ids:
			conf[tolname][id] = {}
			for t in ids:
				conf[tolname][id][t] = 0
	for id in ids:
		for height in [1.04, 1.28]:
			for noise in [0.008, 0.02]:
				seed += 1
				runs += 1
				var res := _perform(id, height, noise, seed)
				for tolname in ["wide", "narrow"]:
					for t in ids:
						if res[tolname][t]:
							conf[tolname][id][t] += 1
	for tolname in ["wide", "narrow"]:
		print("\n== Confusion matrix (%s tolerance): rows = performed, columns = target; entries = runs matched (of 4)" % tolname)
		var hdr := "%-9s" % ""
		for t in ids:
			hdr += " %-4s" % t.substr(0, 4)
		print(hdr)
		for id in ids:
			var line := "%-9s" % id
			for t in ids:
				line += " %-4d" % conf[tolname][id][t]
			print(line)
		for id in ids:
			for t in ids:
				var n: int = conf[tolname][id][t]
				if id == t:
					check(n == 4, "%s tolerance: pose %s matched only %d/4 runs" % [tolname, id, n])
				else:
					check(n == 0, "%s tolerance: %s wrongly matched target %s in %d/4 runs" % [tolname, id, t, n])
	# The exit gesture (both hands together above the head) must never count as a pose.
	var exit_res := _exit_gesture()
	for t in ids:
		check(not exit_res[t], "hands together above head matched pose %s" % t)
	print("\n%d runs, %d checks passed, %d failed" % [runs, passes, failures])
	get_tree().quit(1 if failures > 0 else 0)


## Returns {"wide": {target: bool}, "narrow": {...}}: did the target's hold time get reached.
func _perform(id: String, height: float, noise: float, seed: int) -> Dictionary:
	var child := SekilPoseChild.new(height, seed)
	child.noise = noise
	child.idle(10.0)
	var ki: Node = KinectInputScript.new()
	ki.port = 0
	add_child(ki)
	ki.set_process(false)
	ki.use_script_child(child)
	var dt := 1.0 / 60.0
	for i in 90:  # establish the standing baseline
		ki.step(dt)
	child.set_pose(id, 0.5)
	var matchers := {"wide": {}, "narrow": {}}
	var hit := {"wide": {}, "narrow": {}}
	for tolname in matchers:
		for t in SekilPoses.IDS:
			matchers[tolname][t] = SekilPoses.Matcher.new()
			hit[tolname][t] = false
	# 0.5 s transition + 1.5 s hold
	for i in 120:
		ki.step(dt)
		for tolname in matchers:
			var tol := 0.0 if tolname == "wide" else 1.0
			for t in SekilPoses.IDS:
				if matchers[tolname][t].update(ki.body, t, tol, dt):
					hit[tolname][t] = true
	ki.queue_free()
	return hit


func _exit_gesture() -> Dictionary:
	var hit := {}
	for t in SekilPoses.IDS:
		hit[t] = false
	for height in [1.04, 1.28]:
		var child := VirtualChild.new(height, 7)
		child.idle(1.5).hands_together_up(2.0)
		var ki: Node = KinectInputScript.new()
		ki.port = 0
		add_child(ki)
		ki.set_process(false)
		ki.use_script_child(child)
		var ms := {}
		for t in SekilPoses.IDS:
			ms[t] = SekilPoses.Matcher.new()
		var dt := 1.0 / 60.0
		for i in 230:
			ki.step(dt)
			if i < 115 or i > 222:
				continue  # only judge while the hands are really up
			for t in SekilPoses.IDS:
				if ms[t].update(ki.body, t, 0.0, dt):
					hit[t] = true
		ki.queue_free()
	return hit
