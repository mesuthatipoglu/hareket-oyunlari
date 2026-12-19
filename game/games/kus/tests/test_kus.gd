extends Node
## Headless gameplay test (no camera, no rendering):
##   godot --headless --path game res://games/kus/tests/test_kus.tscn
## Drives the real game scene with a scripted VirtualChild and steps frames manually.

const KusScene := preload("res://games/kus/kus.tscn")

var failures := 0
var passes := 0
var game: Node
var child: VirtualChild


func check(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
		print("  ok:   ", msg)
	else:
		failures += 1
		print("  FAIL: ", msg)


func make_game(lv: int, h := 1.15) -> void:
	if game != null:
		game.queue_free()
		await get_tree().process_frame
	Games.start_level = lv
	child = VirtualChild.new(h, 3)
	child.noise = 0.008
	Kinect.set_process(false)
	Kinect.use_script_child(child)
	game = KusScene.instantiate()
	add_child(game)
	game.set_process(false)
	game._begin_level(lv)
	# standing still: body baseline; the 3-2-1 countdown runs meanwhile
	step_for(3.6)


func step_for(seconds: float, pilot := false) -> void:
	var dt := 1.0 / 60.0
	var n := int(seconds / dt)
	for i in n:
		if pilot:
			game.autopilot(child)
		Kinect.step(dt)
		game._process(dt)
		if game.finished:
			break


func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	print("== Bird physics (level 1)")
	await make_game(1)
	check(game.running, "game is running after the countdown")
	var y0: float = game.by
	var s0: float = game.s
	child.flapping = true
	step_for(3.0)
	var y1: float = game.by
	print("  flapping 3 s: y %.2f -> %.2f, flaps %d, rate %.1f Hz" % [y0, y1, game.flaps_total, game.flap.rate])
	check(y1 > y0 + 1.5, "bird gains height when flapping (%.2f -> %.2f)" % [y0, y1])
	check(game.s > s0 + 10.0, "bird flies forward")
	child.flapping = false
	step_for(1.0)
	var y2: float = game.by
	step_for(3.0)
	var y3: float = game.by
	print("  gliding 3 s: y %.2f -> %.2f" % [y2, y3])
	check(y3 < y2 - 0.8, "bird descends when gliding (%.2f -> %.2f)" % [y2, y3])
	check(y3 > y2 - 4.5, "glide is slow (%.2f per 3 s)" % (y2 - y3))
	print("== Steering")
	child.target_x = 0.25 * 1.15
	step_for(3.0)
	var xr: float = game.bx
	child.target_x = -0.25 * 1.15
	step_for(4.0)
	var xl: float = game.bx
	print("  stepping right: x=%.2f, left: x=%.2f" % [xr, xl])
	check(xr > 2.0, "stepping right moves the bird right (%.2f)" % xr)
	check(xl < -2.0, "stepping left moves the bird left (%.2f)" % xl)
	child.target_x = 0.0
	step_for(3.0)
	check(absf(game.bx) < 1.0, "returns to the middle (%.2f)" % game.bx)
	for lv in [1, 4, 7, 10]:
		print("== Scripted pilot completes level %d" % lv)
		await make_game(lv, 1.04 if lv % 2 == 1 else 1.28)
		var t_start: float = game.t_game
		step_for(220.0, true)
		var n: int = game.rings.size()
		print("  level %d: %d/%d rings, %d flaps, %d bumps, game time %.1f s, state %s, score %d" % [lv, game.rings_got, n, game.flaps_total, game.hits, game.t_game - t_start, game.state, game.score])
		check(game.finished, "level %d is completed (state=%s)" % [lv, game.state])
		check(game.state == "done", "bird landed in the nest")
		check(float(game.rings_got) / n >= (0.7 if lv == 1 else 0.4), "level %d rings collected %d/%d" % [lv, game.rings_got, n])
		check(game.t_game - t_start >= 55.0 and game.t_game - t_start <= 125.0, "level %d lasts %.0f s (55–125 s)" % [lv, game.t_game - t_start])
	print("\n%d passed, %d failed (%.1f s)" % [passes, failures, (Time.get_ticks_msec() - t0) / 1000.0])
	get_tree().quit(1 if failures > 0 else 0)
