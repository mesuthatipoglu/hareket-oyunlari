extends Node
## Headless test:  godot --headless --path game res://games/kaleci/tests/test_kaleci.tscn

var failures := 0
var passes := 0
var game: Node


func check(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
		print("  ok: ", msg)
	else:
		failures += 1
		print("  FAIL: ", msg)


func wait_frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func wait_idle(max_frames := 600) -> void:
	var i := 0
	while game._active_count() > 0 and i < max_frames:
		await get_tree().process_frame
		i += 1


func _ready() -> void:
	var child := VirtualChild.new(1.05)
	child.noise = 0.0
	Kinect.use_script_child(child)
	game = (load("res://games/kaleci/kaleci.tscn") as PackedScene).instantiate()
	add_child(game)
	game.auto_spawn = false
	await wait_frames(30)
	game._countdown = 0.01
	await wait_frames(10)
	check(game.running, "game running after countdown")
	check(game.body.tracked, "virtual child tracked")

	# 1. a ball arriving at the hand is saved
	child.reach(1.0, Vector3(0.25, 0.25, 0.0), 0.3, 3.0)
	await wait_frames(60)
	var hand: Vector2 = game.hand_screen(1)
	print("  hand at ", hand)
	game.fire_at(hand, 0.6)
	await wait_idle()
	check(game.saves == 1 and game.goals == 0, "ball at the hand is saved (saves=%d goals=%d)" % [game.saves, game.goals])
	check(game.score > 0, "score increased (%d)" % game.score)

	# 2. a ball far from the child is a goal (level 1 allows goals, no fail)
	var far := Vector2(480, 330)
	check(far.distance_to(game.hand_screen(1)) > 400 and far.distance_to(game.hand_screen(-1)) > 400, "far target is away from both hands")
	game.fire_at(far, 0.6)
	await wait_idle()
	check(game.goals == 1 and game.saves == 1, "ball far away is a goal (saves=%d goals=%d)" % [game.saves, game.goals])

	# 3. body blocks on level 1
	var chest: Vector2 = game.body_screen(game.body.joint(KJ.SPINE_MID))
	game.fire_at(chest, 0.6)
	await wait_idle()
	check(game.saves == 2, "ball at the chest is blocked on level 1 (saves=%d)" % game.saves)

	# 4. other hand, left side
	child.reach(-1.0, Vector3(-0.3, 0.3, 0.0), 0.3, 3.0)
	await wait_frames(60)
	var lh: Vector2 = game.hand_screen(-1)
	game.fire_at(lh, 0.6)
	await wait_idle()
	check(game.saves == 3, "left hand save (saves=%d)" % game.saves)

	# 5. hand moving into the ball's path in time
	game.auto_spawn = false
	game.fire_at(Vector2(1400, 600), 1.0)
	var c2 := VirtualChild.new(1.05)
	c2.noise = 0.0
	c2.step_to(0.25, 0.4).reach(1.0, Vector3(0.3, 0.0, 0.0), 0.3, 2.0)
	Kinect.use_script_child(c2)
	await wait_idle()
	print("  saves after moving child: ", game.saves, " goals ", game.goals)

	# 6. level completes: set target and feed hand-aimed balls
	Kinect.use_script_child(child)
	await wait_frames(60)
	game.saves = 0
	game.goals = 0
	game.target_saves = 3
	var done := false
	for i in 4:
		game.fire_at(game.hand_screen(1), 0.5)
		await wait_idle()
	var w := 0
	while not game.finished and w < 900:
		await get_tree().process_frame
		w += 1
	check(game.finished, "level completes after reaching the target (saves=%d)" % game.saves)
	check(game._stars() == 3, "3 stars with all saves (stars=%d)" % game._stars())

	# 7. level 6+ difficulty settings and two kickers
	game._begin_level(6)
	game.auto_spawn = false
	await wait_frames(5)
	check(game._kickers[1].visible, "second kicker on level 6")
	check(game.body_counts == false, "body no longer blocks on level 6")
	var rect: Rect2 = game._aim_rect()
	check(rect.size.x > 600, "aim rect wide on level 6 (%s)" % str(rect))
	game._countdown = 0.01
	await wait_frames(5)
	# every level can be started without errors
	for lv in range(1, 11):
		game._begin_level(lv)
		game._countdown = 0.01
		game.auto_spawn = true
		await wait_frames(20)
		check(game.target_saves >= 10, "level %d starts (target %d, allowed goals %d)" % [lv, game.target_saves, game.goals_allowed])
	game.auto_spawn = false

	print("\n%d passed, %d failed" % [passes, failures])
	get_tree().quit(1 if failures > 0 else 0)
