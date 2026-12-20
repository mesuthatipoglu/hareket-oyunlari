class_name MotionGame
extends Node
## Base class for every game. Extend it, put it on the root node of your game scene and override:
##
##   func _game_ready() -> void            # build the world once
##   func _start_level(level: int) -> void # (re)start a level; called at start and on "next"/"again"
##   func _game_process(dt: float) -> void # per-frame game logic (not called while paused/finished)
##
## Movement input (already filtered, scaled to the child's body, works for Kinect and webcams):
##   lane_changed(lane)         -1 / 0 / 1: where the player stands (left / middle / right)
##   jumped                     a jump started
##   crouch_started / crouch_ended
##   lane, crouching, body       current state; body is the BodyState (joints in metres)
##   hand_screen(side)          screen position of a hand (side -1 left, 1 right) in a
##                              mirror view where the whole body fits the screen
##   body_screen(world_pos)     same mapping for any joint (e.g. body.joint(KJ.HEAD))
##
## Flow helpers: add_score(n), level_complete(stars), game_over(), set_hud_text(),
## show_banner(text). Difficulty: `age` (4..8 – smaller is easier) and `level`.
##
## Do NOT ask the player to hold both hands together above the head: that is the exit gesture.

signal lane_changed(lane: int)
signal jumped
signal crouch_started
signal crouch_ended

var game_id := ""
var level := 1
var score := 0
var age := 6
var lane := 0
var crouching := false
var body: BodyState
var running := false
var finished := false

var lane_tracker := LaneTracker.new()
var jump_detector := JumpDetector.new()
var crouch_detector := CrouchDetector.new()

var _hud: CanvasLayer
var _score_label: Label
var _level_label: Label
var _hud_text: Label
var _banner: Label
var _results: Control
var _lost_pause := false
const MAX_STEP := 1.0 / 30.0
var _countdown := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	body = Kinect.body
	age = Config.player_age()
	if Games.current != null:
		game_id = Games.current.id
		level = Games.start_level
	lane_tracker.lane_changed.connect(func(l: int) -> void:
		lane = l
		lane_changed.emit(l))
	jump_detector.jumped.connect(func() -> void: jumped.emit())
	crouch_detector.crouch_started.connect(func() -> void:
		crouching = true
		crouch_started.emit())
	crouch_detector.crouch_ended.connect(func() -> void:
		crouching = false
		crouch_ended.emit())
	Kinect.player_lost.connect(_on_player_lost)
	_build_hud()
	Overlay.cursor_enabled = false
	_game_ready()
	_begin_level(level)


## Override points --------------------------------------------------------------------------
func _game_ready() -> void:
	pass


func _start_level(_level: int) -> void:
	pass


func _game_process(_dt: float) -> void:
	pass


## Difficulty helper: lerps from `easy` (level 1, age 4) to `hard` (last level, age 8).
func difficulty(easy: float, hard: float, max_level := 10) -> float:
	var lv := clampf(float(level - 1) / maxf(1.0, max_level - 1.0), 0.0, 1.0)
	var ag := clampf((age - 4) / 4.0, 0.0, 1.0)
	return lerpf(easy, hard, lv * (0.6 + 0.4 * ag))


func _process(dt: float) -> void:
	lane_tracker.update(body, dt)
	jump_detector.update(body, dt)
	crouch_detector.update(body, dt)
	if _countdown > 0.0:
		var before := int(ceil(_countdown))
		_countdown -= dt
		var now := int(ceil(_countdown))
		_banner.text = str(now) if _countdown > 0.0 else "Başla!"
		if now != before and _countdown > 0.0:
			Audio.play_sfx("tick")
		if _countdown <= 0.0:
			Audio.play_sfx("go")
			running = true
			_hide_banner_later()
		return
	if running and not finished:
		# On a slow PC (under 30 fps) run the game logic in steps of at most 1/30 s, so the game
		# keeps real-time speed (games clamp long frames to keep their physics stable).
		var steps := clampi(ceili(dt / MAX_STEP), 1, 3)
		var sdt := dt / steps
		for i in steps:
			if not running or finished:
				break
			_game_process(sdt)


## Mirror-view mapping: the body's home position is the screen centre, floor near the bottom,
## and about 1.3 body heights fit vertically. Returns viewport pixels.
func body_screen(p: Vector3) -> Vector2:
	var vp := get_viewport().get_visible_rect().size
	var h := maxf(body.height, 0.8)
	var view_h := h * 1.3
	var px := vp.y / view_h
	var x := vp.x * 0.5 + (p.x - body.center_x) * px
	var y := vp.y * 0.96 - p.y * px
	return Vector2(x, y)


func hand_screen(side: int) -> Vector2:
	return body_screen(body.joint(KJ.HAND_R if side > 0 else KJ.HAND_L))


## Flow ------------------------------------------------------------------------------------

func _begin_level(lv: int) -> void:
	level = lv
	finished = false
	running = false
	_hide_results()
	_level_label.text = "Bölüm %d" % level
	_start_level(level)
	_banner.visible = true
	_countdown = 3.0


