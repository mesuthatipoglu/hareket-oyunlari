extends MotionGame
## Minimal example game: stand in a lane, jump, duck; touch the star with a hand.
## Copy this structure for new games.

var _player: ColorRect
var _star: Node2D
var _lane_x := [560.0, 960.0, 1360.0]


func _game_ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color("203a5a")
	bg.size = Vector2(1920, 1080)
	add_child(bg)
	_player = ColorRect.new()
	_player.size = Vector2(160, 240)
	_player.color = UIStyle.ORANGE
	add_child(_player)
	_star = Node2D.new()
	add_child(_star)
	_star.draw.connect(func() -> void: _star.draw_circle(Vector2.ZERO, 60, UIStyle.YELLOW))
	lane_changed.connect(func(_l: int) -> void: Audio.play_sfx("click"))
	jumped.connect(func() -> void:
		Audio.play_sfx("jump")
		add_score(1))
	Audio.play_music("res://assets/audio/music/summer_park.ogg")


func _start_level(_level: int) -> void:
	_star.position = Vector2(1500, 300)
	set_hud_text("Yıldıza elinle dokun!")


func _game_process(dt: float) -> void:
	var target := Vector2(_lane_x[lane + 1] - 80, 700 - (120 if crouching else 0))
	_player.position = _player.position.lerp(target, clampf(dt * 10.0, 0.0, 1.0))
	_player.size.y = 120.0 if crouching else 240.0
	for side in [-1, 1]:
		if hand_screen(side).distance_to(_star.position) < 90:
			add_score(10)
			_star.position = Vector2(randf_range(300, 1600), randf_range(200, 500))
			Audio.play_sfx("coin")
	if score >= 50:
		level_complete(3)
