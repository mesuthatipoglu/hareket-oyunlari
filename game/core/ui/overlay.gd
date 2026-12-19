extends CanvasLayer
## Autoload "Overlay": always-on-top layer with the hand cursor, the exit gesture ring,
## player/camera status prompts, a modal confirm dialog, screen fades and a debug view (F3).

signal exit_confirmed

var cursor_active := false
## Cursor position in viewport pixels.
var cursor_position := Vector2.ZERO
## True while a confirm dialog is shown (other HoverButtons are ignored).
var modal_open := false
## Games/menus can hide the cursor (e.g. during gameplay).
var cursor_enabled := true
## The exit gesture works while a game or a sub-screen is open.
var exit_gesture_enabled := false
## Show "step in front of the camera" prompts.
var presence_prompts := true

var hand_cursor := HandCursor.new()
var exit_gesture := ExitGesture.new()

var _cursor_node: Control
var _exit_ring: Control
var _exit_label: Label
var _status_panel: PanelContainer
var _status_label: Label
var _fade: ColorRect
var _modal: Control
var _debug: Control
var _debug_label: Label
var _debug_on := false
var _status_timer := 0.0
var _sim_help: Label


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	exit_gesture.triggered.connect(_on_exit_gesture)


func _build() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Status prompt (no player / too close ...)
	_status_panel = PanelContainer.new()
	_status_panel.add_theme_stylebox_override("panel", UIStyle.panel(Color(UIStyle.BG_DARK, 0.88), 48, 8, UIStyle.YELLOW))
	_status_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_status_panel.position = Vector2(-560, -300)
	_status_panel.custom_minimum_size = Vector2(1120, 200)
	_status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_label = UIStyle.label("", 64, UIStyle.WHITE, 12)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_panel.add_child(_status_label)
	_status_panel.visible = false
	root.add_child(_status_panel)

	# Exit ring
	_exit_ring = Control.new()
	_exit_ring.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_exit_ring.position = Vector2(-110, 40)
	_exit_ring.size = Vector2(220, 220)
	_exit_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_exit_ring.draw.connect(_draw_exit_ring)
	_exit_ring.visible = false
	root.add_child(_exit_ring)
	_exit_label = UIStyle.label("Menüye dönmek için\nellerini başında tut", 40)
	_exit_label.position = Vector2(-240, 230)
	_exit_label.size = Vector2(700, 120)
	_exit_ring.add_child(_exit_label)

	# Debug view
	_debug = Control.new()
	_debug.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_debug.position = Vector2(-420, -520)
	_debug.size = Vector2(400, 500)
	_debug.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_debug.draw.connect(_draw_debug)
	_debug.visible = false
	root.add_child(_debug)
	_debug_label = Label.new()
	_debug_label.add_theme_font_size_override("font_size", 20)
	_debug_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_debug_label.add_theme_constant_override("outline_size", 6)
	_debug_label.position = Vector2(0, -150)
	_debug.add_child(_debug_label)

	_sim_help = Label.new()
	_sim_help.text = "SİMÜLATÖR  ←/→ şerit · Boşluk zıpla · ↓ eğil · Fare = el · G el indir · H çıkış hareketi · F kanat çırp · F2 kapat · F3 bilgi"
	_sim_help.add_theme_font_size_override("font_size", 22)
	_sim_help.add_theme_color_override("font_outline_color", Color.BLACK)
	_sim_help.add_theme_constant_override("outline_size", 6)
	_sim_help.position = Vector2(16, 8)
	_sim_help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_sim_help)

	# Modal layer
	_modal = Control.new()
	_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal.visible = false
	root.add_child(_modal)

	# Cursor (above modal)
	_cursor_node = Control.new()
	_cursor_node.size = Vector2(1, 1)
	_cursor_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cursor_node.draw.connect(_draw_cursor)
	root.add_child(_cursor_node)

	# Fade (topmost)
	_fade = ColorRect.new()
	_fade.color = Color(UIStyle.BG_DARK, 0.0)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_fade)


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k and k.pressed and not k.echo:
		if k.keycode == KEY_F3:
			_debug_on = not _debug_on
			_debug.visible = _debug_on
		elif k.keycode == KEY_ESCAPE and exit_gesture_enabled and not modal_open:
			_on_exit_gesture()


func _process(dt: float) -> void:
	var b: BodyState = Kinect.body
	hand_cursor.update(b, dt)
	var vp := get_viewport().get_visible_rect().size
	cursor_active = cursor_enabled and hand_cursor.active and b.tracked
	if cursor_active:
		var target := hand_cursor.position * vp
		cursor_position = target
	_cursor_node.visible = cursor_active
	_cursor_node.position = cursor_position
	_cursor_node.queue_redraw()

	# Exit gesture
	if exit_gesture_enabled and not modal_open:
		exit_gesture.update(b, dt)
	else:
		exit_gesture.reset()
	_exit_ring.visible = exit_gesture.progress > 0.08
	_exit_ring.queue_redraw()

	_update_status(dt)
	_sim_help.visible = Kinect.source == Kinect.Source.SIM
	if _debug_on:
		_debug_label.text = "Kaynak: %s\nFPS: %d\nBoy: %.2f m  Gürültü: %.1f mm\nUzaklık: %.2f m  Merkez: %+.2f m" % [
			Kinect.source_name(), Engine.get_frames_per_second(), b.height, b.noise * 1000.0,
			b.distance(), b.lateral_offset()]
		_debug.queue_redraw()


