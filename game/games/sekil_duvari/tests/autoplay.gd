class_name SekilAutoPlayer
extends RefCounted
## Plays the game with a scripted SekilPoseChild: strikes the pose of the front wall once it
## is `react` seconds old, steps to the right lane. Used by the level test and the screenshot scene.

var child: SekilPoseChild
var game: Node
var react := 1.0
var skip_every := 0       # if > 0, ignore every n-th wall (child does nothing)
var _last_key := ""
var _timer := 0.0
var _wall_no := 0
var _lazy := false


func _init(p_game: Node, height := 1.15, noise := 0.008) -> void:
	game = p_game
	child = SekilPoseChild.new(height, 3)
	child.noise = noise


func update(dt: float) -> void:
	var tgt: Dictionary = game.current_target
	if tgt.is_empty():
		return
	var key := "%s|%d|%s" % [tgt["pose"], tgt["lane"], str(tgt["ready"])]
	if key != _last_key:
		_last_key = key
		_timer = react
		if bool(tgt["ready"]):
			_wall_no += 1
			_lazy = skip_every > 0 and _wall_no % skip_every == 0
	if _timer > 0.0:
		_timer -= dt
		if _timer <= 0.0:
			if _lazy:
				child.set_pose("", 0.4)
				child.target_x = 0.0
			else:
				child.set_pose(tgt["pose"], 0.5)
				child.target_x = float(tgt["lane"]) * 0.32
