extends MotionGame
## Kuş Gibi Uç – flap your arms to fly through glowing rings, lean to steer, glide down into the nest.

const Flap := preload("res://games/kus/kus_flap.gd")
const BirdS := preload("res://games/kus/kus_bird.gd")
const TerrainS := preload("res://games/kus/kus_terrain.gd")
const FOOD := "res://assets/kenney/food-kit/"
const VIS := 190.0
const X_RANGE := 5.6
const Y_MAX := 11.5
const FRUITS := ["apple", "orange", "pear", "strawberry", "lemon", "cherries"]


class Item extends RefCounted:
	var s := 0.0
	var x := 0.0
	var y := 0.0
	var r := 1.0
	var slot := -1
	var done := false
	var missed := false
	var mx := 0.0
	var my := 0.0
	var ph := 0.0
	var fr := 1.0
	var top := 0.0
	var data := 0.0
	var kind := 0

	func xy(t: float) -> Vector2:
		return Vector2(x + sin(t * fr + ph) * mx, y + sin(t * fr * 1.3 + ph) * my)


# --- state (public for tests) ---
var bird: Node3D
var cam: Camera3D
var terrain: Node3D
var flap := Flap.new()
var s := 0.0
var bx := 0.0
var by := 5.0
var vy := 0.0
var steer := 0.0
var speed := 7.0
var sink := 0.6
var state := "fly"  # fly, approach, landing, done
var rings: Array[Item] = []
var fruits: Array[Item] = []
var clouds: Array[Item] = []
var trees: Array[Item] = []
var buddies: Array[Item] = []
var gusts: Array[Item] = []
var ring_idx := 0
var rings_got := 0
var combo := 0
var bird_scale := 1.5
var nest_s := 0.0
var nest_x := 0.0
var nest_y := 0.0
var flaps_total := 0
var hits := 0
var t_game := 0.0

var _rng := RandomNumberGenerator.new()
var _world: Node3D
var _light: DirectionalLight3D
var _ring_pool: Array[Node3D] = []
var _ring_used: Array[bool] = []
var _fruit_pool: Array[MeshInstance3D] = []
var _fruit_used: Array[bool] = []
var _cloud_pool: Array[MeshInstance3D] = []
var _cloud_used: Array[bool] = []
var _tree_pool: Array[Node3D] = []
var _tree_used: Array[bool] = []
var _buddy_pool: Array[Node3D] = []
var _buddy_used: Array[bool] = []
var _cloud_meshes: Array[ArrayMesh] = []
var _streaks: Array[MeshInstance3D] = []
var _streak_ofs: Array[Vector3] = []
var _sparks: Array[CPUParticles3D] = []
var _spark_i := 0
var _deco_clouds: MultiMeshInstance3D
var _deco_data: Array[Vector3] = []
var _shadow: MeshInstance3D
var _nest: Node3D
var _chime: Array[AudioStreamPlayer] = []
var _chime_i := 0
var _ring_mat_next: StandardMaterial3D
var _ring_mat_far: StandardMaterial3D
var _wobble := 0.0
var _slow := 0.0
var _hit_cd := 0.0
var _gust_off := 0.0
var _gust_dir := 0.0
var _ground_cd := 0.0
var _approach_t := 0.0
var _land_t := 0.0
var _steer_v := 0.0
var _arm_l := 0.0
var _arm_r := 0.0
var _hint_t := 0.0
var _flap_sfx_cd := 0.0
var _cam_roll := 0.0
var _speed_now := 0.0
# debug
var dbg_autoflap := false
var dbg_level := 0
var dbg_weave := false
var dbg_warp := 0.0
var dbg_icon := false
# HUD
var _ui: CanvasLayer
var _hint: Label
var _arrows: Dictionary = {}
var _bar_bg: Control
var _bar_dots: Array[ColorRect] = []
var _bar_bird: ColorRect
var _bar_w := 760.0
var _since_flap_hint := 0.0


func _game_ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--kus-autoflap":
			dbg_autoflap = true
		elif a == "--kus-weave":
			dbg_weave = true
		elif a == "--kus-icon":
			dbg_icon = true
		elif a.begins_with("--kus-warp="):
			dbg_warp = float(a.substr(11))
		elif a.begins_with("--kus-level="):
			dbg_level = int(a.substr(12))
	if dbg_level > 0:
		level = dbg_level
	_build_world()
	_build_pools()
	_build_ui()
	flap.flapped.connect(_on_flap)
	if (dbg_autoflap or dbg_weave) and Kinect.sim_child != null:
		Kinect.use_script_child(Kinect.sim_child)
	Audio.play_music("res://assets/audio/music/feel_good_island.ogg")


# ------------------------------------------------------------------------------------------
# World construction
# ------------------------------------------------------------------------------------------