func _update_status(dt: float) -> void:
	var b: BodyState = Kinect.body
	var msg := ""
	if presence_prompts:
		if not Kinect.sensor_available:
			msg = "Kamera bulunamadı.\nKinect ya da kamera bağlı mı? Ayarlardan seçebilirsin."
		elif not b.tracked:
			msg = "Hadi, kameranın karşısına geç!"
		elif b.has_baseline:
			if Kinect.active_sources.has("kinect") and b.distance() < 1.4:
				msg = "Biraz geri git"
			elif b.distance() > 4.0:
				msg = "Biraz yaklaş"
			elif not b.is_visible(KJ.FOOT_L) and not b.is_visible(KJ.FOOT_R) and not b.is_visible(KJ.ANKLE_L):
				msg = "Ayakların görünmüyor, biraz geri git"
	# Debounce so prompts do not flicker.
	if msg != "":
		_status_timer += dt
	else:
		_status_timer = 0.0
	var show := _status_timer > 0.7
	if show:
		_status_label.text = msg
	_status_panel.visible = show


func _draw_cursor() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var r := 34.0 + sin(t * 6.0) * 2.0
	_cursor_node.draw_circle(Vector2.ZERO, r + 14.0, Color(1, 1, 1, 0.18))
	_cursor_node.draw_circle(Vector2.ZERO, r, Color.WHITE)
	_cursor_node.draw_arc(Vector2.ZERO, r, 0, TAU, 48, UIStyle.ORANGE, 8.0, true)
	# Simple mitten: palm + thumb.
	_cursor_node.draw_circle(Vector2(0, 4), r * 0.42, UIStyle.ORANGE)
	_cursor_node.draw_circle(Vector2(-r * 0.42, -2), r * 0.18, UIStyle.ORANGE)
	for i in 4:
		var x := -r * 0.27 + i * r * 0.18
		_cursor_node.draw_line(Vector2(x, -r * 0.05), Vector2(x, -r * 0.5), UIStyle.ORANGE, r * 0.14, true)


func _draw_exit_ring() -> void:
	var c := Vector2(110, 110)
	_exit_ring.draw_circle(c, 100, Color(UIStyle.BG_DARK, 0.85))
	_exit_ring.draw_arc(c, 86, 0, TAU, 64, Color(1, 1, 1, 0.25), 20, true)
	_exit_ring.draw_arc(c, 86, -PI / 2, -PI / 2 + TAU * exit_gesture.progress, 64, UIStyle.YELLOW, 20, true)
	# little "house" icon = home/menu
	var pts := PackedVector2Array([c + Vector2(-38, 8), c + Vector2(0, -32), c + Vector2(38, 8)])
	_exit_ring.draw_polyline(pts, Color.WHITE, 10, true)
	_exit_ring.draw_rect(Rect2(c + Vector2(-26, 4), Vector2(52, 36)), Color.WHITE)


func _draw_debug() -> void:
	_debug.draw_rect(Rect2(Vector2.ZERO, _debug.size), Color(0, 0, 0, 0.5))
	var b: BodyState = Kinect.body
	if not b.tracked:
		return
	var scale := 220.0
	var origin := Vector2(200, 480)
	var cx := b.center_x
	var to2d := func(p: Vector3) -> Vector2: return origin + Vector2((p.x - cx) * scale, -p.y * scale)
	_debug.draw_line(origin + Vector2(-180, 0), origin + Vector2(180, 0), Color(1, 1, 1, 0.4), 2)
	for bone in KJ.BONES:
		var col := UIStyle.GREEN if b.is_tracked(bone.x) and b.is_tracked(bone.y) else UIStyle.YELLOW
		_debug.draw_line(to2d.call(b.joints[bone.x]), to2d.call(b.joints[bone.y]), col, 4, true)
	_debug.draw_circle(to2d.call(b.joints[KJ.HEAD]), 14, UIStyle.GREEN)


# --- Public API ----------------------------------------------------------------------------

## Shows a message prompt programmatically (e.g. tutorials). Empty text hides it.
func show_hint(text: String) -> void:
	_status_label.text = text
	_status_panel.visible = text != ""


## Fades to the background colour, calls `mid`, then fades back in.
func fade(mid: Callable, duration := 0.35) -> void:
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, duration)
	tw.tween_callback(mid)
	tw.tween_interval(0.05)
	tw.tween_property(_fade, "color:a", 0.0, duration)
	tw.tween_callback(func() -> void: _fade.mouse_filter = Control.MOUSE_FILTER_IGNORE)


## Modal yes/no dialog operated with the hand cursor. Pauses the game while open.
func confirm(question: String, on_yes: Callable, on_no := Callable()) -> void:
	for c in _modal.get_children():
		c.queue_free()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal.add_child(dim)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.panel(UIStyle.BG_MID, 56, 10, UIStyle.YELLOW))
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(1100, 560)
	panel.position = Vector2(-550, -280)
	_modal.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 40)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(vb)
	var q := UIStyle.label(question, 72)
	q.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(q)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 80)
	vb.add_child(hb)
	var yes := HoverButton.new()
	yes.text = "Evet"
	yes.base_color = UIStyle.GREEN
	yes.custom_minimum_size = Vector2(380, 220)
	yes.font_size = 72
	var no := HoverButton.new()
	no.text = "Hayır"
	no.base_color = UIStyle.PINK
	no.custom_minimum_size = Vector2(380, 220)
	no.font_size = 72
	hb.add_child(yes)
	hb.add_child(no)
	var was_paused := get_tree().paused
	var close := func(cb: Callable) -> void:
		modal_open = false
		_modal.visible = false
		get_tree().paused = was_paused
		if cb.is_valid():
			cb.call()
	yes.pressed.connect(close.bind(on_yes))
	no.pressed.connect(close.bind(on_no))
	modal_open = true
	_modal.visible = true
	get_tree().paused = true


func _on_exit_gesture() -> void:
	exit_gesture.reset()
	confirm("Ana menüye dönülsün mü?", func() -> void: exit_confirmed.emit())
