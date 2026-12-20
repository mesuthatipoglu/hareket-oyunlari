extends Control
## Settings (for parents; works with the mouse and with the hand cursor):
## which cameras to use, sound volume, player names/ages.

var _cam_box: VBoxContainer
var _cam_status: Label
var _thread: Thread
var _found: Array = []
var _music_label: Label
var _sfx_label: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(MenuBackground.new())
	Overlay.cursor_enabled = true

	var title := UIStyle.label("Ayarlar", 100, UIStyle.YELLOW, 18)
	title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	title.position = Vector2(-500, 20)
	title.size = Vector2(1000, 140)
	add_child(title)

	# --- Cameras (left column) ---
	var left := VBoxContainer.new()
	left.position = Vector2(80, 190)
	left.custom_minimum_size = Vector2(980, 0)
	left.add_theme_constant_override("separation", 18)
	add_child(left)
	var h := UIStyle.label("Hangi kameralar kullanılsın?", 52)
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	left.add_child(h)
	var sub := UIStyle.label("Birden fazla seçersen hepsi birlikte kullanılır.", 32, Color(1, 1, 1, 0.8), 6)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	left.add_child(sub)
	_cam_box = VBoxContainer.new()
	_cam_box.add_theme_constant_override("separation", 14)
	left.add_child(_cam_box)
	_cam_status = UIStyle.label("", 34, Color(1, 1, 1, 0.85), 6)
	_cam_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	left.add_child(_cam_status)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	left.add_child(row)
	row.add_child(_button("Kameraları ara", UIStyle.PURPLE, _scan, Vector2(420, 110)))
	row.add_child(_button("Uygula", UIStyle.GREEN, _apply_cameras, Vector2(300, 110)))
	_rebuild_cameras()

	# --- Sound (right column) ---
	var right := VBoxContainer.new()
	right.position = Vector2(1180, 170)
	right.add_theme_constant_override("separation", 10)
	add_child(right)
	var sh := UIStyle.label("Ses", 52)
	sh.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	right.add_child(sh)
	_music_label = UIStyle.label("", 40)
	_sfx_label = UIStyle.label("", 40)
	right.add_child(_volume_row("Müzik", _music_label, "music_volume"))
	right.add_child(_volume_row("Efekt", _sfx_label, "sfx_volume"))
	_update_volume_labels()
	right.add_child(_quality_row())

	var ph := UIStyle.label("Oyuncular", 52)
	ph.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	right.add_child(ph)
	for id in Config.profiles.keys():
		right.add_child(_age_row(id))

	var back := _button("Geri", UIStyle.BLUE, Games.go_menu, Vector2(380, 130))
	back.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	back.position = Vector2(-440, -160)
	add_child(back)


func _exit_tree() -> void:
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()


func _button(text: String, color: Color, cb: Callable, sz: Vector2) -> HoverButton:
	var b := HoverButton.new()
	b.text = text
	b.base_color = color
	b.font_size = 40
	b.dwell_time = 1.0
	b.custom_minimum_size = sz
	b.size = sz
	b.pressed.connect(cb)
	return b


func _toggle(text: String, on: bool, cb: Callable) -> HoverButton:
	var b := _button(("✔  " if on else "      ") + text, UIStyle.GREEN if on else UIStyle.BG_MID.lightened(0.2), cb, Vector2(900, 100))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	return b


func _rebuild_cameras() -> void:
	for c in _cam_box.get_children():
		c.queue_free()
	_cam_box.add_child(_toggle("Kinect", Config.use_kinect, func() -> void:
		Config.use_kinect = not Config.use_kinect
		_rebuild_cameras()))
	var listed := {}
	for cam in _found:
		listed[int(cam["index"])] = str(cam["name"])
	for idx in Config.cameras:
		if not listed.has(idx):
			listed[idx] = str(Config.camera_names.get(str(idx), "Kamera %d" % (idx + 1)))
	var keys := listed.keys()
	keys.sort()
	for idx in keys:
		var name: String = listed[idx]
		_cam_box.add_child(_toggle(name, Config.cameras.has(idx), func() -> void:
			if Config.cameras.has(idx):
				Config.cameras.erase(idx)
			else:
				Config.cameras.append(idx)
				Config.camera_names[str(idx)] = name
			_rebuild_cameras()))
	var active := Kinect.source_name()
	_cam_status.text = "Şu an çalışan: " + active
	if keys.is_empty():
		_cam_status.text += "\nLaptop ya da USB kamera için \"Kameraları ara\"ya bas."


