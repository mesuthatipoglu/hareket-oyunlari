extends Node
## Dev tool: renders the 512x512 menu icons.
##   godot --path game res://games/kosu_ortak/icon_maker.tscn -- --icon=city   (needs a display, e.g. Xvfb)
const K := "res://assets/kenney/"
var vp: SubViewport


func _ready() -> void:
	var which := "city"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--icon="):
			which = a.substr(7)
	vp = SubViewport.new()
	vp.size = Vector2i(512, 512)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	if which == "city":
		sm.sky_top_color = Color("2f7fe0"); sm.sky_horizon_color = Color("ffe3b8")
		sm.ground_horizon_color = Color("ffe3b8"); sm.ground_bottom_color = Color("ffe3b8")
	else:
		sm.sky_top_color = Color("3f94e6"); sm.sky_horizon_color = Color("e6f3ff")
		sm.ground_horizon_color = Color("e6f3ff"); sm.ground_bottom_color = Color("e6f3ff")
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color("f4dfc2") if which == "city" else Color("d4e6f7")
	env.fog_density = 0.012 if which == "snow" else 0.005
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 140, 0)   # light from the camera side
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	vp.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 50.0
	vp.add_child(cam)
	if which == "city":
		_city(cam)
	else:
		_snow(cam)
	for i in 8:
		await get_tree().process_frame
	var img := vp.get_texture().get_image()
	var out := "res://games/%s/icon.png" % ("sehir_kosusu" if which == "city" else "kar_kosusu")
	img.save_png(ProjectSettings.globalize_path(out))
	print("icon saved ", out)
	get_tree().quit()


func _model(path: String, axis: int, size: float, pos: Vector3, rot_y := 0.0, parent: Node = null) -> Node3D:
	var m := RunFit.model(K + path, axis, size, rot_y)
	m.position = pos
	(parent if parent != null else vp).add_child(m)
	return m


func _ground(color: Color) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(120, 120)
	mi.mesh = pm
	mi.material_override = RunFit.mat(color)
	vp.add_child(mi)


func _pose(m: Node3D, anim: String, t: float) -> void:
	var ap := m.find_child("AnimationPlayer", true, false) as AnimationPlayer
	ap.play(anim)
	ap.seek(t, true)
	ap.pause()


func _city(cam: Camera3D) -> void:
	_ground(Color("8a8a96"))
	var lane := RunFit.box(Vector3(7, 0.05, 120), RunFit.mat(Color("6d6a72")), Vector3(0, 0.02, -30))
	vp.add_child(lane)
	for sx: float in [-1.0, 1.0]:
		vp.add_child(RunFit.box(Vector3(0.12, 0.06, 120), RunFit.mat(Color("ffd23c")), Vector3(sx * 1.2, 0.05, -30)))
	var tints := [Color("ffd9b8"), Color("ffc4d0"), Color("bfe3ff"), Color("c8f0d0"), Color("fff0a8"), Color("ddd0ff")]
	var names := ["building-a", "building-c", "building-e", "building-g", "building-skyscraper-b", "building-i", "building-k", "building-skyscraper-d"]
	for i in 8:
		var side := -1.0 if i % 2 == 0 else 1.0
		var b := _model("city-kit-commercial/%s.glb" % names[i], 0, 5.0, Vector3(side * 6.2, 0, -4.0 - (i / 2) * 5.5), -side * PI / 2.0 * 57.2958)
		RunFit.tint(b, tints[i % tints.size()])
	var ch := _model("mini-characters/character-female-c.glb", 1, 1.7, Vector3(0, 0, 0), 0.0)
	_pose(ch, "sprint", 0.12)
	var car := _model("car-kit/taxi.glb", 2, 3.4, Vector3(-2.4, 0, -9.0), 180.0)
	var tr := _model("train-kit/train-electric-city-a.glb", 0, 1.9, Vector3(2.4, 0, -12.0), 180.0)
	for i in 5:
		var st := MeshInstance3D.new()
		st.mesh = RunFit.star_mesh()
		st.material_override = RunFit.mat(Color("ffc61a"), 0.5, 0.3)
		st.position = Vector3(0.0 + sin(i) * 0.0, 1.2 + (i % 2) * 0.0, -2.5 - i * 1.7)
		st.scale = Vector3.ONE * 1.4
		vp.add_child(st)
	for i in 3:
		var st2 := MeshInstance3D.new()
		st2.mesh = RunFit.star_mesh()
		st2.material_override = RunFit.mat(Color("ffc61a"), 0.5, 0.3)
		st2.position = Vector3(-1.9 + i * 0.0, 1.5 + i * 0.5, -0.5 - i * 1.5)
		st2.scale = Vector3.ONE * 1.8
		st2.rotation_degrees.y = 25
		vp.add_child(st2)
	cam.position = Vector3(0.9, 2.1, 6.6)
	cam.look_at(Vector3(0.0, 1.1, -3.0), Vector3.UP)


func _snow(cam: Camera3D) -> void:
	_ground(Color("e9f2ff"))
	var tn := ["tree-snow-a", "tree-snow-b", "tree-decorated-snow", "tree-snow-c", "tree-snow-a", "tree-decorated-snow"]
	for i in 6:
		var side := -1.0 if i % 2 == 0 else 1.0
		_model("holiday-kit/%s.glb" % tn[i], 1, 3.6 + (i % 3) * 0.6, Vector3(side * (3.6 + (i / 2) * 0.6), 0, -2.0 - (i / 2) * 4.0))
	_model("holiday-kit/snowman-hat.glb", 1, 2.0, Vector3(2.2, 0, -5.5))
	_model("holiday-kit/reindeer.glb", 1, 1.6, Vector3(-2.0, 0, -7.0), 0.0)
	var sled := _model("holiday-kit/sled.glb", 2, 2.0, Vector3(0, 0, 0), 0.0)
	var ch := _model("mini-characters/character-male-b.glb", 1, 1.4, Vector3(0, 0.24, 0.0), 0.0, sled)
	ch.scale = Vector3.ONE
	_pose(ch, "emote-yes", 0.25)
	var gn := ["present-a-cube", "present-b-round", "present-a-round", "present-b-cube"]
	for i in 6:
		_model("holiday-kit/%s.glb" % gn[i % 4], 1, 0.6, Vector3(-1.4 + (i % 3) * 1.4, 0, -2.5 - i * 1.4 + (i % 3)))
	cam.position = Vector3(0.0, 1.5, 4.6)
	cam.look_at(Vector3(0.0, 1.0, -2.0), Vector3.UP)
