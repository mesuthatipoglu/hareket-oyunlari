extends Node
## Renders icon.png (512x512):  DISPLAY=:99 godot --path game res://games/meyve_dilimle/tests/icon_render.tscn
const Art := preload("res://games/meyve_dilimle/md_art.gd")
const Mesh3 := preload("res://games/meyve_dilimle/md_mesh.gd")
const K := Mesh3.K
const SKY := preload("res://games/meyve_dilimle/md_sky.gdshader")

var canvas: Node2D
var cam: Camera3D


func _ready() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(512, 512)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var root := Node3D.new()
	vp.add_child(root)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = SKY
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.2
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	sun.light_energy = 1.3
	root.add_child(sun)
	cam = Camera3D.new()
	cam.position = Vector3(0, 0.15, 6.2)
	cam.fov = 40
	root.add_child(cam)
	# watermelon opened in two halves (both cut faces towards us), orange half, apple, strawberry
	_fruit(root, K.WATERMELON, Vector3(-0.86, -0.4, 0), Vector3(1.2, 0.3, 0.5), 1.25, Vector3(-0.45, 0.2, 1).normalized(), 1.0, 0.0)
	_fruit(root, K.WATERMELON, Vector3(0.86, -0.55, -0.2), Vector3(1.3, 2.2, -0.4), 1.25, Vector3(0.45, 0.1, 1).normalized(), 1.0, 0.0)
	_fruit(root, K.ORANGE, Vector3(1.3, 1.35, -0.4), Vector3(1.45, 0.0, 0.3), 0.85, Vector3(-0.15, -0.2, 1).normalized(), 1.0, 0.0)
	_fruit(root, K.APPLE, Vector3(-1.35, 1.35, -0.5), Vector3(0.25, 0.8, 0.1), 0.8, Vector3.ZERO, 0.0, 0.0)
	_fruit(root, K.STRAWBERRY, Vector3(0.05, 1.55, -1.0), Vector3(0.5, 0.3, -0.4), 0.7, Vector3.ZERO, 0.0, 0.0)
	canvas = Node2D.new()
	vp.add_child(canvas)
	canvas.draw.connect(_draw_fx)
	for i in 8:
		canvas.queue_redraw()
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png("res://games/meyve_dilimle/icon.png")
	print("saved icon ", img.get_size())
	get_tree().quit()


func _fruit(root: Node3D, kind: int, pos: Vector3, rot: Vector3, size: float, nw: Vector3, side: float, roll: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = Mesh3.mesh(kind)
	mi.material_override = Art.material(kind)
	root.add_child(mi)
	mi.position = pos
	mi.rotation = rot + Vector3(0, 0, roll)
	mi.scale = Vector3.ONE * Art.scale_for(kind) * size
	mi.set_instance_shader_parameter("seed", 0.3)
	if side != 0.0:
		var no := (mi.global_transform.basis.inverse() * nw).normalized()
		mi.set_instance_shader_parameter("cut", Vector4(no.x, no.y, no.z, side))


func _draw_fx() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var c := Vector2(256, 300)
	# juice drops flying up out of the melon, each with a small trail
	for i in 40:
		var d := Vector2(rng.randf_range(-1.0, 1.0), -rng.randf_range(0.4, 1.0)).normalized()
		var p := c + d * rng.randf_range(50, 210)
		var r := rng.randf_range(4, 11)
		var col := Color("ff3550").lightened(rng.randf_range(-0.05, 0.2))
		for k in 3:
			canvas.draw_circle(p - d * r * (1.2 + k * 1.1), r * (0.7 - k * 0.18), Color(col, 0.8 - k * 0.2))
		canvas.draw_circle(p, r, col)
		canvas.draw_circle(p - Vector2(r, r) * 0.3, r * 0.35, Color(1, 1, 1, 0.6))
	# slash
	var a := Vector2(40, 200)
	var b := Vector2(480, 330)
	canvas.draw_line(a, b, Color(0.6, 0.95, 1.0, 0.35), 30, true)
	canvas.draw_line(a, b, Color(1, 1, 1, 0.95), 9, true)