func _build_world() -> void:
	_world = Node3D.new()
	add_child(_world)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("3f9cf2")
	sm.sky_horizon_color = Color("cfeaff")
	sm.ground_horizon_color = Color("cfeaff")
	sm.ground_bottom_color = Color("a9d4f2")
	sm.sun_angle_max = 0.0
	sm.sky_curve = 0.12
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("dcecff")
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.fog_enabled = true
	env.fog_light_color = Color("cbe7fb")
	env.fog_density = 0.0028
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)
	_light = DirectionalLight3D.new()
	_light.rotation_degrees = Vector3(-52, -38, 0)
	_light.light_energy = 0.95
	_light.light_color = Color("fff3d6")
	_light.shadow_enabled = true
	_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_light.directional_shadow_max_distance = 55.0
	_light.shadow_bias = 0.05
	_light.shadow_blur = 1.6
	_world.add_child(_light)
	terrain = TerrainS.new()
	_world.add_child(terrain)
	bird = BirdS.new()
	_world.add_child(bird)
	bird_scale = 1.5
	cam = Camera3D.new()
	cam.fov = 72.0
	cam.near = 0.3
	cam.far = 420.0
	cam.current = true
	_world.add_child(cam)
	# sun disc (decor)
	var sun := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 14.0
	sph.height = 28.0
	sph.radial_segments = 24
	sph.rings = 12
	sun.mesh = sph
	var sunm := StandardMaterial3D.new()
	sunm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sunm.albedo_color = Color("fff1a8")
	sunm.disable_fog = true
	sun.material_override = sunm
	sun.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sun.name = "Sun"
	_world.add_child(sun)
	# bird shadow blob
	_shadow = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(2.6, 2.6)
	_shadow.mesh = q
	var gt := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.set_color(0, Color(0.05, 0.15, 0.1, 0.55))
	gr.set_color(1, Color(0.05, 0.15, 0.1, 0.0))
	gt.gradient = gr
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 64
	gt.height = 64
	var shm := StandardMaterial3D.new()
	shm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shm.albedo_texture = gt
	shm.no_depth_test = false
	_shadow.material_override = shm
	_shadow.rotation_degrees = Vector3(-90, 0, 0)
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(_shadow)
	# decorative clouds
	for i in 3:
		_cloud_meshes.append(_make_cloud_mesh(11 + i * 5))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _cloud_meshes[0]
	mm.instance_count = 28
	_deco_clouds = MultiMeshInstance3D.new()
	_deco_clouds.multimesh = mm
	_deco_clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(_deco_clouds)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 28:
		var side := -1.0 if i % 2 == 0 else 1.0
		_deco_data.append(Vector3(side * rng.randf_range(22.0, 120.0), rng.randf_range(20.0, 44.0), rng.randf() * 520.0))
	# nest
	_nest = _make_nest()
	_nest.scale = Vector3.ONE * 1.6
	_world.add_child(_nest)


func _make_cloud_mesh(seed_v: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var st := SurfaceTool.new()
	var base := SphereMesh.new()
	base.radius = 1.0
	base.height = 2.0
	base.radial_segments = 12
	base.rings = 6
	var first := true
	var blobs := [[Vector3(0, 0, 0), 1.0], [Vector3(-1.0, -0.15, 0.1), 0.78], [Vector3(1.05, -0.1, -0.1), 0.82],
			[Vector3(0.35, 0.55, 0.0), 0.7], [Vector3(-0.45, 0.45, 0.2), 0.62]]
	for b: Array in blobs:
		var jitter := Vector3(rng.randf_range(-0.12, 0.12), 0, rng.randf_range(-0.2, 0.2))
		var t := Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 0.85, 1.0) * float(b[1])), (b[0] as Vector3) + jitter)
		if first:
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			first = false
		st.append_from(base, 0, t)
	st.generate_normals()
	var m := st.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("ffffff")
	mat.roughness = 1.0
	mat.emission_enabled = true
	mat.emission = Color("dfeaff")
	mat.emission_energy_multiplier = 0.45
	m.surface_set_material(0, mat)
	return m


func _make_nest() -> Node3D:
	var n := Node3D.new()
	var tor := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.outer_radius = 2.5
	tm.inner_radius = 1.5
	tm.rings = 20
	tm.ring_segments = 10
	tor.mesh = tm
	tor.scale = Vector3(1, 0.55, 1)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("b5793a")
	mat.roughness = 0.9
	tor.material_override = mat
	n.add_child(tor)
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 2.0
	cm.bottom_radius = 2.0
	cm.height = 0.3
	cm.radial_segments = 16
	cm.rings = 1
	disc.mesh = cm
	disc.position.y = 0.0
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color("e3b36a")
	disc.material_override = dm
	n.add_child(disc)
	var egg_cols := [Color("ffffff"), Color("ffd1e0"), Color("bfe8ff")]
	for i in 3:
		var e := MeshInstance3D.new()
		var es := SphereMesh.new()
		es.radius = 0.38
		es.height = 0.76
		es.radial_segments = 12
		es.rings = 8
		e.mesh = es
		e.scale = Vector3(0.82, 1.0, 0.82)
		e.position = Vector3(cos(i * 2.1) * 0.8, 0.45, sin(i * 2.1) * 0.8)
		var em := StandardMaterial3D.new()
		em.albedo_color = egg_cols[i]
		e.material_override = em
		n.add_child(e)
	# beam of light so the nest is visible from far away
	var beam := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 1.2
	bm.bottom_radius = 2.2
	bm.height = 26.0
	bm.radial_segments = 16
	bm.rings = 1
	bm.cap_top = false
	bm.cap_bottom = false
	beam.mesh = bm
	beam.position.y = 13.0
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bmat.albedo_color = Color(1.0, 0.85, 0.4, 0.22)
	bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam.material_override = bmat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(beam)
	n.visible = false
	return n


