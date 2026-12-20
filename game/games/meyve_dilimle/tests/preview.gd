extends Node3D
## Dev tool: renders every fruit whole and cut to /tmp/md_preview.png
##   DISPLAY=:99 godot --path game res://games/meyve_dilimle/tests/preview.tscn
const Art := preload("res://games/meyve_dilimle/md_art.gd")
const Mesh3 := preload("res://games/meyve_dilimle/md_mesh.gd")


func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("9fd8ff")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.8, 0.85, 1.0)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -35, 0)
	sun.light_energy = 1.4
	add_child(sun)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0, 12)
	cam.fov = 40
	add_child(cam)
	var arg_rot := 0.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rot="):
			arg_rot = float(a.substr(6))
	for kind in 15:
		for c in 2:
			var cell := kind * 2 + c
			var col := cell % 6
			var row := cell / 6
			var mi := MeshInstance3D.new()
			mi.mesh = Mesh3.mesh(kind)
			mi.material_override = Art.material(kind)
			add_child(mi)
			mi.position = Vector3(-6.2 + col * 2.5, 3.4 - row * 1.75, 0)
			mi.scale = Vector3.ONE * Art.scale_for(kind) * 1.1
			mi.rotation = Vector3(0.25 + arg_rot, 0.5 + kind * 0.3 + arg_rot, 0.1)
			if c == 1:
				var nw := Vector3(0.25, 0.3, 1.0).normalized()
				var no := mi.global_transform.basis.inverse() * nw
				mi.set_instance_shader_parameter("cut", Vector4(no.x, no.y, no.z, 1.0).normalized() * Vector4(1, 1, 1, 0) + Vector4(0, 0, 0, 1))
			mi.set_instance_shader_parameter("seed", float(kind) * 0.37)
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/md_preview.png")
	get_tree().quit()
