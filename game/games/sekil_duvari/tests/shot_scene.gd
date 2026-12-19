extends Node
## Screenshot helper: godot --path game res://games/sekil_duvari/tests/shot_scene.tscn -- --level=N --shots=t1:path1,t2:path2
## (needs a display; run through Xvfb). Plays the level with the scripted child.

var game: Node
var player: SekilAutoPlayer
var t := 0.0
var shots: Array = []
var level := 1


func _ready() -> void:
	var shot_args := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--level="):
			level = int(a.substr(8))
		elif a.begins_with("--shots="):
			shot_args = a.substr(8)
	for s in shot_args.split(","):
		var kv := s.split(":", true, 1)
		if kv.size() == 2:
			shots.append([float(kv[0]), kv[1]])
	Games.current = Games.get_info("sekil_duvari")
	Games.start_level = level
	game = load("res://games/sekil_duvari/sekil_duvari.tscn").instantiate()
	add_child(game)
	player = SekilAutoPlayer.new(game)
	Kinect.use_script_child(player.child)


func _process(dt: float) -> void:
	t += dt
	player.update(dt)
	for s in shots.duplicate():
		if t >= float(s[0]):
			get_viewport().get_texture().get_image().save_png(s[1])
			print("shot ", s[1], " t=", t)
			shots.erase(s)
	if shots.is_empty():
		get_tree().quit()
