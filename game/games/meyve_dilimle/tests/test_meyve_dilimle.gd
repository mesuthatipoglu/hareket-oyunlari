extends Node
## Headless test:  godot --headless --path game res://games/meyve_dilimle/tests/test_meyve_dilimle.tscn
## 1) slicing rules with a scripted VirtualChild (real body pipeline),
## 2) whole levels played by a "bot child" that moves one hand with limited speed and reach,
##    to check that the levels are winnable and that nothing breaks during long play.

const DT := 1.0 / 60.0
const K := preload("res://games/meyve_dilimle/md_mesh.gd").K
var failures := 0
var checks := 0
var game: Node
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


func new_game(lv: int, player_age: int) -> void:
	if game != null:
		game.queue_free()
		await get_tree().process_frame
	var packed: PackedScene = load("res://games/meyve_dilimle/meyve_dilimle.tscn")
	game = packed.instantiate()
	add_child(game)
	game.set_process(false)
	game.auto_spawn = false
	game.age = player_age
	await get_tree().process_frame
	game._compute_bounds()
	game._begin_level(lv)
	step(200)  # countdown


func alive_whole() -> int:
	var n := 0
	for p in game.pieces:
		if p.alive and p.whole:
			n += 1
	return n


func alive_halves() -> int:
	var n := 0
	for p in game.pieces:
		if p.alive and not p.whole:
			n += 1
	return n


func _ready() -> void:
	Kinect.set_process(false)
	child = VirtualChild.new(1.05, 3)
	child.noise = 0.0
	child.sway = 0.0
	Kinect.use_script_child(child)
	child.idle(1.0)
	await rules()
	await bot_levels()
	print("\n%d checks, %d failed" % [checks, failures])
	get_tree().quit(1 if failures > 0 else 0)