func _build_pools() -> void:
	# rings
	_ring_mat_next = StandardMaterial3D.new()
	_ring_mat_next.albedo_color = Color("ffd23c")
	_ring_mat_next.emission_enabled = true
	_ring_mat_next.emission = Color("ffb800")
	_ring_mat_next.emission_energy_multiplier = 1.6
	_ring_mat_next.roughness = 0.4
	_ring_mat_far = StandardMaterial3D.new()
	_ring_mat_far.albedo_color = Color("7fe8ff")
	_ring_mat_far.emission_enabled = true
	_ring_mat_far.emission = Color("38c8f0")
	_ring_mat_far.emission_energy_multiplier = 1.1
	_ring_mat_far.roughness = 0.4
	var tm := TorusMesh.new()
	tm.outer_radius = 1.0
	tm.inner_radius = 0.8
	tm.rings = 28
	tm.ring_segments = 10
	var dmesh := CylinderMesh.new()
	dmesh.top_radius = 0.8
	dmesh.bottom_radius = 0.8
	dmesh.height = 0.01
	dmesh.radial_segments = 24
	dmesh.rings = 1
	var dmat := StandardMaterial3D.new()
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.albedo_color = Color(1.0, 0.95, 0.6, 0.13)
	dmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 14:
		var n := Node3D.new()
		var mi := MeshInstance3D.new()
		mi.name = "Torus"
		mi.mesh = tm
		mi.material_override = _ring_mat_far
		mi.rotation_degrees = Vector3(90, 0, 0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)
		var d := MeshInstance3D.new()
		d.mesh = dmesh
		d.material_override = dmat
		d.rotation_degrees = Vector3(90, 0, 0)
		d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(d)
		n.visible = false
		_world.add_child(n)
		_ring_pool.append(n)
		_ring_used.append(false)
	# fruits
	for i in 30:
		var mi := MeshInstance3D.new()
		mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_world.add_child(mi)
		_fruit_pool.append(mi)
		_fruit_used.append(false)
	# clouds
	for i in 10:
		var mi := MeshInstance3D.new()
		mi.mesh = _cloud_meshes[i % 3]
		mi.visible = false
		_world.add_child(mi)
		_cloud_pool.append(mi)
		_cloud_used.append(false)
	# tall trees (soft obstacles)
	var tmesh := TerrainS.mesh_of(TerrainS.NK + "tree_tall.glb")
	for i in 8:
		var n := Node3D.new()
		var mi := MeshInstance3D.new()
		mi.mesh = tmesh
		n.add_child(mi)
		n.visible = false
		_world.add_child(n)
		_tree_pool.append(n)
		_tree_used.append(false)
	# buddies
	for i in 3:
		var b := BirdS.new()
		b.auto_flap_hz = 2.6
		b.scale = Vector3.ONE * 0.55
		b.visible = false
		_world.add_child(b)
		_buddy_pool.append(b)
		_buddy_used.append(false)
	# wind streaks
	var smesh := BoxMesh.new()
	smesh.size = Vector3(5.0, 0.05, 0.05)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.albedo_color = Color(1, 1, 1, 0.65)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for i in 12:
		var mi := MeshInstance3D.new()
		mi.mesh = smesh
		mi.material_override = smat
		mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_world.add_child(mi)
		_streaks.append(mi)
		_streak_ofs.append(Vector3(rng.randf_range(-14, 14), rng.randf_range(-3, 5), rng.randf_range(-20, 4)))
	# sparkles
	var tex := load("res://assets/kenney/particles/star_05.png") as Texture2D
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	pm.vertex_color_use_as_albedo = true
	pm.albedo_texture = tex
	pm.disable_fog = true
	var quad := QuadMesh.new()
	quad.size = Vector2(0.8, 0.8)
	quad.material = pm
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 0.8, 1))
	ramp.set_color(1, Color(1, 0.8, 0.2, 0))
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.5))
	curve.add_point(Vector2(0.25, 1.0))
	curve.add_point(Vector2(1, 0.0))
	for i in 6:
		var p := CPUParticles3D.new()
		p.mesh = quad
		p.amount = 22
		p.lifetime = 0.9
		p.one_shot = true
		p.explosiveness = 1.0
		p.emitting = false
		p.direction = Vector3.UP
		p.spread = 180.0
		p.initial_velocity_min = 3.0
		p.initial_velocity_max = 7.5
		p.gravity = Vector3(0, -1.5, 0)
		p.damping_min = 2.0
		p.damping_max = 4.0
		p.color_ramp = ramp
		p.scale_amount_curve = curve
		p.scale_amount_min = 0.7
		p.scale_amount_max = 1.5
		p.local_coords = false
		_world.add_child(p)
		_sparks.append(p)
	# chime players
	for i in 4:
		var pl := AudioStreamPlayer.new()
		pl.stream = load("res://assets/audio/sfx/star.ogg")
		pl.bus = "SFX"
		pl.volume_db = -3.0
		add_child(pl)
		_chime.append(pl)


# ------------------------------------------------------------------------------------------
# HUD
# ------------------------------------------------------------------------------------------

func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 6
	add_child(_ui)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(root)
	_hint = UIStyle.label("", 64, UIStyle.WHITE, 16)
	_hint.position = Vector2(260, 930)
	_hint.size = Vector2(1400, 100)
	_hint.visible = false
	root.add_child(_hint)
	# direction arrows (triangles)
	var dirs := {"up": Vector2(960, 250), "down": Vector2(960, 840), "left": Vector2(210, 520), "right": Vector2(1710, 520)}
	for k: String in dirs.keys():
		var pg := Polygon2D.new()
		var pts := PackedVector2Array([Vector2(0, -70), Vector2(80, 50), Vector2(-80, 50)])
		var rot := {"up": 0.0, "right": PI * 0.5, "down": PI, "left": -PI * 0.5}[k] as float
		var xf := Transform2D(rot, Vector2.ZERO)
		var tp := PackedVector2Array()
		for p in pts:
			tp.append(xf * p)
		pg.polygon = tp
		pg.color = Color("ffe14d")
		pg.position = dirs[k]
		pg.visible = false
		var ol := Line2D.new()
		var closed := tp.duplicate()
		closed.append(tp[0])
		ol.points = closed
		ol.width = 10.0
		ol.default_color = UIStyle.INK
		ol.joint_mode = Line2D.LINE_JOINT_ROUND
		ol.z_index = -1
		pg.add_child(ol)
		root.add_child(pg)
		_arrows[k] = pg
	# progress bar
	_bar_bg = Control.new()
	_bar_bg.position = Vector2(960 - _bar_w * 0.5, 118)
	_bar_bg.size = Vector2(_bar_w, 26)
	root.add_child(_bar_bg)
	var bgr := ColorRect.new()
	bgr.color = Color(0.1, 0.2, 0.4, 0.55)
	bgr.size = Vector2(_bar_w, 16)
	bgr.position = Vector2(0, 5)
	_bar_bg.add_child(bgr)
	_bar_bird = ColorRect.new()
	_bar_bird.color = Color("ff8a3d")
	_bar_bird.size = Vector2(26, 26)
	_bar_bird.pivot_offset = Vector2(13, 13)
	_bar_bird.rotation = PI * 0.25
	_bar_bird.z_index = 3
	_bar_bg.add_child(_bar_bird)


