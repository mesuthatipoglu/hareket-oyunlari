extends Node
## Renders the 512x512 menu icon: godot --path game res://games/sekil_duvari/tests/icon_scene.tscn  (needs a display)

class IconArt extends Control:
	func _draw() -> void:
		var s := 512.0
		# sky gradient
		var top := Color("6f4fd8")
		var bot := Color("ffb3d1")
		for i in 64:
			draw_rect(Rect2(0, i * s / 64.0, s, s / 64.0 + 1), top.lerp(bot, i / 63.0))
		# floor
		draw_rect(Rect2(0, 400, s, 112), Color("7d52dc"))
		draw_line(Vector2(0, 400), Vector2(s, 400), Color("ff8fbd"), 8)
		# wall with a pose-shaped hole
		var wall := Rect2(40, 40, 432, 380)
		draw_rect(wall.grow(8), Color("23214f"), true)
		draw_rect(wall, Color("ff8a3d"), true)
		for yy in 4:
			for xx in 5:
				draw_circle(Vector2(80 + xx * 90 + (yy % 2) * 40, 80 + yy * 95), 20, Color(1, 1, 1, 0.22))
		var segs := SekilPoses.segments("star", 1.7, 0.1)
		var sc := 150.0
		var org := Vector2(256, 420)
		var hole := Color("2b1b6b")
		for pass_i in 2:
			for sg: Array in segs:
				var a := org + Vector2(sg[0], -sg[1]) * sc
				var b := org + Vector2(sg[2], -sg[3]) * sc
				var w: float = float(sg[4]) * 2.0 * sc + (14.0 if pass_i == 0 else 0.0)
				var c := Color("fff2d9") if pass_i == 0 else hole
				draw_line(a, b, c, w, true)
				draw_circle(a, w * 0.5, c)
				draw_circle(b, w * 0.5, c)
		# the child passing through (star pose), in green
		var segs2 := SekilPoses.segments("star", 1.7, 0.0)
		for sg: Array in segs2:
			var a := org + Vector2(sg[0], -sg[1]) * sc
			var b := org + Vector2(sg[2], -sg[3]) * sc
			var w: float = float(sg[4]) * 2.0 * sc * 0.85
			draw_line(a, b, Color("3ddc84"), w, true)
			draw_circle(a, w * 0.5, Color("3ddc84"))
			draw_circle(b, w * 0.5, Color("3ddc84"))
		var hc := org + Vector2(segs2[0][0], -segs2[0][1]) * sc
		draw_circle(hc + Vector2(-9, -2), 5, Color("23214f"))
		draw_circle(hc + Vector2(9, -2), 5, Color("23214f"))
		draw_arc(hc + Vector2(0, 6), 11, 0.3, PI - 0.3, 12, Color("23214f"), 3, true)
		for p in [Vector2(60, 470), Vector2(450, 455), Vector2(120, 30), Vector2(420, 25)]:
			draw_circle(p, 14, Color("ffc93c"))


func _ready() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(512, 512)
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var art := IconArt.new()
	art.size = Vector2(512, 512)
	vp.add_child(art)
	await get_tree().create_timer(0.5).timeout
	vp.get_texture().get_image().save_png("res://games/sekil_duvari/icon.png")
	print("icon saved")
	get_tree().quit()
