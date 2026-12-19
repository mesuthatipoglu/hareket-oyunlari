class_name DanceStage
extends Node3D
## Procedural 3D disco stage: LED wall, glowing floor, light beams, mirror ball, confetti.
## Draw calls: ~16. No realtime lights except one directional (no shadows).

var floor_mat: ShaderMaterial
var wall_mat: ShaderMaterial
var ball_mat: ShaderMaterial
var beams: Array[Node3D] = []
var beam_mats: Array[ShaderMaterial] = []
var cam: Camera3D
var confetti: GPUParticles3D
var burst_fx: GPUParticles3D
var ball: MeshInstance3D
var _t := 0.0
var beat_pulse := 0.0


func build() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("160b36")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("8a7bd8")
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 0.9
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.1
	sun.light_color = Color("fff0e0")
	sun.rotation_degrees = Vector3(-38, 25, 0)
	sun.shadow_enabled = false
	add_child(sun)
	var rim := OmniLight3D.new()
	rim.light_color = Color("ff5db0")
	rim.light_energy = 1.6
	rim.omni_range = 7.0
	rim.position = Vector3(-2.6, 2.2, 1.6)
	add_child(rim)
	cam = Camera3D.new()
	cam.fov = 42.0
	cam.position = Vector3(0, 1.9, 6.4)
	add_child(cam)
	cam.look_at(Vector3(0, 1.05, 0), Vector3.UP)
	# floor
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(22, 14)
	fl.mesh = pm
	floor_mat = ShaderMaterial.new()
	floor_mat.shader = load("res://games/dans/floor.gdshader")
	fl.material_override = floor_mat
	fl.position = Vector3(0, 0, -1.5)
	add_child(fl)
	# LED wall
	var wl := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(15, 7)
	wl.mesh = qm
	wall_mat = ShaderMaterial.new()
	wall_mat.shader = load("res://games/dans/wall.gdshader")
	wl.material_override = wall_mat
	wl.position = Vector3(0, 3.5, -4.2)
	add_child(wl)
	# side truss lights: glowing pillars
	for sx in [-1.0, 1.0]:
		var pil := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.09
		cm.bottom_radius = 0.09
		cm.height = 6.0
		cm.radial_segments = 8
		pil.mesh = cm
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = Color("2b1b66")
		pmat.emission_enabled = true
		pmat.emission = Color("7b5cff")
		pmat.emission_energy_multiplier = 1.5
		pil.material_override = pmat
		pil.position = Vector3(sx * 4.6, 3.0, -3.9)
		add_child(pil)
	# beams
	var colors := [Color("ff4fa8"), Color("3fd2ff"), Color("ffe24a"), Color("6cff8a"), Color("b46bff")]
	for i in colors.size():
		var cone := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.04
		cyl.bottom_radius = 0.75
		cyl.height = 7.0
		cyl.radial_segments = 20
		cyl.rings = 1
		cyl.cap_top = false
		cyl.cap_bottom = false
		cone.mesh = cyl
		var bm := ShaderMaterial.new()
		bm.shader = load("res://games/dans/beam.gdshader")
		bm.set_shader_parameter("beam_color", colors[i])
		bm.set_shader_parameter("strength", 0.55)
		cone.material_override = bm
		cone.position = Vector3(0, -3.5, 0)
		var pivot := Node3D.new()
		pivot.position = Vector3(-4.0 + i * 2.0, 5.4, -2.6)
		pivot.add_child(cone)
		add_child(pivot)
		beams.append(pivot)
		beam_mats.append(bm)
	# mirror ball
	ball = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 24
	sm.rings = 12
	ball.mesh = sm
	ball_mat = ShaderMaterial.new()
	ball_mat.shader = load("res://games/dans/ball.gdshader")
	ball.material_override = ball_mat
	ball.position = Vector3(0, 4.1, -2.2)
	add_child(ball)
	var wire := MeshInstance3D.new()
	var wm := CylinderMesh.new()
	wm.top_radius = 0.01
	wm.bottom_radius = 0.01
	wm.height = 3.0
	wm.radial_segments = 4
	wire.mesh = wm
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.8, 0.8, 0.9)
	wmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wire.material_override = wmat
	wire.position = Vector3(0, 5.6, -2.2)
	add_child(wire)
	_build_confetti()