func _rebuild_bar() -> void:
	for d in _bar_dots:
		d.queue_free()
	_bar_dots.clear()
	var total := nest_s
	for rg in rings:
		var dot := ColorRect.new()
		dot.size = Vector2(12, 12)
		dot.position = Vector2(_bar_w * rg.s / total - 6.0, 8)
		dot.color = Color("7fe8ff")
		_bar_bg.add_child(dot)
		_bar_dots.append(dot)
	var nd := ColorRect.new()
	nd.size = Vector2(26, 20)
	nd.position = Vector2(_bar_w - 22, 3)
	nd.color = Color("b5793a")
	_bar_bg.add_child(nd)
	_bar_dots.append(nd)


func popup(text: String, color := Color("ffd23c"), pos := Vector2(960, 430), size := 96) -> void:
	var l := UIStyle.label(text, size, color, 18)
	l.position = pos - Vector2(400, 60)
	l.size = Vector2(800, 120)
	l.pivot_offset = Vector2(400, 60)
	l.scale = Vector2.ONE * 0.5
	_ui.add_child(l)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "position:y", pos.y - 160.0, 1.1)
	tw.tween_property(l, "modulate:a", 0.0, 0.5).set_delay(0.7)
	tw.chain().tween_callback(l.queue_free)


# ------------------------------------------------------------------------------------------
# Level setup
# ------------------------------------------------------------------------------------------

func _start_level(lv: int) -> void:
	level = lv
	_rng.seed = lv * 7717 + 31
	speed = difficulty(7.6, 11.5)
	sink = difficulty(0.55, 1.1)
	var n_rings := int(round(difficulty(16, 34)))
	var spacing := difficulty(26.0, 24.0)
	var ring_r := difficulty(3.0, 1.6)
	var dy_max := difficulty(1.6, 4.2)
	var dx_max := difficulty(2.6, 6.0)
	var xr := difficulty(3.0, 5.0)
	_clear_items()
	rings.clear()
	fruits.clear()
	clouds.clear()
	trees.clear()
	buddies.clear()
	gusts.clear()
	var cx := 0.0
	var cy := 5.0
	var cs := 36.0
	for i in n_rings:
		var it := Item.new()
		cs += spacing * _rng.randf_range(0.92, 1.08) if i > 0 else 0.0
		cx = clampf(cx + _rng.randf_range(-dx_max, dx_max), -xr, xr)
		cy = clampf(cy + _rng.randf_range(-dy_max, dy_max), 3.2, 9.0)
		if i == 0:
			cx = 0.0
			cy = 5.0
		it.s = cs
		it.x = cx
		it.y = cy
		it.r = ring_r
		if level >= 4 and i > 1 and _rng.randf() < difficulty(0.0, 0.55):
			if _rng.randf() < 0.5:
				it.mx = minf(difficulty(1.0, 2.2), xr - absf(cx) + 1.0)
			else:
				it.my = minf(difficulty(0.8, 1.6), cy - 3.2 + 0.3)
			it.fr = _rng.randf_range(0.8, 1.4)
			it.ph = _rng.randf() * TAU
		rings.append(it)
	nest_s = rings[rings.size() - 1].s + 70.0
	nest_x = 0.0
	nest_y = TerrainS.ground_h(nest_x, -nest_s) + 0.3
	# fruits between rings
	for i in n_rings - 1:
		var a := rings[i]
		var b := rings[i + 1]
		for k in 2:
			var f := Item.new()
			var t := 0.33 + 0.34 * k
			f.s = lerpf(a.s, b.s, t)
			f.x = lerpf(a.x, b.x, t)
			f.y = lerpf(a.y, b.y, t) + 0.5
			f.r = 1.5
			f.kind = _rng.randi() % FRUITS.size()
			fruits.append(f)
	# clouds that make the bird sneeze
	if level >= 2:
		var nc := int(round(difficulty(1.0, 9.0))) + 1
		for i in nc:
			var g := _rng.randi_range(1, n_rings - 2)
			var a := rings[g]
			var b := rings[g + 1]
			var c := Item.new()
			c.s = (a.s + b.s) * 0.5 + _rng.randf_range(-3, 3)
			var lx := (a.x + b.x) * 0.5
			var ly := (a.y + b.y) * 0.5
			var off := a.r * 0.4 + difficulty(4.6, 0.8) + 1.2
			c.r = _rng.randf_range(1.9, 2.6)
			if _rng.randf() < 0.6:
				c.x = lx + (1.0 if _rng.randf() < 0.5 else -1.0) * off
				c.y = ly + _rng.randf_range(-1.0, 1.0)
			else:
				c.x = lx + _rng.randf_range(-1.0, 1.0)
				c.y = clampf(ly + (1.0 if _rng.randf() < 0.5 else -1.0) * off, 2.6, 10.0)
			c.kind = _rng.randi() % 3
			clouds.append(c)
	# tall tree tops
	if level >= 3:
		var nt := int(clampf((level - 2) * 1.3, 1.0, 9.0))
		for i in nt:
			var g := _rng.randi_range(1, n_rings - 2)
			var a := rings[g]
			var b := rings[g + 1]
			var tr := Item.new()
			tr.s = (a.s + b.s) * 0.5 + _rng.randf_range(-4, 4)
			var off := a.r * 0.3 + difficulty(4.2, 0.5) + 1.2
			tr.x = clampf((a.x + b.x) * 0.5 + (1.0 if _rng.randf() < 0.5 else -1.0) * off, -6.5, 6.5)
			tr.top = clampf((a.y + b.y) * 0.5 + _rng.randf_range(-1.0, 1.5), 3.5, 9.0)
			tr.r = 1.7
			trees.append(tr)
	# wind gusts
	if level >= 3:
		var ng := int(clampf((level - 2) * 0.9, 1.0, 6.0))
		for i in ng:
			var g := _rng.randi_range(1, n_rings - 2)
			var gu := Item.new()
			gu.s = rings[g].s - 6.0
			gu.data = 26.0
			gu.mx = (1.0 if _rng.randf() < 0.5 else -1.0) * difficulty(1.8, 3.0)
			gusts.append(gu)
	# small birds to follow
	if level >= 5:
		var nb := int(clampf((level - 3) / 2.0, 1.0, 3.0))
		for i in nb:
			var bd := Item.new()
			var g := _rng.randi_range(3, n_rings - 1)
			bd.s = rings[g].s * 0.5
			bd.ph = _rng.randf() * TAU
			buddies.append(bd)
	for arr in [rings, fruits, clouds, trees, gusts]:
		arr.sort_custom(func(a: Item, b: Item) -> bool: return a.s < b.s)
	# reset flight state
	s = 0.0
	bx = 0.0
	by = 5.0
	vy = 0.0
	steer = 0.0
	_steer_v = 0.0
	state = "fly"
	ring_idx = 0
	rings_got = 0
	combo = 0
	flaps_total = 0
	hits = 0
	t_game = 0.0
	_wobble = 0.0
	_slow = 0.0
	_hit_cd = 0.0
	_gust_off = 0.0
	_gust_dir = 0.0
	_approach_t = 0.0
	_land_t = 0.0
	_since_flap_hint = 0.0
	flap.reset()
	bird.rotation = Vector3.ZERO
	bird.scale = Vector3.ONE * bird_scale
	_nest.visible = false
	terrain.reset(level)
	terrain.update_chunks(0.0)
	if dbg_warp != 0.0:
		s = dbg_warp if dbg_warp > 0.0 else nest_s + dbg_warp
		while ring_idx < rings.size() and rings[ring_idx].s < s:
			rings[ring_idx].done = true
			rings_got += 1
			ring_idx += 1
		if ring_idx < rings.size():
			by = rings[ring_idx].y
			bx = rings[ring_idx].x
		else:
			state = "approach"
			_nest.visible = true
			by = 6.0
	if dbg_icon:
		s = rings[0].s + 1.6
		bx = 0.0
		by = 5.0
		_hud.visible = false
		_ui.visible = false
	_rebuild_bar()
	_ring_target_materials()
	set_hud_text("Halka: %d / %d" % [rings_got, n_rings])
	_update_visuals(0.016, true)


