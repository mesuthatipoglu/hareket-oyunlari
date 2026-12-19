extends Node
## Dev/test helpers driven by command-line arguments (after `--`):
##   --shot=/tmp/a.png --shot-time=3     save a screenshot after N seconds, then quit
##   --goto=menu|calibration|settings|game:<id>
##   --hand=0.5,0.4                      simulated hand position (with --sim)
##   --sim-actions=jump,crouch,left,right,exit   scripted moves for the simulated child (1.5 s apart)
##   --quit-after=N

var _shot := ""
var _shot_time := 3.0
var _t := 0.0
var _quit_after := -1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			_shot = a.substr(7)
		elif a.begins_with("--shot-time="):
			_shot_time = float(a.substr(12))
		elif a.begins_with("--quit-after="):
			_quit_after = float(a.substr(13))
		elif a.begins_with("--hand="):
			var v := a.substr(7).split(",")
			Kinect.sim_hand_uv = Vector2(float(v[0]), float(v[1]))
		elif a.begins_with("--goto="):
			var g := a.substr(7)
			_goto.call_deferred(g)
		elif a.begins_with("--sim-actions="):
			_actions.call_deferred(a.substr(14).split(","))


func _goto(g: String) -> void:
	await get_tree().create_timer(0.3).timeout
	if g == "menu":
		Games.go_menu()
	elif g == "calibration":
		Games.open_calibration()
	elif g == "settings":
		Games.open_settings()
	elif g.begins_with("game:"):
		Games.start_game(g.substr(5))


func _actions(list: PackedStringArray) -> void:
	await get_tree().create_timer(1.5).timeout
	var c: VirtualChild = Kinect.sim_child
	for a in list:
		match a:
			"jump": c.jump(0.12, 0.5)
			"crouch": c.crouch(0.8, 0.8)
			"left": c.step_to(-0.3)
			"right": c.step_to(0.3)
			"center": c.step_to(0.0)
			"exit": c.hands_together_up(3.0)
			"tpose": c.reach(-1, Vector3(-0.35, 0, 0), 0.4, 2.0).reach(1, Vector3(0.35, 0, 0), 0.4, 2.0)
			"wait": c.idle(1.5)
		c.idle(1.0)


func _process(dt: float) -> void:
	_t += dt
	if _shot != "" and _t >= _shot_time:
		var img := get_viewport().get_texture().get_image()
		img.save_png(_shot)
		print("screenshot: ", _shot)
		_shot = ""
		if _quit_after < 0.0:
			get_tree().quit()
	if _quit_after > 0.0 and _t >= _quit_after:
		get_tree().quit()