func add_score(n: int) -> void:
	score += n
	_score_label.text = str(score)
	var tw := create_tween()
	_score_label.scale = Vector2.ONE * 1.3
	tw.tween_property(_score_label, "scale", Vector2.ONE, 0.2)


func set_hud_text(t: String) -> void:
	_hud_text.text = t


func show_banner(text: String, seconds := 1.5) -> void:
	_banner.text = text
	_banner.visible = true
	_banner.scale = Vector2.ONE * 0.6
	var tw := create_tween()
	tw.tween_property(_banner, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(seconds)
	tw.tween_callback(func() -> void: _banner.visible = false)


func _hide_banner_later() -> void:
	get_tree().create_timer(0.6).timeout.connect(func() -> void:
		if _countdown <= 0.0:
			_banner.visible = false)


## Call when the level is won. stars: 1..3
func level_complete(stars := 3) -> void:
	if finished:
		return
	finished = true
	running = false
	Audio.play_sfx("win")
	var info := Games.current
	var max_level := info.max_level if info else 10
	Config.unlock_level(game_id, mini(level + 1, max_level))
	var record := Config.submit_score(game_id, score)
	_show_results("Harika!" if stars >= 3 else "Bravo!", stars, record, level < max_level)


## Call when the player loses (e.g. out of lives).
func game_over() -> void:
	if finished:
		return
	finished = true
	running = false
	Audio.play_sfx("lose")
	var record := Config.submit_score(game_id, score)
	_show_results("Tekrar deneyelim!", 0, record, false)


func _on_player_lost() -> void:
	if running and not finished:
		running = false
		_lost_pause = true
		_banner.text = "Neredesin?"
		_banner.visible = true
		Kinect.player_found.connect(_on_player_back, CONNECT_ONE_SHOT)


func _on_player_back() -> void:
	if _lost_pause:
		_lost_pause = false
		_countdown = 3.0


## HUD ---------------------------------------------------------------------------------------

func _build_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.layer = 10
	add_child(_hud)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(root)
	_score_label = UIStyle.label("0", 84)
	_score_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_score_label.position = Vector2(-420, 20)
	_score_label.size = Vector2(380, 110)
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_score_label.pivot_offset = Vector2(380, 55)
	root.add_child(_score_label)
	_level_label = UIStyle.label("Bölüm 1", 52)
	_level_label.position = Vector2(40, 30)
	_level_label.size = Vector2(400, 80)
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	root.add_child(_level_label)
	_hud_text = UIStyle.label("", 48)
	_hud_text.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_hud_text.position = Vector2(-500, 30)
	_hud_text.size = Vector2(1000, 80)
	root.add_child(_hud_text)
	_banner = UIStyle.label("", 180, UIStyle.YELLOW, 24)
	_banner.set_anchors_preset(Control.PRESET_CENTER)
	_banner.position = Vector2(-700, -160)
	_banner.size = Vector2(1400, 320)
	_banner.pivot_offset = Vector2(700, 160)
	root.add_child(_banner)
	_results = Control.new()
	_results.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_results.visible = false
	root.add_child(_results)


func _hide_results() -> void:
	_results.visible = false
	for c in _results.get_children():
		c.queue_free()
	Overlay.cursor_enabled = false


func _show_results(title: String, stars: int, record: bool, has_next: bool) -> void:
	_hide_results()
	_results.visible = true
	Overlay.cursor_enabled = true
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_results.add_child(dim)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.panel(UIStyle.BG_MID, 60, 10, UIStyle.YELLOW))
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(1300, 760)
	panel.position = Vector2(-650, -380)
	_results.add_child(panel)
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 24)
	panel.add_child(vb)
	vb.add_child(UIStyle.label(title, 110, UIStyle.YELLOW, 18))
	var star_row := HBoxContainer.new()
	star_row.alignment = BoxContainer.ALIGNMENT_CENTER
	star_row.add_theme_constant_override("separation", 30)
	for i in 3:
		var s := StarIcon.new()
		s.filled = i < stars
		s.custom_minimum_size = Vector2(140, 140)
		star_row.add_child(s)
		s.pop_in(0.2 + i * 0.25)
	vb.add_child(star_row)
	var sc := UIStyle.label("Puan: %d%s" % [score, "   YENİ REKOR!" if record else ""], 64)
	vb.add_child(sc)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 50)
	vb.add_child(hb)
	if has_next:
		var nb := HoverButton.new()
		nb.text = "Sonraki"
		nb.base_color = UIStyle.GREEN
		nb.custom_minimum_size = Vector2(340, 200)
		nb.font_size = 64
		nb.pressed.connect(func() -> void: _begin_level(level + 1))
		hb.add_child(nb)
	var again := HoverButton.new()
	again.text = "Tekrar"
	again.base_color = UIStyle.ORANGE
	again.custom_minimum_size = Vector2(340, 200)
	again.font_size = 64
	again.pressed.connect(func() -> void:
		score = 0
		_score_label.text = "0"
		_begin_level(level))
	hb.add_child(again)
	var menu := HoverButton.new()
	menu.text = "Menü"
	menu.base_color = UIStyle.BLUE
	menu.custom_minimum_size = Vector2(340, 200)
	menu.font_size = 64
	menu.pressed.connect(Games.go_menu)
	hb.add_child(menu)