func _clear_items() -> void:
	for arr in [[_ring_pool, _ring_used], [_fruit_pool, _fruit_used], [_cloud_pool, _cloud_used],
			[_tree_pool, _tree_used], [_buddy_pool, _buddy_used]]:
		var pool: Array = arr[0]
		var used: Array = arr[1]
		for i in pool.size():
			(pool[i] as Node3D).visible = false
			used[i] = false
	for st in _streaks:
		st.visible = false


# ------------------------------------------------------------------------------------------
# Per-frame
# ------------------------------------------------------------------------------------------

func _process(dt: float) -> void:
	super._process(dt)
	_update_arms(dt)
	if dbg_autoflap:
		autopilot(Kinect.sim_child)
	if running and not finished:
		pass
	else:
		_update_visuals(dt, false)


func _update_arms(dt: float) -> void:
	if dbg_icon:
		bird.set_arms(0.35, 0.35)
		return
	if body == null or not body.tracked:
		return
	var sl := body.joint(KJ.SHOULDER_L)
	var sr := body.joint(KJ.SHOULDER_R)
	var wl := body.joint(KJ.WRIST_L)
	var wr := body.joint(KJ.WRIST_R)
	_arm_l = BirdS.wing_angle_from_arm(wl.x - sl.x, wl.y - sl.y)
	_arm_r = BirdS.wing_angle_from_arm(wr.x - sr.x, wr.y - sr.y)
	bird.set_arms(_arm_l, _arm_r)
	flap.update(body, dt)
	steer = _read_steer()


## Steering: where the child stands (side step) plus how far the body leans.
func _read_steer() -> float:
	var h := maxf(body.height, 0.8)
	var off := body.lateral_offset() / (0.25 * h)
	var head := body.joint(KJ.HEAD)
	var hip := body.joint(KJ.SPINE_BASE)
	var lean := (head.x - hip.x) / (0.40 * h * 0.30)
	if absf(lean) < 0.22:
		lean = 0.0
	else:
		lean -= signf(lean) * 0.22
	if absf(off) < 0.12:
		off = 0.0
	return clampf(off + lean, -1.0, 1.0)


func _on_flap(strength: float) -> void:
	if not running or finished or state == "landing" or state == "done":
		return
	flaps_total += 1
	vy = minf(vy + 2.7 * strength, 4.2)
	_since_flap_hint = 0.0
	if _flap_sfx_cd <= 0.0:
		Audio.play_sfx("jump", -16.0, 0.15)
		_flap_sfx_cd = 0.25


