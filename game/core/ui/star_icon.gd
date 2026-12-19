class_name StarIcon
extends Control
## A drawn five-pointed star (filled gold or empty outline) with a pop-in animation.

var filled := true


func _ready() -> void:
	pivot_offset = custom_minimum_size * 0.5
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func pop_in(delay: float) -> void:
	scale = Vector2.ZERO
	var tw := create_tween()
	tw.tween_interval(delay)
	tw.tween_property(self, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if filled:
		tw.tween_callback(func() -> void: Audio.play_sfx("star"))


func _draw() -> void:
	var c := size * 0.5
	var r_out := minf(size.x, size.y) * 0.48
	var r_in := r_out * 0.45
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI / 2 + i * PI / 5
		var r := r_out if i % 2 == 0 else r_in
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	if filled:
		draw_colored_polygon(pts, UIStyle.YELLOW)
		var inner := PackedVector2Array()
		for p in pts:
			inner.append(c + (p - c) * 0.6 + Vector2(-4, -6))
		draw_colored_polygon(inner, Color(1, 0.92, 0.55))
	else:
		draw_colored_polygon(pts, Color(1, 1, 1, 0.15))
	pts.append(pts[0])
	draw_polyline(pts, UIStyle.INK, 8.0, true)