func _confetti_material() -> ParticleProcessMaterial:
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, -1, 0)
	pm.spread = 25.0
	pm.initial_velocity_min = 0.2
	pm.initial_velocity_max = 0.9
	pm.gravity = Vector3(0, -0.9, 0)
	pm.angular_velocity_min = -200.0
	pm.angular_velocity_max = 200.0
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	pm.damping_min = 0.0
	pm.damping_max = 0.3
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	g.offsets = PackedFloat32Array([0.0, 0.17, 0.34, 0.5, 0.67, 0.84])
	g.colors = PackedColorArray([Color("ff4fa8"), Color("3fd2ff"), Color("ffe24a"), Color("6cff8a"), Color("b46bff"), Color("ff8a3d")])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_initial_ramp = gt
	return pm


func _confetti_mesh() -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(0.09, 0.05)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(1, 1, 1)
	q.material = m
	return q


func _build_confetti() -> void:
	confetti = GPUParticles3D.new()
	confetti.amount = 110
	confetti.lifetime = 6.0
	confetti.preprocess = 6.0
	var pm := _confetti_material()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(4.5, 0.2, 2.0)
	confetti.process_material = pm
	confetti.draw_pass_1 = _confetti_mesh()
	confetti.position = Vector3(0, 5.0, -0.5)
	confetti.visibility_aabb = AABB(Vector3(-8, -8, -4), Vector3(16, 10, 8))
	add_child(confetti)
	burst_fx = GPUParticles3D.new()
	burst_fx.amount = 70
	burst_fx.lifetime = 1.6
	burst_fx.one_shot = true
	burst_fx.explosiveness = 1.0
	burst_fx.emitting = false
	var bp := _confetti_material()
	bp.direction = Vector3(0, 1, 0)
	bp.spread = 70.0
	bp.initial_velocity_min = 3.0
	bp.initial_velocity_max = 6.5
	bp.gravity = Vector3(0, -6.0, 0)
	bp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	bp.emission_sphere_radius = 0.3
	bp.scale_min = 1.0
	bp.scale_max = 1.8
	burst_fx.process_material = bp
	burst_fx.draw_pass_1 = _confetti_mesh()
	burst_fx.position = Vector3(1.4, 1.2, 0.6)
	burst_fx.visibility_aabb = AABB(Vector3(-8, -4, -6), Vector3(16, 12, 12))
	add_child(burst_fx)


func pop_confetti() -> void:
	burst_fx.restart()
	burst_fx.emitting = true


func update_fx(dt: float, beat_p: float, beat_ph: float, beat_no: int, song_t: float) -> void:
	_t += dt
	beat_pulse = beat_p
	floor_mat.set_shader_parameter("beat_pulse", beat_p)
	floor_mat.set_shader_parameter("beat_phase", beat_ph)
	floor_mat.set_shader_parameter("beat_index", float(beat_no))
	floor_mat.set_shader_parameter("tm", song_t)
	wall_mat.set_shader_parameter("beat_pulse", beat_p)
	wall_mat.set_shader_parameter("beat_index", float(beat_no))
	wall_mat.set_shader_parameter("tm", song_t)
	ball_mat.set_shader_parameter("tm", _t)
	ball.rotation.y += dt * 0.8
	for i in beams.size():
		var b := beams[i]
		var ph := _t * (0.6 + 0.15 * i) + i * 1.7
		b.rotation = Vector3(sin(ph) * 0.45, 0.0, cos(ph * 0.8) * 0.5 + (i - 2) * 0.12)
		beam_mats[i].set_shader_parameter("strength", 0.40 + 0.30 * beat_p)