func _game_process(dtr: float) -> void:
	if dbg_icon:
		_update_visuals(dtr, true)
		return
	var dt := minf(dtr, 0.05)
	t_game += dt
	_flap_sfx_cd -= dt
	_hit_cd -= dt
	_since_flap_hint += dt
	_wobble = maxf(0.0, _wobble - dt)
	_slow = maxf(0.0, _slow - dt)
	# vertical: glide sinks slowly, every flap pushes up
	var sink_now := sink
	if state == "approach" and flap.since_flap > 1.0:
		sink_now = sink + 0.5
	if state == "approach":
		_approach_t += dt
		if _approach_t > 28.0:
			sink_now += (_approach_t - 28.0) * 0.4
	if state != "landing":
		vy += (-sink_now - vy) * (1.0 - exp(-1.8 * dt))
		by += vy * dt
	# forward
	var v := speed * (1.0 - 0.45 * clampf(_slow, 0.0, 1.0))
	var dist_nest := nest_s - s
	if state != "fly":
		v = minf(v, maxf(speed * smoothstep(0.0, 50.0, dist_nest), 3.0))
		v = minf(v, dist_nest * 1.1 + 0.3)
	if state == "landing":
		v = 0.0
	_speed_now = v
	s = minf(s + v * dt, nest_s)
	# lateral
	var tx := steer * X_RANGE
	var in_gust := false
	for g in gusts:
		if s >= g.s and s <= g.s + g.data:
			in_gust = true
			_gust_dir = signf(g.mx)
			tx += g.mx * 1.5
			if _gust_off == 0.0:
				pass
	if in_gust and not _was_gust:
		popup("Rüzgar!", Color("d8f2ff"), Vector2(960, 330), 80)
		_was_gust = true
	elif not in_gust:
		_was_gust = false
	if state != "fly":
		var w := 1.0 - smoothstep(0.0, 45.0, dist_nest)
		tx = lerpf(tx, nest_x, w * 0.92)
	tx = clampf(tx, -X_RANGE - 1.5, X_RANGE + 1.5)
	var old_bx := bx
	bx = lerpf(bx, tx, 1.0 - exp(-3.2 * dt))
	_steer_v = lerpf(_steer_v, (bx - old_bx) / maxf(dt, 0.001), 1.0 - exp(-8.0 * dt))
	# ground and ceiling (soft)
	var gh := TerrainS.ground_h(bx, -s)
	var min_y := maxf(gh, 0.0) + 1.3
	if by < min_y and state != "landing":
		by = lerpf(by, min_y, 0.5)
		vy = maxf(vy, 0.6)
		if _ground_cd <= 0.0:
			Audio.play_sfx("bump", -12.0)
			_ground_cd = 1.5
			_wobble = 0.5
	_ground_cd -= dt
	if by > Y_MAX:
		by = Y_MAX
		vy = minf(vy, 0.0)
	if state == "fly" or state == "approach":
		_check_rings()
		_check_fruits()
		_check_clouds()
		_check_trees()
		_check_buddies(dt)
	if state == "fly" and ring_idx >= rings.size():
		state = "approach"
		_nest.visible = true
		popup("Yuvaya süzül!", Color("ffffff"), Vector2(960, 330), 86)
	if state == "approach":
		var d := nest_s - s
		if d < 4.0 and absf(bx - nest_x) < 3.4 and by < nest_y + 2.9:
			_begin_landing()
	elif state == "landing":
		_land_t += dt
		var k := smoothstep(0.0, 1.0, _land_t / 1.4)
		bx = lerpf(bx, nest_x, k)
		by = lerpf(by, nest_y + 0.75, k)
		if _land_t > 1.4 and state == "landing":
			_finish_landing()
	elif state == "done":
		_land_t += dt
		if _land_t > 3.4 and not finished:
			var ratio := float(rings_got) / float(rings.size())
			level_complete(3 if ratio >= 0.8 else (2 if ratio >= 0.5 else 1))
	_update_visuals(dt, false)
	_update_hints(dt)


var _was_gust := false


func _check_rings() -> void:
	while ring_idx < rings.size() and rings[ring_idx].s <= s:
		var rg := rings[ring_idx]
		var p := rg.xy(t_game)
		var d := Vector2(bx - p.x, by - p.y).length()
		if d < rg.r + 0.55:
			_ring_passed(rg, p)
		else:
			rg.missed = true
			combo = 0
			Audio.play_sfx("hover", -10.0)
		ring_idx += 1
		_ring_target_materials()
		set_hud_text("Halka: %d / %d" % [rings_got, rings.size()])
		_update_bar_dots()


func _ring_passed(rg: Item, p: Vector2) -> void:
	rg.done = true
	rings_got += 1
	combo += 1
	add_score(10 + mini(combo, 10) * 2)
	var pl := _chime[_chime_i]
	_chime_i = (_chime_i + 1) % _chime.size()
	pl.pitch_scale = pow(2.0, float(mini(combo - 1, 8)) * 2.0 / 12.0)
	pl.play()
	sparkle(Vector3(p.x, p.y, -rg.s), 0)
	if combo >= 3 and combo % 3 == 0:
		popup(["Süper!", "Harika!", "Bravo!"][(combo / 3) % 3], Color("ffd23c"))


func _check_fruits() -> void:
	for f in fruits:
		if f.done or f.slot < 0:
			continue
		if absf(f.s - s) > 2.2:
			continue
		var d := Vector3(bx - f.x, by - f.y, (s - f.s)).length()
		if d < f.r + 0.2:
			f.done = true
			add_score(5)
			Audio.play_sfx("coin", -6.0, 0.1)
			sparkle(Vector3(f.x, f.y, -f.s), 1)


func _check_clouds() -> void:
	for c in clouds:
		if c.slot < 0 or absf(c.s - s) > c.r + 1.0:
			continue
		var d := Vector3(bx - c.x, by - c.y, (s - c.s)).length()
		if d < c.r + 0.7 and _hit_cd <= 0.0:
			_hit_cd = 1.8
			_wobble = 1.2
			_slow = 1.0
			combo = 0
			hits += 1
			bird.sneeze()
			Audio.play_sfx("bump", -4.0, 0.2)
			popup("Hapşuu!", Color("ffffff"), Vector2(960, 480), 96)
			vy = 0.5
			bx += signf(bx - c.x) * 0.6


func _check_trees() -> void:
	for tr in trees:
		if tr.slot < 0 or absf(tr.s - s) > 1.6:
			continue
		if absf(bx - tr.x) < tr.r + 0.5 and by < tr.top + 0.6 and _hit_cd <= 0.0:
			_hit_cd = 1.4
			_wobble = 1.0
			_slow = 0.8
			combo = 0
			hits += 1
			vy = maxf(vy, 2.0)
			by = maxf(by, tr.top + 0.4)
			Audio.play_sfx("bump", -4.0, 0.1)
			popup("Hoppala!", Color("ffffff"), Vector2(960, 480), 90)


func _check_buddies(dt: float) -> void:
	for b in buddies:
		if b.done:
			continue
		b.s += speed * 0.52 * dt
		if b.slot < 0:
			continue
		var p := _line_at(b.s)
		var pos := Vector3(p.x + sin(t_game * 1.5 + b.ph) * 0.9, p.y + 1.0 + sin(t_game * 2.2 + b.ph) * 0.4, -b.s)
		b.x = pos.x
		b.y = pos.y
		if Vector3(bx - pos.x, by - pos.y, s - b.s).length() < 2.6:
			b.done = true
			add_score(15)
			sparkle(pos, 2)
			Audio.play_sfx("star", -3.0)
			popup("Arkadaş!", Color("ffb3d9"), Vector2(960, 430))


