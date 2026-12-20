extends Control
## Main menu: pick the player, pick a game – all with the hand cursor.

var _player_buttons := {}
var _grid: GridContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Overlay.exit_gesture_enabled = false
	Overlay.cursor_enabled = true
	Audio.play_music("res://assets/audio/music/menu.ogg")
	add_child(MenuBackground.new())

	var title := UIStyle.label("Hareket Oyunları", 104, UIStyle.YELLOW, 20)
	title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	title.position = Vector2(-700, 4)
	title.size = Vector2(1400, 140)
	add_child(title)

	# Player selector (top-left)
	var players := HBoxContainer.new()
	players.position = Vector2(106, 150)
	players.add_theme_constant_override("separation", 24)
	add_child(players)
	var who := UIStyle.label("Kim oynuyor?", 44)
	who.custom_minimum_size = Vector2(300, 110)
	players.add_child(who)
	for id in Config.profiles.keys():
		var p: Dictionary = Config.profiles[id]
		var b := HoverButton.new()
		b.text = "%s (%d)" % [p.get("name", id), int(p.get("age", 6))]
		b.font_size = 44
		b.dwell_time = 1.0
		b.custom_minimum_size = Vector2(330, 110)
		b.pressed.connect(_select_player.bind(id))
		players.add_child(b)
		_player_buttons[id] = b
	_refresh_players()

	# Game cards (+ one cell for the camera view): 4 per row, 5 smaller ones when there are many
	var cells := Games.games.size() + 1
	var cols := 4 if cells <= 8 else 5
	var card_size := Vector2(400, 300) if cols == 4 else Vector2(342, 268)
	var hsep := 36 if cols == 4 else 26
	_grid = GridContainer.new()
	_grid.columns = cols
	_grid.add_theme_constant_override("h_separation", hsep)
	_grid.add_theme_constant_override("v_separation", 30 if cols == 4 else 24)
	_grid.set_anchors_preset(Control.PRESET_CENTER)
	add_child(_grid)
	var i := 0
	for info in Games.games:
		var card := GameCard.new()
		card.info = info
		card.base_color = info.color if info.color != Color.BLACK else UIStyle.GAME_COLORS[i % 7]
		card.custom_minimum_size = card_size
		card.compact = cols > 4
		card.pressed.connect(Games.start_game.bind(info.id))
		_grid.add_child(card)
		i += 1
	if Games.games.is_empty():
		var l := UIStyle.label("Henüz oyun yok", 64)
		_grid.add_child(l)
	# The next free cell shows what the camera sees, so the player knows they are being tracked.
	var cam := CameraView.new()
	cam.caption = "Kamera"
	cam.caption_size = 28
	cam.custom_minimum_size = card_size
	_grid.add_child(cam)
	_grid.position = Vector2(960 - (card_size.x * cols + hsep * (cols - 1)) / 2.0, 290 if cols == 4 else 282)

	# Bottom row: calibration, settings, quit
	var bottom := HBoxContainer.new()
	bottom.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.add_theme_constant_override("separation", 40)
	bottom.position = Vector2(-640, -134)
	add_child(bottom)
	var mk := func(text: String, color: Color, cb: Callable) -> HoverButton:
		var b := HoverButton.new()
		b.text = text
		b.base_color = color
		b.font_size = 42
		b.custom_minimum_size = Vector2(400, 112)
		b.pressed.connect(cb)
		bottom.add_child(b)
		return b
	mk.call("Hareket Ayarı", UIStyle.PURPLE, Games.open_calibration)
	mk.call("Ayarlar", UIStyle.BLUE, Games.open_settings)
	mk.call("Çıkış", UIStyle.RED, func() -> void:
		Overlay.confirm("Oyundan çıkılsın mı?", func() -> void: get_tree().quit()))

	var src := Label.new()
	src.add_theme_font_size_override("font_size", 21)
	src.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	src.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	src.position = Vector2(-312, -40)
	src.size = Vector2(300, 36)
	src.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(src)
	var upd := func(_n := "") -> void: src.text = "Kamera: " + Kinect.source_name()
	upd.call()
	Kinect.source_changed.connect(upd)


func _select_player(id: String) -> void:
	Config.profile = id
	Config.save_settings()
	_refresh_players()
	# New player: re-establish their body baseline.
	if Kinect.body.tracked:
		Kinect.body.reset(Kinect.body.id)


func _refresh_players() -> void:
	for id in _player_buttons.keys():
		var b: HoverButton = _player_buttons[id]
		b.set_color(UIStyle.GREEN if id == Config.profile else UIStyle.BG_MID.lightened(0.15))