func _scan() -> void:
	if _thread != null and _thread.is_started():
		return
	_cam_status.text = "Kameralar aranıyor..."
	_thread = Thread.new()
	_thread.start(func() -> Array: return Kinect.list_cameras())
	while _thread.is_alive():
		await get_tree().process_frame
	_found = _thread.wait_to_finish()
	_thread = null
	_rebuild_cameras()
	if _found.is_empty():
		_cam_status.text = "Kamera bulunamadı (ya da kamera programı kurulu değil)."


func _apply_cameras() -> void:
	if not Config.use_kinect and Config.cameras.is_empty():
		_cam_status.text = "En az bir kamera seçmelisin."
		return
	Config.save_settings()
	Kinect.start_bridges()
	_cam_status.text = "Kaydedildi. Kameralar başlatılıyor..."
	get_tree().create_timer(4.0).timeout.connect(func() -> void:
		if is_inside_tree():
			_cam_status.text = "Şu an çalışan: " + Kinect.source_name())


func _volume_row(label: String, value_label: Label, prop: String) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 20)
	var l := UIStyle.label(label, 40)
	l.custom_minimum_size = Vector2(170, 100)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	r.add_child(l)
	r.add_child(_button("−", UIStyle.PINK, func() -> void: _change_volume(prop, -0.1), Vector2(110, 92)))
	value_label.custom_minimum_size = Vector2(130, 100)
	r.add_child(value_label)
	r.add_child(_button("+", UIStyle.GREEN, func() -> void: _change_volume(prop, 0.1), Vector2(110, 92)))
	return r


func _change_volume(prop: String, d: float) -> void:
	Config.set(prop, clampf(snappedf(float(Config.get(prop)) + d, 0.1), 0.0, 1.0))
	Config.save_settings()
	_update_volume_labels()
	Audio.play_sfx("click")


func _update_volume_labels() -> void:
	_music_label.text = "%d%%" % int(Config.music_volume * 100)
	_sfx_label.text = "%d%%" % int(Config.sfx_volume * 100)


## Graphics quality (lowered automatically when the PC is slow; parents can change it here).
func _quality_row() -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 20)
	var names := ["Yüksek", "Orta", "Düşük"]
	var l := UIStyle.label("", 40)
	l.custom_minimum_size = Vector2(330, 100)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var upd := func(d: int) -> void:
		if d != 0:
			Quality.set_level(Quality.level + d)
		l.text = "Görüntü: " + names[Quality.level]
	upd.call(0)
	r.add_child(l)
	r.add_child(_button("−", UIStyle.PINK, upd.bind(1), Vector2(110, 92)))
	r.add_child(_button("+", UIStyle.GREEN, upd.bind(-1), Vector2(110, 92)))
	return r


func _age_row(id: String) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 20)
	var p: Dictionary = Config.profiles[id]
	var l := UIStyle.label("%s: %d yaş" % [p.get("name", id), int(p.get("age", 6))], 40)
	l.custom_minimum_size = Vector2(330, 100)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	r.add_child(l)
	var upd := func(d: int) -> void:
		p["age"] = clampi(int(p.get("age", 6)) + d, 3, 12)
		Config.save_settings()
		l.text = "%s: %d yaş" % [p.get("name", id), int(p["age"])]
	r.add_child(_button("−", UIStyle.PINK, upd.bind(-1), Vector2(110, 92)))
	r.add_child(_button("+", UIStyle.GREEN, upd.bind(1), Vector2(110, 92)))
	return r