func _line_at(sv: float) -> Vector2:
	if rings.is_empty():
		return Vector2.ZERO
	if sv <= rings[0].s:
		return Vector2(rings[0].x, rings[0].y)
	for i in rings.size() - 1:
		var a := rings[i]
		var b := rings[i + 1]
		if sv <= b.s:
			var t := (sv - a.s) / maxf(b.s - a.s, 0.01)
			return Vector2(lerpf(a.x, b.x, t), lerpf(a.y, b.y, t))
	var l := rings[rings.size() - 1]
	return Vector2(l.x, l.y)


func _begin_landing() -> void:
	state = "landing"
	_land_t = 0.0


func _finish_landing() -> void:
	state = "done"
	_land_t = 0.0
	add_score(50)
	popup("Yuvaya kondun!", Color("ffd23c"), Vector2(960, 400), 110)
	Audio.play_sfx("win", -4.0)
	sparkle(Vector3(nest_x, nest_y + 1.6, -nest_s), 0)
	sparkle(Vector3(nest_x - 1.5, nest_y + 2.4, -nest_s), 1)
	sparkle(Vector3(nest_x + 1.5, nest_y + 2.4, -nest_s), 2)


func sparkle(pos: Vector3, kind: int) -> void:
	var p := _sparks[_spark_i]
	_spark_i = (_spark_i + 1) % _sparks.size()
	p.position = pos
	var cols := [Color("fff2a0"), Color("ffb0c8"), Color("a8f0ff")]
	var g := Gradient.new()
	g.set_color(0, cols[kind % 3])
	g.set_color(1, Color(cols[kind % 3].r, cols[kind % 3].g, cols[kind % 3].b, 0.0))
	p.color_ramp = g
	p.restart()
	p.emitting = true


# ------------------------------------------------------------------------------------------
# Visual sync
# ------------------------------------------------------------------------------------------

func _ring_target_materials() -> void:
	for it in rings:
		if it.slot >= 0:
			_set_ring_mat(it)


func _set_ring_mat(it: Item) -> void:
	var is_next := rings.size() > ring_idx and rings[ring_idx] == it
	var node := _ring_pool[it.slot]
	(node.get_node("Torus") as MeshInstance3D).material_override = _ring_mat_next if is_next else _ring_mat_far


func _update_bar_dots() -> void:
	for i in rings.size():
		var d := _bar_dots[i]
		if rings[i].done:
			d.color = Color("ffd23c")
		elif rings[i].missed:
			d.color = Color(0.5, 0.6, 0.7, 0.8)


func _sync(items: Array[Item], pool: Array, used: Array[bool], kind: String) -> void:
	for it in items:
		var d := it.s - s
		if it.slot >= 0:
			if d < -16.0 or it.done and kind != "ring":
				(pool[it.slot] as Node3D).visible = false
				used[it.slot] = false
				it.slot = -1
			elif it.done and kind == "ring":
				(pool[it.slot] as Node3D).visible = false
				used[it.slot] = false
				it.slot = -1
		elif not it.done and d < VIS and d > -14.0:
			var k := used.find(false)
			if k < 0:
				continue
			used[k] = true
			it.slot = k
			var node := pool[k] as Node3D
			node.visible = true
			match kind:
				"ring":
					node.scale = Vector3.ONE * it.r
					_set_ring_mat(it)
				"fruit":
					(node as MeshInstance3D).mesh = TerrainS.mesh_of(FOOD + FRUITS[it.kind] + ".glb")
					node.scale = Vector3.ONE * 4.6
				"cloud":
					(node as MeshInstance3D).mesh = _cloud_meshes[it.kind]
					node.scale = Vector3.ONE * it.r * 0.85
				"tree":
					var sc := it.top / 1.55
					node.scale = Vector3(sc * 1.1, sc, sc * 1.1)
					node.position = Vector3(it.x, TerrainS.ground_h(it.x, -it.s) - 0.1, -it.s)


