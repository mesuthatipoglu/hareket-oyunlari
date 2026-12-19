extends Node
## Renders icon.png (512x512):  DISPLAY=:99 godot --path game res://games/balon_patlat/tests/icon_render.tscn
const Art := preload("res://games/balon_patlat/bp_art.gd")

var canvas: Node2D


func _ready() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(512, 512)
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	canvas = Node2D.new()
	vp.add_child(canvas)
	canvas.draw.connect(_draw_icon)
	canvas.queue_redraw()
	for i in 8:
		canvas.queue_redraw()
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png("res://games/balon_patlat/icon.png")
	print("saved icon ", img.get_size())
	get_tree().quit()


func _balloon(c: Vector2, r: float, col: Color, rot: float) -> void:
	var k := r / 100.0
	canvas.draw_set_transform(c, rot, Vector2.ONE)
	var s0 := Vector2(0.0, 146.0 * k)
	canvas.draw_polyline(PackedVector2Array([s0, s0 + Vector2(10, 50) * k, s0 + Vector2(-12, 100) * k, s0 + Vector2(6, 150) * k]), Color(1, 1, 1, 0.9), 5.0, true)
	var rect := Rect2(Vector2(-Art.BODY_CX, -Art.BODY_CY) * k, Vector2(Art.BODY_W, Art.BODY_H) * k)
	canvas.draw_texture_rect(Art.body(), rect, false, col)
	canvas.draw_texture_rect(Art.shine(), rect, false, Color.WHITE)


func _draw_icon() -> void:
	for i in 64:
		var c := Color("2f9bff").lerp(Color("b4e4ff"), i / 63.0)
		canvas.draw_rect(Rect2(0, i * 8, 512, 9), c)
	canvas.draw_texture_rect(Art.glow(), Rect2(300, -80, 360, 360), false, Color(1, 0.95, 0.6, 0.8))
	canvas.draw_circle(Vector2(450, 70), 48, Color("ffd23c"))
	canvas.draw_texture_rect(Art.cloud(), Rect2(-40, 330, 300, 200), false, Color(1, 1, 1, 0.95))
	canvas.draw_texture_rect(Art.cloud(), Rect2(300, 380, 260, 173), false, Color(1, 1, 1, 0.95))
	_balloon(Vector2(130, 230), 88, Color("2f8cf7"), -0.12)
	_balloon(Vector2(390, 240), 84, Color("ffd21f"), 0.12)
	_balloon(Vector2(256, 190), 120, Color("f0343f"), 0.0)
	# confetti burst top-left
	var cc: PackedColorArray = [Color("ff6fb5"), Color("ffd23c"), Color("3ddc84"), Color("a45cf0"), Color("ffffff")]
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 34:
		var a := rng.randf() * TAU
		var d := rng.randf_range(150.0, 250.0)
		var p := Vector2(256, 190) + Vector2(cos(a), sin(a)) * d
		canvas.draw_set_transform(p, rng.randf() * TAU, Vector2.ONE)
		canvas.draw_rect(Rect2(-9, -5, 18, 10), cc[i % 5])
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