# ---------------------------------------------------------------------------------------------
func rules() -> void:
	print("== rules (scripted child)")
	await new_game(1, 6)
	check(Kinect.body.tracked, "scripted child is tracked")
	check(game.running, "level started after countdown")
	check(game._ytop - game._ybot > 7.0 and game._xmax > 3.0 and game._xmin < -3.0, "screen plane bounds (%.1f..%.1f, %.1f..%.1f)" % [game._xmin, game._xmax, game._ybot, game._ytop])
	game._gravity = 0.0

	# 1. level 1: a touch slices (small children)
	var hp: Vector2 = game.hand_screen(1)
	var p: Object = game.spawn_fruit_at_screen(K.APPLE, hp + Vector2(20, -10))
	step(3)
	check(not p.whole, "level 1: touching a fruit slices it")
	check(alive_halves() == 2, "slicing makes two halves")
	check(game.progress == 1 and game.score == 1, "progress and score count the slice")

	# 2. a resting hand does not slice when touch slicing is off (later levels)
	game._touch_ok = false
	for q in game.pieces:
		game._release(q)
	p = game.spawn_fruit_at_screen(K.ORANGE, game.hand_screen(1) + Vector2(10, 0))
	step(30)
	check(p.whole, "resting hand does not slice (no swipe)")
	# 3. a swipe slices it
	child.wave(2.0, 1.0)
	var sliced := false
	for i in 90:
		step(1)
		if not p.whole:
			sliced = true
			break
		if i == 20:
			# put the fruit where the hand is now (it moves left/right)
			game._release(p)
			p = game.spawn_fruit_at_screen(K.ORANGE, game.hand_screen(1))
	check(sliced, "a hand swipe slices the fruit")
	check(game._blade[1], "swipe speed turns the blade on (%.0f px/s, threshold %.0f)" % [game._speed[1], game._thresh])
	settle()
	check(not game._blade[1], "blade turns off when the hand rests")

	# 4. special fruits
	child.wave(3.0, 1.0)
	step(20)
	var s0: int = game.score
	var pr0: int = game.progress
	await slice_at_hand(K.GOLD)
	check(game.score - s0 >= 5 and game.progress - pr0 == 2, "golden apple: +5 points, +2 progress")
	await slice_at_hand(K.ICE)
	check(game.slow_t > 3.0, "ice crystal starts slow motion")
	await slice_at_hand(K.STAR)
	check(game.frenzy_t > 3.0, "rainbow star starts fruit rain")
	game.auto_spawn = true
	var before := alive_whole()
	step(60)
	check(alive_whole() > before + 2, "fruit rain throws many fruits (%d)" % alive_whole())
	game.auto_spawn = false
	game.frenzy_t = 0.0
	for q in game.pieces:
		game._release(q)
	settle()

	# 5. spiky ball: hurts only with a swipe, costs a heart from level 3
	game.max_hearts = 3
	game.hearts = 3
	p = game.spawn_fruit_at_screen(K.SPIKY, game.hand_screen(1) + Vector2(5, 0))
	step(20)
	check(p.alive and game.hearts == 3, "resting hand near a spiky ball: nothing happens")
	game._release(p)
	child.wave(2.0, 1.0)
	step(20)
	var hit := false
	for i in 60:
		if i % 6 == 0:
			for q in game.pieces:
				game._release(q)
			game.spawn_fruit_at_screen(K.SPIKY, game.hand_screen(1))
		step(1)
		if game.hearts < 3:
			hit = true
			break
	check(hit and game.spiky_hits == 1, "swiping a spiky ball costs a heart")
	for q in game.pieces:
		game._release(q)

	# 6. combo: three fruits on one swipe line
	settle()
	game._combo_n = [0, 0]
	var sc0: int = game.score
	game.hand_override = [null, Vector2(500, 500)]
	step(3)
	for x in [700.0, 900.0, 1100.0]:
		game.spawn_fruit_at_screen(K.APPLE, Vector2(x, 500))
	for i in 20:
		game.hand_override = [null, Vector2(500 + i * 50, 500)]
		step(1)
	step(30)
	check(game.score - sc0 >= 6, "3 fruits in one swipe: 3 + combo bonus 3 (got %d)" % (game.score - sc0))
	game.hand_override = []

	# 7. a fruit that falls unsliced counts as missed
	for q in game.pieces:
		game._release(q)
	game._gravity = 6.0
	var m0: int = game.missed
	game.spawn_fruit(K.LEMON, Vector3(-6.5, 3.0, 0.0), Vector3(0, 2.0, 0))
	step(200)
	check(game.missed == m0 + 1, "unsliced fruit counts as missed")

	# 8. reaching the goal ends the level with stars; running out of time on level 1 still wins
	game.progress = game.goal - 1
	game._touch_ok = true
	game._gravity = 0.0
	game.spawn_fruit_at_screen(K.APPLE, game.hand_screen(1))
	step(3)
	check(game.finished and game.progress >= game.goal, "glass full: level complete")
	await new_game(1, 6)
	game.time_left = 0.05
	step(5)
	check(game.finished, "time over on level 1 still completes (1 star)")


## Waits until the scripted child has finished its actions and the hand is still.
func settle() -> void:
	var n := 0
	while child.busy() and n < 600:
		step(1)
		n += 1
	step(30)


func slice_at_hand(kind: int) -> void:
	for i in 60:
		if i % 5 == 0:
			for q in game.pieces:
				if q.alive and q.whole:
					game._release(q)
			game.spawn_fruit_at_screen(kind, game.hand_screen(1))
		step(1)
		var any := false
		for q in game.pieces:
			if q.alive and q.whole:
				any = true
		if not any:
			return


