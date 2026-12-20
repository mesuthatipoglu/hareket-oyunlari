extends Node
## Headless test runner:  godot --headless --path game res://tests/test_runner.tscn -- [--trials=N]

var failures := 0
var passes := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
	else:
		failures += 1
		print("  FAIL: ", msg)


func _ready() -> void:
	var trials := 60
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--trials="):
			trials = int(a.substr(9))
	print("== Packet round-trip")
	_test_packet()
	print("== Floor alignment")
	_test_floor()
	print("== Hand cursor reaches the whole screen")
	_test_cursor()
	for mode in ["kinect", "webcam", "fused", "two_webcams"]:
		print("== Gesture accuracy, %s (%d virtual children)" % [mode, trials])
		var acc = preload("res://tests/gesture_accuracy.gd").new()
		var t0 := Time.get_ticks_msec()
		var res: Dictionary = acc.run(self, trials, 12345, mode)
		for line in acc.log_lines.slice(0, 40):
			print("  ", line)
		for g in res.keys():
			var r: Dictionary = res[g]
			var rate: float = 100.0 * r["hit"] / maxf(1.0, r["expected"])
			print("  %-8s detected %3d/%3d (%.1f%%)  false positives %d  mean time to detect %.2f s" % [
				g, r["hit"], r["expected"], rate, r["false"], r["lat"] / maxf(1.0, r["hit"])])
			check(rate >= 97.0, "%s/%s detection rate %.1f%% < 97%%" % [mode, g, rate])
			check(r["false"] <= maxi(1, int(r["expected"] * 0.02)), "%s/%s false positives %d" % [mode, g, r["false"]])
		print("  (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0))
	print("\n%d passed, %d failed" % [passes, failures])
	get_tree().quit(1 if failures > 0 else 0)


func _test_packet() -> void:
	var rig := SkeletonRig.new()
	var f := rig.make_frame("42")
	var txt := BodyFrame.to_packet(1234, [f], rig.floor_plane())
	var p := BodyFrame.parse_packet(txt)
	check(not p.is_empty(), "packet parses")
	check(p["t"] == 1234, "timestamp")
	check(p["bodies"].size() == 1, "one body")
	var b: BodyFrame = p["bodies"][0]
	check(b.id == "42", "id")
	check(b.joints[KJ.HEAD].distance_to(f.joints[KJ.HEAD]) < 0.001, "head position")
	check(BodyFrame.parse_packet("garbage").is_empty(), "garbage rejected")
	check(BodyFrame.parse_packet('{"v":1,"t":1,"s":1,"hb":1}')["heartbeat"], "heartbeat flag")


func _test_cursor() -> void:
	for h in [1.05, 1.3, 1.75]:
		var c := VirtualChild.new(h, 3)
		c.noise = 0.004
		var ki: Node = preload("res://core/kinect/kinect_input.gd").new()
		ki.port = 0
		add_child(ki)
		ki.set_process(false)
		ki.use_script_child(c)
		var hc := HandCursor.new()
		for i in 90:  # baseline, hands down
			ki.step(1.0 / 60.0)
			hc.update(ki.body, 1.0 / 60.0)
		check(not hc.active, "h=%.2f: hands down -> no cursor" % h)
		for uv in [Vector2(0.5, 0.5), Vector2(0.08, 0.92), Vector2(0.5, 0.95), Vector2(0.92, 0.08), Vector2(0.92, 0.92)]:
			c.mouse_hand = HandCursor.screen_to_right_hand_offset(uv, h)
			for i in 60:
				ki.step(1.0 / 60.0)
				hc.update(ki.body, 1.0 / 60.0)
			check(hc.active and hc.position.distance_to(uv) < 0.1,
				"h=%.2f: cursor at %s (got %s, active %s)" % [h, uv, hc.position, hc.active])
		c.mouse_hand = null
		for i in 60:
			ki.step(1.0 / 60.0)
			hc.update(ki.body, 1.0 / 60.0)
		check(not hc.active, "h=%.2f: hand lowered -> cursor gone" % h)
		ki.queue_free()


func _test_floor() -> void:
	# A tilted, raised sensor must still give floor-relative heights.
	for tilt in [-15.0, -5.0, 0.0, 5.0]:
		var c := VirtualChild.new(1.2, 1)
		c.noise = 0.0
		c.rig.sensor_tilt_deg = tilt
		c.rig.sensor_height = 1.1
		c.idle(1.0)
		var ki: Node = preload("res://core/kinect/kinect_input.gd").new()
		ki.port = 0
		add_child(ki)
		ki.set_process(false)
		ki.use_script_child(c)
		for i in 60:
			ki.step(1.0 / 60.0)
		var head_y: float = ki.body.joints[KJ.HEAD].y
		var expect: float = c.rig.world_joints()[KJ.HEAD].y
		check(absf(head_y - expect) < 0.02, "tilt %.0f: head y %.3f vs %.3f" % [tilt, head_y, expect])
		check(absf(ki.body.height - 1.2) < 0.06, "tilt %.0f: height estimate %.2f" % [tilt, ki.body.height])
		ki.queue_free()
