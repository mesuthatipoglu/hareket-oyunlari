extends Node
## Headless test:  godot --headless --path game res://games/balon_patlat/tests/test_balon_patlat.tscn
## Drives the game with a scripted VirtualChild (no camera). Frames are stepped manually.

const DT := 1.0 / 60.0
var failures := 0
var checks := 0
var game: Node2D
var child: VirtualChild


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		print("  FAIL: ", msg)
	else:
		print("  ok: ", msg)


func step(n: int) -> void:
	for i in n:
		Kinect.step(DT)
		game._process(DT)


func _ready() -> void:
	Kinect.set_process(false)
	child = VirtualChild.new(1.05, 3)
	child.noise = 0.0
	child.sway = 0.0
	Kinect.use_script_child(child)
	child.idle(1.0)
	var packed: PackedScene = load("res://games/balon_patlat/balon_patlat.tscn")
	game = packed.instantiate()
	add_child(game)
	game.set_process(false)
	game.auto_spawn = false
	step(30)
	check(Kinect.body.tracked, "scripted child is tracked")
	step(200)  # countdown 3 s
	check(game.running, "level started after countdown")
	var start_score: int = game.score

	# 1. touching a balloon pops it and adds score (right hand at its resting position)
	var hp: Vector2 = game.hand_screen(1)
	var b: Object = game.spawn_balloon(0, 1, hp + Vector2(30, 20), 0.0, 100.0)
	check(b != null and b.alive, "balloon spawned")
	step(3)
	check(not b.alive, "touching the balloon pops it")
	check(game.score > start_score, "score increased (%d -> %d)" % [start_score, game.score])
	check(game.progress == 1, "progress counts the pop")

	# 2. forgiving hit radius: balloon (r=100) 130 px from the hand still pops (r*1.15 + 48 = 163)
	hp = game.hand_screen(-1)
	b = game.spawn_balloon(0, 2, hp + Vector2(0, -130), 0.0, 100.0)
	step(3)
	check(not b.alive, "forgiving radius: balloon 130 px away pops")
	b = game.spawn_balloon(0, 2, hp + Vector2(0, -400), 0.0, 100.0)
	step(3)
	check(b.alive, "a balloon far away does not pop")
	b.alive = false

	# 3. scripted reach: the hand moves to a target, balloon placed there pops
	child.reach(1, Vector3(0.22, 0.35, -0.1), 0.4, 1.5)
	var before: int = game.score
	step(40)
	hp = game.hand_screen(1)
	b = game.spawn_balloon(0, 3, hp, 0.0, 90.0)
	step(4)
	check(not b.alive and game.score > before, "reaching with the scripted hand pops a balloon")

	# 4. levels: colour mission (level 3) – wrong colour does not count
	game._begin_level(3)
	step(200)
	check(game.mission_ci >= 0, "level 3 has a colour mission")
	game.auto_spawn = false
	hp = game.hand_screen(1)
	var wrong: int = (game.mission_ci + 1) % 6
	var s0: int = game.score
	var p0: int = game.progress
	b = game.spawn_balloon(0, wrong, hp, 0.0, 100.0)
	step(5)
	check(b.alive, "wrong colour balloon is not popped")
	check(game.score == s0 and game.progress == p0, "wrong colour gives no score / progress")
	b.alive = false
	var rb: Object = game.spawn_balloon(0, game.mission_ci, hp, 0.0, 100.0)
	step(3)
	check(not rb.alive and game.score > s0 and game.progress == p0 + 1, "mission colour counts")
	# special balloons ignore the mission colour
	s0 = game.score
	b = game.spawn_balloon(1, 0, hp, 0.0, 100.0)  # star
	step(3)
	check(not b.alive and game.score >= s0 + 50, "star balloon gives a bonus")
	s0 = game.score
	b = game.spawn_balloon(2, 0, hp, 0.0, 100.0)  # gold
	step(3)
	check(not b.alive and game.score >= s0 + 150, "golden balloon gives a big bonus")

	# 5. cloud: small penalty, never below zero
	game._begin_level(5)
	step(200)
	game.auto_spawn = false
	hp = game.hand_screen(1)
	s0 = game.score
	b = game.spawn_balloon(3, 0, hp, 0.0, 100.0)
	step(3)
	check(not b.alive and game.score == maxi(0, s0 - 5), "cloud pops with a small penalty (%d -> %d)" % [s0, game.score])
	check(game.score >= 0, "score never negative")

	# 6. big balloon needs both hands
	game._begin_level(7)
	step(200)
	game.auto_spawn = false
	# one hand alone is not enough (hands at rest are ~500 px apart)
	var rp0: Vector2 = game.hand_screen(1)
	b = game.spawn_balloon(4, 0, rp0, 0.0, 90.0)
	b.hover_y = -1.0
	b.sway = 0.0
	b.r = 90.0
	b.x0 = rp0.x
	step(10)
	check(b.alive, "big balloon needs two hands (one hand does not pop it)")
	b.alive = false

	child.reach(1, Vector3(-0.12, 0.05, -0.15), 0.3, 0.05)
	child.reach(-1, Vector3(0.12, 0.05, -0.15), 0.3, 3.0)
	step(60)
	var rp: Vector2 = game.hand_screen(1)
	var lp: Vector2 = game.hand_screen(-1)
	b = game.spawn_balloon(4, 0, (rp + lp) * 0.5, 0.0, 90.0)
	b.hover_y = -1.0
	b.pos = (rp + lp) * 0.5
	b.x0 = b.pos.x
	b.sway = 0.0
	b.r = 150.0
	# both hands are ~0.5 m apart at rest -> within r*1.15+48 of the centre?
	var d_r: float = rp.distance_to(b.pos)
	var d_l: float = lp.distance_to(b.pos)
	print("  (hands %.0f / %.0f px from big balloon centre, reach %.0f)" % [d_l, d_r, b.r * 1.15 + 48.0])
	step(5)
	check(not b.alive, "big balloon pops when both hands touch it")
	# 7. a level completes by reaching the goal
	game._begin_level(1)
	step(200)
	game.auto_spawn = false
	hp = game.hand_screen(1)
	var guard := 0
	while not game.finished and guard < 40:
		game.spawn_balloon(0, guard % 6, hp, 0.0, 100.0)
		step(3)
		guard += 1
	check(game.finished and game.progress >= game.goal, "level completes after %d pops" % game.progress)
	check(Config.unlocked_level("") >= 0, "result flow ran")

	# 8. natural play: auto spawning with the idle child, levels 1 and 10, for 20 s each
	for lv in [1, 10]:
		game._begin_level(lv)
		game.auto_spawn = true
		step(200)
		var max_alive := 0
		for i in 1200:
			step(1)
			var n := 0
			for bb in game.balloons:
				if bb.alive:
					n += 1
			max_alive = maxi(max_alive, n)
			if game.finished:
				break
		check(max_alive > 0 and max_alive <= 24, "level %d: balloons spawn (max alive %d)" % [lv, max_alive])

	# 9. timeout on level 1 never fails
	game._begin_level(1)
	game.auto_spawn = false
	step(200)
	game.time_left = 0.05
	step(10)
	check(game.finished, "level 1 ends on timeout (no fail)")

	print("\n%d checks, %d failed" % [checks, failures])
	get_tree().quit(1 if failures > 0 else 0)
