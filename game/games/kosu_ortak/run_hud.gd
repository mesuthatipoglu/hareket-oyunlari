class_name RunHud
extends Control
## Hearts, power-up timer and level progress for the runner games (drawn, no textures needed).

var hearts := 3
var max_hearts := 3
var show_hearts := true
var power_icon := ""
var power_frac := 0.0
var progress := 0.0
var _hurt := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_hearts(h: int, mx: int) -> void:
	if h < hearts:
		_hurt = 0.6
	hearts = h
	max_hearts = mx
	queue_redraw()


func _process(dt: float) -> void:
	if _hurt > 0.0:
		_hurt -= dt
	queue_redraw()


func _draw() -> void:
	var heart := RunIcons.heart_poly(34.0)
	if show_hearts:
		for i in max_hearts:
			var c := Vector2(76 + i * 82, 150)
			var pts := PackedVector2Array()
			var k := 1.0
			if i == hearts and _hurt > 0.0:
				k = 1.0 + sin(_hurt * 30.0) * 0.2
			for p in heart:
				pts.append(c + p * k)
			var full := i < hearts
			draw_colored_polygon(pts, Color("ff4d6a") if full else Color(0.15, 0.13, 0.35, 0.65))
			var outline := pts.duplicate()
			outline.append(pts[0])
			draw_polyline(outline, Color.WHITE, 5.0, true)
	if power_icon != "":
		var tex := RunIcons.get_icon(power_icon)
		draw_texture_rect(tex, Rect2(36, 215, 96, 96), false)
		draw_rect(Rect2(144, 250, 220, 26), Color(0.1, 0.1, 0.3, 0.6), true)
		draw_rect(Rect2(144, 250, 220 * clampf(power_frac, 0, 1), 26), Color("ffd93c"), true)
	# progress bar (bottom)
	var vp := get_viewport_rect().size
	var w := 1100.0
	var x0 := (vp.x - w) * 0.5
	var y := vp.y - 52.0
	draw_rect(Rect2(x0 - 6, y - 6, w + 12, 32), Color(0.1, 0.1, 0.3, 0.7), true)
	draw_rect(Rect2(x0, y, w * clampf(progress, 0, 1), 20), Color("3ddc84"), true)
	# finish flag + runner marker
	draw_rect(Rect2(x0 + w + 12, y - 30, 8, 60), Color.WHITE, true)
	draw_rect(Rect2(x0 + w + 20, y - 30, 38, 26), Color("ff4d6a"), true)
	draw_circle(Vector2(x0 + w * clampf(progress, 0, 1), y + 10), 20, Color("ffd93c"))
	draw_arc(Vector2(x0 + w * clampf(progress, 0, 1), y + 10), 20, 0, TAU, 24, Color("1d1b4b"), 5.0)