func _update_visuals(dt: float, snap: bool) -> void:
	_sync(rings, _ring_pool, _ring_used, "ring")
	_sync(fruits, _fruit_pool, _fruit_used, "fruit")
	_sync(clouds, _cloud_pool, _cloud_used, "cloud")
	_sync(trees, _tree_pool, _tree_used, "tree")
	# buddies
	for b in buddies:
		if b.slot >= 0 and (b.done or b.s < s - 16.0):
			_buddy_pool[b.slot].visible = false
			_buddy_used[b.slot] = false
			b.slot = -1
		elif b.slot < 0 and not b.done and b.s - s < VIS and b.s - s > -14.0:
			var k := _buddy_used.find(false)
			if k >= 0:
				_buddy_used[k] = true
				b.slot = k
				_buddy_pool[k].visible = true
	for b in buddies:
		if b.slot >= 0:
			var p := _line_at(b.s)
			var node := _buddy_pool[b.slot]
			node.position = Vector3(p.x + sin(t_game * 1.5 + b.ph) * 0.9, p.y + 1.0 + sin(t_game * 2.2 + b.ph) * 0.4, -b.s)
	# rings & friends positions
	for it in rings:
		if it.slot >= 0:
			var p := it.xy(t_game)
			var n := _ring_pool[it.slot]
			n.position = Vector3(p.x, p.y, -it.s)
			if not it.done and rings.size() > ring_idx and rings[ring_idx] == it:
				n.scale = Vector3.ONE * it.r * (1.0 + sin(t_game * 5.0) * 0.04)
	for f in fruits:
		if f.slot >= 0:
			var n := _fruit_pool[f.slot]
			n.position = Vector3(f.x, f.y + sin(t_game * 3.0 + f.s) * 0.12, -f.s)
			n.rotation.y += dt * 2.5
	for c in clouds:
		if c.slot >= 0:
			_cloud_pool[c.slot].position = Vector3(c.x, c.y + sin(t_game * 0.8 + c.s) * 0.2, -c.s)
	# bird
	var wob := sin(t_game * 22.0) * 0.28 * clampf(_wobble, 0.0, 1.0)
	var bob := sin(t_game * 2.2) * 0.07
	bird.position = Vector3(bx, by + bob, -s)
	var pitch_t := clampf(vy * 0.075, -0.32, 0.42)
	if state == "landing" or state == "done":
		pitch_t = 0.25 if state == "landing" else 0.0
	bird.rotation.x = lerpf(bird.rotation.x, pitch_t, clampf(dt * 6.0, 0.0, 1.0))
	bird.rotation.z = lerpf(bird.rotation.z, -clampf(_steer_v * 0.045, -0.28, 0.28) + wob, clampf(dt * 8.0, 0.0, 1.0))
	bird.rotation.y = lerpf(bird.rotation.y, -clampf(_steer_v * 0.04, -0.3, 0.3), clampf(dt * 6.0, 0.0, 1.0))
	if state == "done" or state == "landing":
		bird.rotation.y = 0.0
	# shadow blob
	var gh := TerrainS.ground_h(bx, -s)
	_shadow.position = Vector3(bx, maxf(gh, 0.0) + 0.08, -s)
	var hh := clampf((by - gh) / 12.0, 0.0, 1.0)
	_shadow.scale = Vector3.ONE * (1.0 + hh * 0.9)
	(_shadow.material_override as StandardMaterial3D).albedo_color = Color(1, 1, 1, 1.0 - hh * 0.55)
	# nest
	if _nest.visible or state != "fly":
		_nest.position = Vector3(nest_x, nest_y, -nest_s)
	# terrain
	terrain.update_chunks(s)
	# camera
	_update_camera(dt, snap)
	# wind streaks
	var any := false
	for g in gusts:
		if s >= g.s and s <= g.s + g.data:
			any = true
	for i in _streaks.size():
		var st := _streaks[i]
		st.visible = any
		if any:
			var o := _streak_ofs[i]
			o.x += _gust_dir * 38.0 * dt
			if absf(o.x) > 16.0:
				o.x = -_gust_dir * 16.0
			_streak_ofs[i] = o
			st.position = Vector3(bx + o.x, by + o.y, -s + o.z)
	# decorative clouds wrap around the bird
	var mm := _deco_clouds.multimesh
	for i in _deco_data.size():
		var d := _deco_data[i]
		var rel := fposmod(d.z - s * 0.92 + 120.0, 520.0) - 120.0
		var sc := 3.2 + float(i % 5) * 1.1
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(sc * 1.6, sc * 0.8, sc)), Vector3(d.x + bx * 0.5, d.y, -s - rel)))
	# sun follows the camera
	(_world.get_node("Sun") as Node3D).position = Vector3(bx * 0.5 + 150.0, 150.0, -s - 360.0)


func _update_camera(dt: float, snap: bool) -> void:
	if dbg_icon:
		cam.position = Vector3(bx + 1.0, by + 2.2, -s - 5.2)
		cam.look_at(Vector3(bx, by + 0.1, -s), Vector3.UP)
		bird.rotation = Vector3(0.08, -0.25, 0.0)
		return
	var k := 1.0 if snap else clampf(dt * 4.0, 0.0, 1.0)
	var want := Vector3(bx * 0.72, by + 4.0, -s + 7.6)
	var ghc := TerrainS.ground_h(want.x, want.z) + 1.4
	want.y = maxf(want.y, ghc)
	cam.position = cam.position.lerp(want, k)
	var look := Vector3(bx * 0.9, by + 0.3 - clampf(vy, -2.0, 2.0) * 0.1, -s - 7.0)
	cam.look_at(look, Vector3.UP)
	cam.rotation.z += sin(t_game * 25.0) * 0.012 * clampf(_wobble, 0.0, 1.0)
	terrain.follow(cam.position)


func _update_hints(_dt: float) -> void:
	var nr: Item = null
	if ring_idx < rings.size():
		nr = rings[ring_idx]
	var tp := Vector2(nest_x, nest_y + 1.2) if nr == null else nr.xy(t_game)
	var rr := 1.6 if nr == null else nr.r
	var dx := tp.x - bx
	var dy := tp.y - by
	var near := (nr != null and nr.s - s < 70.0) or state == "approach"
	var show := {"up": false, "down": false, "left": false, "right": false}
	if near and state != "landing" and state != "done":
		if dy > rr * 0.8 + 0.8:
			show["up"] = true
		elif dy < -rr * 0.8 - 0.8:
			show["down"] = true
		if dx > rr * 0.8 + 1.0:
			show["right"] = true
		elif dx < -rr * 0.8 - 1.0:
			show["left"] = true
	var pulse := 0.65 + 0.35 * sin(t_game * 8.0)
	for k: String in show.keys():
		var pg := _arrows[k] as Polygon2D
		pg.visible = show[k]
		pg.modulate.a = pulse
	# text hint
	var text := ""
	if _since_flap_hint > 5.0 and state == "fly" and by < 4.5:
		text = "Kollarını kanat gibi çırp!"
	elif state == "approach":
		text = "Kollarını aç, yuvaya süzül!" if by > nest_y + 3.0 else "Yuvaya doğru!"
	_hint.text = text
	_hint.visible = text != ""
	# progress marker
	_bar_bird.position = Vector2(clampf(_bar_w * s / nest_s, 0.0, _bar_w) - 13.0, 0)


# ------------------------------------------------------------------------------------------
# Scripted pilot (used by tests and --kus-autoflap screenshots)
# ------------------------------------------------------------------------------------------

func autopilot(child: VirtualChild) -> void:
	if child == null:
		return
	child.mouse_hand = null
	var tp := Vector2(nest_x, nest_y + 1.0)
	if ring_idx < rings.size():
		var nr := rings[ring_idx]
		tp = nr.xy(t_game + 0.4)
	var want_x := tp.x
	var want_y := tp.y
	if dbg_weave:
		want_x = sin(t_game * 0.5) * 4.0
	if state == "approach" or state == "landing" or state == "done":
		want_y = nest_y + 1.0
		child.flapping = by < nest_y - 0.5 and false
	else:
		child.flapping = by + vy * 0.6 < want_y - 0.2
	var h := child.rig.height
	child.target_x = clampf(want_x, -X_RANGE, X_RANGE) / X_RANGE * 0.25 * h
