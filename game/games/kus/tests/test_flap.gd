extends Node
## Headless FlapDetector test:  godot --headless --path game res://games/kus/tests/test_flap.tscn
## Real flaps (VirtualChild.flap, rates 1–3 Hz, two child heights, two noise levels) must be
## detected; standing, fidgeting, waving and stepping must never flap (30 s each).

const Flap := preload("res://games/kus/kus_flap.gd")
const KinectInputScript := preload("res://core/kinect/kinect_input.gd")

var failures := 0
var passes := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
	else:
		failures += 1
		print("  FAIL: ", msg)


## Runs the child until its queue is empty and returns the flap times.
func run_child(child: VirtualChild, tail := 0.5) -> Array[float]:
	var ki: Node = KinectInputScript.new()
	ki.port = 0
	add_child(ki)
	ki.set_process(false)
	ki.use_script_child(child)
	var det := Flap.new()
	var times: Array[float] = []
	det.flapped.connect(func(_s: float) -> void: times.append(ki._time))
	var dt := 1.0 / 60.0
	var left := tail
	var guard := 0
	while (child.busy() or left > 0.0) and guard < 60 * 120:
		guard += 1
		if not child.busy():
			left -= dt
		ki.step(dt)
		det.update(ki.body, dt)
	ki.queue_free()
	return times


func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	print("== Flap detection")
	for h: float in [1.04, 1.28]:
		for noise: float in [0.008, 0.02]:
			for rate: float in [1.0, 1.5, 2.0, 3.0]:
				var c := VirtualChild.new(h, 11 + int(rate * 10))
				c.noise = noise
				c.idle(1.2).flap(8.0, rate)
				var times := run_child(c)
				var expected: float = 8.0 * rate
				var n := float(times.size())
				print("  h=%.2f noise=%.3f rate=%.1f Hz: %d flaps (expected %d)" % [h, noise, rate, times.size(), int(expected)])
				check(n >= expected * 0.85, "h=%.2f noise=%.3f rate=%.1f detected %d < 85%% of %d" % [h, noise, rate, times.size(), int(expected)])
				check(n <= expected * 1.15 + 1.0, "h=%.2f noise=%.3f rate=%.1f too many flaps %d" % [h, noise, rate, times.size()])
	print("== False flaps over 30 s")
	for h: float in [1.04, 1.28]:
		for noise: float in [0.008, 0.02]:
			var cases := {
				"idle": func(c: VirtualChild) -> void: c.idle(30.0),
				"fidget": func(c: VirtualChild) -> void: c.fidget(30.0),
				"wave": func(c: VirtualChild) -> void: c.wave(15.0, 1.0).wave(15.0, -1.0),
				"steps": func(c: VirtualChild) -> void:
					for i in 15:
						c.step_to(0.3 if i % 2 == 0 else -0.3, 0.5)
						c.idle(1.5),
				"jump+crouch": func(c: VirtualChild) -> void:
					for i in 6:
						c.jump().idle(1.0).crouch().idle(1.0)
					c.idle(10.0),
			}
			for name: String in cases.keys():
				var c := VirtualChild.new(h, 5)
				c.noise = noise
				c.idle(1.2)
				(cases[name] as Callable).call(c)
				var times := run_child(c)
				print("  h=%.2f noise=%.3f %-12s false flaps: %d" % [h, noise, name, times.size()])
				check(times.size() == 0, "h=%.2f noise=%.3f %s: %d false flaps" % [h, noise, name, times.size()])
	print("\n%d passed, %d failed (%.1f s)" % [passes, failures, (Time.get_ticks_msec() - t0) / 1000.0])
	get_tree().quit(1 if failures > 0 else 0)