# ---------------------------------------------------------------------------------------------
## Bot child: one hand, limited speed, sees fruit only after `react` seconds, reaches only a part of
## the screen, avoids spiky balls.
func bot_play(lv: int, player_age: int, speed: float, react: float, reach: Rect2, seconds: float) -> Dictionary:
	await new_game(lv, player_age)
	game.auto_spawn = true
	var hand := Vector2(960, 650)
	var target: Object = null
	var goal_pt := Vector2.ZERO
	var t := 0.0
	var max_alive := 0
	while t < seconds and not game.finished:
		# choose a target
		if target == null or not target.alive or not target.whole:
			target = null
			var best := 1e9
			for p in game.pieces:
				if not p.alive or not p.whole or p.kind == K.SPIKY or p.age < react:
					continue
				var sp: Vector2 = game._cam.unproject_position(p.pos)
				if not reach.has_point(sp):
					continue
				var d := sp.distance_to(hand)
				if d < best:
					best = d
					target = p
		var dest := hand
		if target != null:
			var sp: Vector2 = game._cam.unproject_position(target.pos)
			# swipe through: aim 160 px past the fruit on the line from the hand
			var dir := (sp - hand)
			dest = sp + (dir.normalized() * 160.0 if dir.length() > 1.0 else Vector2(160, 0))
			# avoid spiky balls on the way
			for p in game.pieces:
				if p.alive and p.whole and p.kind == K.SPIKY:
					var ss: Vector2 = game._cam.unproject_position(p.pos)
					if game._seg_dist(ss, hand, dest) < p.radius * game._ppm(p.pos) + 40.0:
						dest = hand + (hand - ss).normalized() * 30.0
		goal_pt = dest
		hand = hand.move_toward(goal_pt, speed * DT)
		game.hand_override = [null, hand]
		step(1)
		t += DT
		max_alive = maxi(max_alive, alive_whole() + alive_halves())
	var won: bool = game.finished and game.progress >= game.goal
	return {"won": won, "progress": game.progress, "goal": game.goal, "time": t, "missed": game.missed,
		"spiky": game.spiky_hits, "max_alive": max_alive, "sliced": game.sliced}


func bot_levels() -> void:
	print("== bot child plays whole levels")
	# a slow 4-year-old: 700 px/s, reacts after 0.45 s, reaches the middle of the screen only
	var small := Rect2(470, 150, 980, 700)
	var r: Dictionary = await bot_play(1, 4, 700.0, 0.45, small, 90.0)
	print("  L1 age 4: ", r)
	check(r["won"], "level 1 is winnable by a slow small child (%d/%d in %.0f s)" % [r["progress"], r["goal"], r["time"]])
	check(float(r["time"]) < 75.0, "level 1 takes under 75 s")
	r = await bot_play(3, 6, 900.0, 0.4, Rect2(330, 100, 1260, 800), 90.0)
	print("  L3 age 6: ", r)
	check(r["won"], "level 3 winnable by a 6-year-old (%d/%d)" % [r["progress"], r["goal"]])
	check(int(r["spiky"]) <= 1, "careful player rarely hits spiky balls (%d)" % r["spiky"])
	r = await bot_play(6, 8, 1300.0, 0.3, Rect2(200, 60, 1520, 880), 100.0)
	print("  L6 age 8: ", r)
	check(r["won"], "level 6 winnable by an 8-year-old (%d/%d)" % [r["progress"], r["goal"]])
	r = await bot_play(10, 8, 1600.0, 0.25, Rect2(120, 40, 1680, 920), 110.0)
	print("  L10 age 8: ", r)
	check(int(r["progress"]) >= int(r["goal"]) * 0.6, "level 10 is hard but doable (%d/%d)" % [r["progress"], r["goal"]])
	check(int(r["max_alive"]) < 40, "pool never full (max %d pieces)" % r["max_alive"])
	# idle player: nothing breaks, fruit is missed, level 3+ is lost by time
	r = await bot_play(4, 6, 0.0, 99.0, Rect2(0, 0, 1, 1), 100.0)
	print("  L4 idle: ", r)
	check(game.finished and int(r["progress"]) == 0 and int(r["missed"]) > 10, "idle player: fruits fall, level ends (missed %d)" % r["missed"])
