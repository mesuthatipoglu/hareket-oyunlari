extends Node
## Level-completion test (no camera):
##   godot --headless --path game res://games/sekil_duvari/tests/test_level.tscn
## A scripted child plays levels 1, 4, 6 and 10 (and a "lazy" child that ignores every 2nd wall,
## and one that does nothing). Every level must finish (never a game over), good players earn 3 stars.

var failures := 0
var passes := 0
var _saved_cfg := ""


func check(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
	else:
		failures += 1
		print("  FAIL: ", msg)


func _ready() -> void:
	if FileAccess.file_exists("user://settings.cfg"):
		_saved_cfg = FileAccess.get_file_as_string("user://settings.cfg")
	Kinect.set_process(false)
	Games.current = Games.get_info("sekil_duvari")
	check(Games.current != null, "game registered in the menu")
	# [level, react seconds, skip_every, min stars, height, noise, label]
	var cases := [
		[1, 0.8, 0, 3, 1.04, 0.008, "age-4 child, level 1"],
		[4, 0.6, 0, 3, 1.04, 0.02, "age-4 child, noisy, level 4"],
		[6, 0.5, 0, 3, 1.28, 0.008, "age-8 child, level 6 (lanes)"],
		[10, 0.3, 0, 2, 1.28, 0.008, "age-8 child, level 10"],
		[3, 0.8, 2, 1, 1.15, 0.008, "lazy child (skips every 2nd wall), level 3"],
		[2, 0.8, 1, 1, 1.15, 0.008, "child who never reacts, level 2"],
	]
	for c in cases:
		await _play(c)
	print("\n%d checks passed, %d failed" % [passes, failures])
	if _saved_cfg != "":
		var f := FileAccess.open("user://settings.cfg", FileAccess.WRITE)
		f.store_string(_saved_cfg)
		f.close()
	get_tree().quit(1 if failures > 0 else 0)


func _play(c: Array) -> void:
	var lv: int = c[0]
	Games.start_level = lv
	var game: Node = load("res://games/sekil_duvari/sekil_duvari.tscn").instantiate()
	add_child(game)
	game.set_process(false)
	var ap := SekilAutoPlayer.new(game, c[4], c[5])
	ap.react = c[1]
	ap.skip_every = c[2]
	Kinect.use_script_child(ap.child)
	var dt := 1.0 / 30.0
	var t := 0.0
	var max_walls_seen := 0
	var max_lane_abs := 0
	var errs_before := 0
	while not game.finished and t < 220.0:
		ap.update(dt)
		Kinect.step(dt)
		game._process(dt)
		t += dt
		max_lane_abs = maxi(max_lane_abs, absi(game.lane))
	var r: Dictionary = game.result
	print("  level %-2d %-44s finished=%s t=%5.1fs walls %2d/%2d stars=%s score=%d" % [
		lv, c[6], str(game.finished), t, r.get("hits", -1), r.get("total", -1), str(r.get("stars", "-")), game.score])
	check(game.finished, "%s: level finished" % c[6])
	check(r.has("stars") and int(r["stars"]) >= int(c[3]), "%s: stars >= %d" % [c[6], c[3]])
	check(t >= 30.0 and t <= 150.0, "%s: duration %.0fs within 30–150 s" % [c[6], t])
	if lv >= 6:
		check(max_lane_abs == 1, "%s: lanes were used" % c[6])
	game.queue_free()
	await get_tree().process_frame
