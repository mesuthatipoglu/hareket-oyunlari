class_name RunnerBase
extends MotionGame
## Shared engine of the two 3-lane endless-runner games (city / snow).
## The player stands still at the origin; the world scrolls towards +z. Everything that scrolls
## (chunks, obstacles, coins) is pooled. Subclasses only provide the theme (see "THEME HOOKS").
##
## Track coordinate `s` of an entity = metres from the start; its world z is `dist - s`.

const LANE_W := 2.4
const CHUNK_LEN := 12.0
const N_CHUNKS := 11
const AHEAD := 96.0
const JUMP_G := 29.0
const JUMP_V := 9.9            ## peak 1.69 m, air time 0.68 s
const RAMP_G := 12.0
const RAMP_V := 9.0            ## peak 3.4 m, air time 1.5 s
const STAND_H := 1.5
const CROUCH_H := 0.8
const HAND_APART := 0.30       ## hands further apart than this fraction of body height = "arms open"

signal coin_collected
signal hit_taken(hearts_left: int)
signal trick_done

# ---- theme (filled by subclass in _theme()) ----
var T := {}

# ---- nodes ----
var slope: Node3D
var ents_root: Node3D
var chunks: Array[Node3D] = []
var cam: Camera3D
var sun: DirectionalLight3D
var player: Node3D
var pivot: Node3D
var anim: AnimationPlayer
var shield_fx: MeshInstance3D
var magnet_fx: MeshInstance3D
var hud3: RunHud
var dust: CPUParticles3D
var sparks: Array[CPUParticles3D] = []
var _spark_i := 0
var lines: Array[MeshInstance3D] = []

var ent_pool: RunEntity.Pool
var scn_pool: RunEntity.Pool
var live: Array[RunEntity] = []
var rng := RandomNumberGenerator.new()

# ---- run state ----
var dist := 0.0
var goal := 600.0
var dist0 := 0.0
var speed := 9.0
var base_speed := 9.0
var t_run := 0.0
var px := 0.0
var py := 0.0
var vy := 0.0
var grounded := true
var ramp_air := false
var on_ramp: RunEntity = null
var jump_buffer := 0.0
var lane_from := 0.0
var lane_to := 0.0
var lane_t := 1.0
var hearts := 3
var hits := 0
var coins_got := 0
var coins_spawned := 0
var streak := 0
var tricks := 0
var invuln := 0.0
var stumble := 0.0
var shield_t := 0.0
var magnet_t := 0.0
var shake := 0.0
var next_s := 30.0
var next_power_s := 140.0
var last_pattern := ""
var trick_hold := 0.0
var trick_spin := -1.0
var ending := -1.0
var debug_no_spawn := false
var fixed_seed := 0
var _cam_x := 0.0
var _anim_name := ""
var _banner_cool := 0.0
var _dist_prev := 0.0

var _marker_mats := {}
var _star_mesh: ArrayMesh
var _spin_shader: Shader


# =========================================================== THEME HOOKS (override)
func _theme() -> Dictionary:
	return {}

func _build_chunk_static(_chunk: Node3D) -> void:
	pass

func _decorate_chunk(_chunk: Node3D, _idx: int) -> void:
	pass

func _make_scenery(_key: String) -> RunEntity:
	return RunEntity.new()

## Build the model + hit box of an obstacle / coin variant. Must set e.kind and hit box fields.
func _build_entity(_key: String) -> RunEntity:
	return RunEntity.new()

## Add model parts for the player (character, sled…) to `pv`. Return the AnimationPlayer.
func _build_player(_pv: Node3D) -> AnimationPlayer:
	return null

func _extra_world() -> void:
	pass

func _allowed_patterns() -> Array:
	return ["coins", "block1"]


func _sfx(name: String, vol := 0.0, pitch_var := 0.06) -> void:
	Audio.play_sfx(name, vol, pitch_var)


func _music(path: String) -> void:
	Audio.play_music(path)


# =========================================================== SETUP
func _game_ready() -> void:
	T = _theme()
	if fixed_seed != 0:
		rng.seed = fixed_seed
	else:
		rng.randomize()
	_build_env()
	slope = Node3D.new()
	slope.name = "World"
	slope.rotation.x = T.get("slope", 0.0)
	add_child(slope)
	ents_root = Node3D.new()
	slope.add_child(ents_root)
	_marker_mats = {}
	_spin_shader = Shader.new()
	_spin_shader.code = """shader_type spatial;
uniform vec4 col : source_color = vec4(1.0, 0.8, 0.1, 1.0);
void vertex() {
	float a = TIME * 3.0;
	float c = cos(a); float s = sin(a);
	VERTEX = vec3(c * VERTEX.x + s * VERTEX.z, VERTEX.y, -s * VERTEX.x + c * VERTEX.z);
	NORMAL = vec3(c * NORMAL.x + s * NORMAL.z, NORMAL.y, -s * NORMAL.x + c * NORMAL.z);
}
void fragment() {
	ALBEDO = col.rgb; EMISSION = col.rgb * 0.45; METALLIC = 0.4; ROUGHNESS = 0.35;
}"""
	_star_mesh = RunFit.star_mesh()
	scn_pool = RunEntity.Pool.new(slope, _make_scenery)
	ent_pool = RunEntity.Pool.new(ents_root, _build_entity_full)
	for i in N_CHUNKS:
		var c := Node3D.new()
		c.name = "Chunk%d" % i
		c.set_meta("scn", [])
		c.set_meta("s", 0.0)
		slope.add_child(c)
		_build_chunk_static(c)
		chunks.append(c)
	_extra_world()
	for kind: String in T["variants"]:
		for key: String in T["variants"][kind]:
			ent_pool.prewarm(key, 3 if kind in ["coin", "block", "low", "high"] else 2)
	for key: String in T["variants"]["coin"]:
		ent_pool.prewarm(key, 36 / (T["variants"]["coin"] as Array).size())
	if T.get("ramps", false):
		ent_pool.prewarm("ramp", 2)
	ent_pool.prewarm("magnet", 1)
	ent_pool.prewarm("shield", 1)
	ent_pool.prewarm("finish", 1)
	_build_player_node()
	_build_cam()
	_build_fx()
	hud3 = RunHud.new()
	var cl := CanvasLayer.new()
	cl.layer = 9
	add_child(cl)
	cl.add_child(hud3)
	lane_changed.connect(_on_lane_changed)
	jumped.connect(_on_jumped)
	crouch_started.connect(func() -> void:
		if not grounded:
			vy = minf(vy, -9.0))
	_music(T["music"])


func _build_env() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = T["sky_top"]
	sm.sky_horizon_color = T["sky_horizon"]
	sm.ground_horizon_color = T["sky_horizon"]
	sm.ground_bottom_color = T["fog"]
	sm.sky_curve = 0.18
	sm.sun_angle_max = 20.0
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = T.get("ambient", 0.9)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = T.get("exposure", 1.0)
	env.fog_enabled = true
	env.fog_light_color = T["fog"]
	env.fog_density = T.get("fog_density", 0.011)
	env.fog_sky_affect = 0.35
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -28, 0)
	sun.light_color = T["sun"]
	sun.light_energy = T.get("sun_energy", 1.25)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 36.0
	sun.shadow_bias = 0.06
	sun.shadow_blur = 1.2
	add_child(sun)


func _build_cam() -> void:
	cam = Camera3D.new()
	cam.fov = 70.0
	cam.far = T.get("far", 220.0)
	cam.near = 0.2
	add_child(cam)
	cam.make_current()
	_update_cam(1.0 / 60.0, true)


func _build_player_node() -> void:
	player = Node3D.new()
	player.name = "Player"
	add_child(player)
	pivot = Node3D.new()
	player.add_child(pivot)
	anim = _build_player(pivot)
	if anim != null:
		for n: String in [T["anim_run"], T["anim_slide"], "idle", "crouch", "sprint"]:
			if anim.has_animation(n):
				anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
		anim.get_animation(T["anim_jump"]).loop_mode = Animation.LOOP_NONE
	var sm := SphereMesh.new()
	sm.radius = 1.15
	sm.height = 2.3
	sm.radial_segments = 20
	sm.rings = 10
	shield_fx = MeshInstance3D.new()
	shield_fx.mesh = sm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.85, 0.2, 0.28)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	shield_fx.material_override = m
	shield_fx.position.y = 0.85
	shield_fx.visible = false
	shield_fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	player.add_child(shield_fx)
	var tm := TorusMesh.new()
	tm.inner_radius = 1.0
	tm.outer_radius = 1.12
	magnet_fx = MeshInstance3D.new()
	magnet_fx.mesh = tm
	var mm := StandardMaterial3D.new()
	mm.albedo_color = Color(0.7, 0.4, 1.0, 0.7)
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	magnet_fx.material_override = mm
	magnet_fx.position.y = 0.1
	magnet_fx.visible = false
	magnet_fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	player.add_child(magnet_fx)


func _particles(tex_path: String, color: Color, amount: int, life: float, size: float, one_shot: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = load(tex_path)
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if one_shot else BaseMaterial3D.BLEND_MODE_MIX
	m.billboard_keep_scale = true
	q.material = m
	p.mesh = q
	p.amount = amount
	p.lifetime = life
	p.one_shot = one_shot
	p.explosiveness = 0.95 if one_shot else 0.0
	p.local_coords = false
	p.emitting = false
	p.color = color
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = g
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


func _build_fx() -> void:
	dust = _particles("res://assets/kenney/particles/circle_05.png", T["dust"], 36, 0.55, 0.9, false)
	dust.position = Vector3(0, 0.1, 0.3)
	dust.direction = Vector3(0, 1, 1)
	dust.spread = 35.0
	dust.initial_velocity_min = 1.0
	dust.initial_velocity_max = 2.2
	dust.gravity = Vector3(0, -1.5, 0)
	dust.scale_amount_min = 0.5
	dust.scale_amount_max = 1.2
	player.add_child(dust)
	dust.emitting = true
	for i in 5:
		var sp := _particles("res://assets/kenney/particles/star_04.png", Color(1, 0.9, 0.35), 10, 0.6, 0.45, true)
		sp.direction = Vector3(0, 1, 0)
		sp.spread = 180.0
		sp.initial_velocity_min = 2.5
		sp.initial_velocity_max = 5.0
		sp.gravity = Vector3(0, -6, 0)
		sp.scale_amount_min = 0.6
		sp.scale_amount_max = 1.3
		add_child(sp)
		sparks.append(sp)
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color = Color(1, 1, 1, 0.35)
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for i in 16:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.035, 0.035, 3.0)
		mi.mesh = bm
		mi.material_override = lm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		lines.append(mi)
		_reset_line(mi, true)


func _reset_line(mi: MeshInstance3D, anywhere: bool) -> void:
	var side := -1.0 if rng.randf() < 0.5 else 1.0
	mi.position = Vector3(side * rng.randf_range(2.6, 9.0), rng.randf_range(0.4, 6.0),
			rng.randf_range(-45.0, 6.0) if anywhere else -45.0)


func _spark(pos: Vector3, color := Color(1, 0.9, 0.35)) -> void:
	var sp := sparks[_spark_i]
	_spark_i = (_spark_i + 1) % sparks.size()
	sp.global_position = pos
	sp.color = color
	sp.restart()
	sp.emitting = true


func _marker_mat(col: Color) -> StandardMaterial3D:
	var k := col.to_html()
	if _marker_mats.has(k):
		return _marker_mats[k]
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.set_color(1, Color(1, 1, 1, 0.75))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 4
	gt.height = 64
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = col
	m.albedo_texture = gt
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_marker_mats[k] = m
	return m


# =========================================================== ENTITY FACTORY
func _build_entity_full(key: String) -> RunEntity:
	var e: RunEntity
	match key:
		"magnet", "shield":
			e = _make_power(key)
		"finish":
			e = _make_finish()
		"ramp":
			e = _make_ramp()
		_:
			e = _build_entity(key)
	if e.kind in ["block", "train", "low", "high"]:
		var sp := Sprite3D.new()
		sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sp.shaded = false
		sp.pixel_size = 0.0135
		sp.texture = RunIcons.get_icon("up")
		sp.double_sided = true
		sp.no_depth_test = true
		sp.render_priority = 5
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sp.position = Vector3(0, minf(e.y1 + 0.9, 3.4), 0)
		e.add_child(sp)
		e.icon = sp
	if e.kind in ["block", "train", "low", "high", "ramp"]:
		var col := Color(1.0, 0.25, 0.3)
		if e.kind == "low":
			col = Color(0.2, 0.9, 0.4)
		elif e.kind == "high":
			col = Color(1.0, 0.6, 0.1)
		elif e.kind == "ramp":
			col = Color(0.3, 0.8, 1.0)
		var mk := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(LANE_W - 0.2, e.hl * 2.0 + 5.0)
		mk.mesh = qm
		mk.material_override = _marker_mat(col)
		mk.rotation_degrees.x = -90.0
		mk.position = Vector3(0, 0.05, -2.5)
		mk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		e.add_child(mk)
		e.marker = mk
	return e


func _make_power(key: String) -> RunEntity:
	var e := RunEntity.new()
	e.kind = key
	e.hw = 0.9
	e.hl = 0.8
	e.y0 = 0.0
	e.y1 = 2.0
	var sp := Sprite3D.new()
	sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sp.shaded = false
	sp.pixel_size = 0.0125
	sp.texture = RunIcons.get_icon("star" if key == "shield" else "magnet")
	sp.position.y = 1.3
	sp.no_depth_test = true
	sp.render_priority = 4
	e.add_child(sp)
	e.spin_node = sp
	var ring := RunFit.cyl(0.8, 0.05, RunFit.mat(Color(1, 1, 0.6, 1), 1.5), Vector3(0, 0.1, 0), 20)
	e.add_child(ring)
	e.base_y = 0.0
	return e


func _make_finish() -> RunEntity:
	var e := RunEntity.new()
	e.kind = "finish"
	e.hl = 0.5
	var sh := Shader.new()
	sh.code = """shader_type spatial; render_mode unshaded;
void fragment() { float c = mod(floor(UV.x * 24.0) + floor(UV.y * 3.0), 2.0); ALBEDO = mix(vec3(1.0), vec3(0.1, 0.1, 0.25), c); }"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	var pole := RunFit.mat(Color("ff5d8f"))
	for sx: float in [-4.1, 4.1]:
		e.add_child(RunFit.box(Vector3(0.45, 5.4, 0.45), pole, Vector3(sx, 2.7, 0)))
	var bar := RunFit.box(Vector3(8.8, 1.0, 0.4), sm, Vector3(0, 5.0, 0))
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	e.add_child(bar)
	return e


func _make_ramp() -> RunEntity:
	var e := RunEntity.new()
	e.kind = "ramp"
	e.hw = 1.0
	e.hl = 2.3
	e.y0 = 0.0
	e.y1 = 1.1
	var mesh := RunFit.wedge_mesh(1.05, 2.3, 1.1)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var sh := Shader.new()
	sh.code = """shader_type spatial; render_mode cull_disabled;
void fragment() { float st = mod(floor(UV.y * 9.0), 2.0); vec3 c = mix(vec3(0.05, 0.45, 0.95), vec3(1.0, 0.8, 0.1), st); ALBEDO = c; EMISSION = c * 0.1; ROUGHNESS = 0.4; }"""
	var m1 := ShaderMaterial.new()
	m1.shader = sh
	mi.set_surface_override_material(0, m1)
	var m2 := RunFit.mat(Color("2b6fd6"))
	m2.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.set_surface_override_material(1, m2)
	e.add_child(mi)
	return e


## Standard gold star coin.
func make_star_coin() -> RunEntity:
	var e := RunEntity.new()
	e.kind = "coin"
	var mi := MeshInstance3D.new()
	mi.mesh = _star_mesh
	var sm := ShaderMaterial.new()
	sm.shader = _spin_shader
	sm.set_shader_parameter("col", Color("ffc61a"))
	mi.material_override = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3.ONE * 1.35
	e.add_child(mi)
	return e


# =========================================================== LEVEL
func _start_level(lv: int) -> void:
	level = lv
	score = 0
	add_score(0)
	for e in live:
		ent_pool.give(e)
	live.clear()
	var d0 := 0.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--kosu-dist="):
			d0 = float(a.substr(12))
	dist = d0
	dist0 = d0
	speed_setup()
	goal += d0
	_dist_prev = 0.0
	px = 0.0
	py = 0.0
	vy = 0.0
	grounded = true
	ramp_air = false
	on_ramp = null
	lane_from = 0.0
	lane_to = 0.0
	lane_t = 1.0
	hearts = 3
	hits = 0
	coins_got = 0
	coins_spawned = 0
	streak = 0
	tricks = 0
	invuln = 0.0
	stumble = 0.0
	shield_t = 0.0
	magnet_t = 0.0
	shake = 0.0
	t_run = 0.0
	ending = -1.0
	trick_spin = -1.0
	next_s = dist + 34.0
	next_power_s = dist + 150.0
	last_pattern = ""
	_cam_x = 0.0
	for i in chunks.size():
		var c := chunks[i]
		c.set_meta("s", dist + (i - 1.5) * CHUNK_LEN)
		_recycle_chunk_content(c, i)
	hud3.set_hearts(3, 3)
	hud3.power_icon = ""
	hud3.progress = 0.0
	set_hud_text(["Yan şeride geç!", "Zıpla!", "Eğil!"][mini(level, 3) - 1] if level <= 3 else "")
	if _has_arg_prefix("--kosu-demo"):
		debug_no_spawn = true
		_demo()
	_spawn_ahead()
	_apply_visuals()
	player.visible = true
	_anim_name = ""
	_play(T["anim_idle"])


## Level parameters.
func speed_setup() -> void:
	# Level 1 is still gentle for a 4 year old, but no longer a slow walk (was 9 -> 19 m/s).
	base_speed = difficulty(11.5, 20.0)
	var secs := 62.0 + (level - 1) * 3.4
	goal = base_speed * secs * 0.94
	speed = base_speed * 0.85


func _recycle_chunk_content(c: Node3D, idx: int) -> void:
	for e: RunEntity in c.get_meta("scn"):
		scn_pool.give(e)
	(c.get_meta("scn") as Array).clear()
	_decorate_chunk(c, idx)


func place_scenery(chunk: Node3D, key: String, pos: Vector3, rot_y := 0.0, scl := 1.0) -> RunEntity:
	var e := scn_pool.take(key)
	if e.get_parent() != chunk:
		if e.get_parent() != null:
			e.get_parent().remove_child(e)
		chunk.add_child(e)
	e.position = pos
	e.rotation.y = rot_y
	e.scale = Vector3.ONE * scl
	(chunk.get_meta("scn") as Array).append(e)
	return e


# =========================================================== PATTERNS / SPAWN
func _spawn_ahead() -> void:
	if debug_no_spawn:
		return
	while next_s < dist + AHEAD and next_s < goal - 6.0:
		var pats := _allowed_patterns()
		var p: String = pats[rng.randi() % pats.size()]
		if p == last_pattern and pats.size() > 1:
			p = pats[rng.randi() % pats.size()]
		last_pattern = p
		var used := _run_pattern(p, next_s)
		var gap_t := difficulty(2.5, 1.25)
		next_s += used + gap_t * base_speed
		if level >= 3 and next_s > next_power_s:
			_spawn_power(next_s - 8.0)
			next_power_s = next_s + rng.randf_range(200.0, 320.0)
	if goal - 3.0 > next_s - 100.0 and not _has_finish():
		_spawn_finish()


func _has_finish() -> bool:
	for e in live:
		if e.kind == "finish":
			return true
	return false


func _spawn_finish() -> void:
	var e := ent_pool.take("finish")
	e.kind = "finish"
	e.lane = 0
	e.s = goal
	live.append(e)
	_place(e)


func _pick_free_lane(avoid: Array) -> int:
	var opts: Array = []
	for l in [-1, 0, 1]:
		if not avoid.has(l):
			opts.append(l)
	return opts[rng.randi() % opts.size()]


func _run_pattern(p: String, s0: float) -> float:
	match p:
		"coins":
			return _pat_coins(s0)
		"block1":
			return _pat_block(s0, 1)
		"block2":
			return _pat_block(s0, 2)
		"low":
			return _pat_bar(s0, "low")
		"high":
			return _pat_bar(s0, "high")
		"combo":
			return _pat_combo(s0)
		"train":
			return _pat_train(s0)
		"ramp":
			return _pat_ramp(s0)
	return 10.0


func spawn_obstacle(kind: String, lane_i: int, s: float, icon := "") -> RunEntity:
	var vs: Array = T["variants"][kind]
	var e := ent_pool.take(vs[rng.randi() % vs.size()])
	e.lane = lane_i
	e.s = s
	e.base_y = 0.0
	if e.icon != null:
		e.icon.visible = icon != ""
		if icon != "":
			e.icon.texture = RunIcons.get_icon(icon)
	live.append(e)
	_place(e)
	return e


func spawn_coin(lane_i: int, s: float, y := 0.75) -> RunEntity:
	var vs: Array = T["variants"]["coin"]
	var e := ent_pool.take(vs[rng.randi() % vs.size()])
	e.lane = lane_i
	e.s = s
	e.base_y = y
	e.kind = "coin"
	coins_spawned += 1
	live.append(e)
	_place(e)
	return e


func _spawn_power(s: float) -> void:
	var key := "magnet" if rng.randf() < 0.5 else "shield"
	var e := ent_pool.take(key)
	e.kind = key
	e.lane = [-1, 0, 1][rng.randi() % 3]
	e.s = s
	e.base_y = 0.0
	live.append(e)
	_place(e)


func _coin_line(lane_i: int, s0: float, n: int, step := 1.8, y := 0.75) -> void:
	for i in n:
		spawn_coin(lane_i, s0 + i * step, y)


## Coins that follow the jump arc over a low obstacle (jump just before the obstacle).
func _coin_arc(lane_i: int, s_obs: float, n := 5) -> void:
	var arc_len := base_speed * 0.5
	for i in n:
		var u := float(i) / float(n - 1)
		spawn_coin(lane_i, s_obs - arc_len * 0.5 + arc_len * u, 0.7 + 1.0 * sin(PI * u))


func _dir_icon(lane_i: int, blocked: Array) -> String:
	if lane_i == -1 and not blocked.has(0):
		return "right"
	if lane_i == 1 and not blocked.has(0):
		return "left"
	if lane_i == 0:
		if not blocked.has(1) and not blocked.has(-1):
			return "right" if rng.randf() < 0.5 else "left"
		return "right" if not blocked.has(1) else "left"
	return "right" if lane_i < 0 else "left"


func _pat_coins(s0: float) -> float:
	var lane_i: int = [-1, 0, 1][rng.randi() % 3]
	if level >= 2 and rng.randf() < 0.5:
		# snake over two lanes
		var l2 := clampi(lane_i + (1 if lane_i <= 0 else -1), -1, 1)
		_coin_line(lane_i, s0, 4)
		_coin_line(l2, s0 + 4 * 1.8 + 2.0, 5)
		return 9 * 1.8 + 2.0
	_coin_line(lane_i, s0, 9)
	return 9 * 1.8


func _pat_block(s0: float, n: int) -> float:
	var blocked: Array = []
	var free_l: int = [-1, 0, 1][rng.randi() % 3]
	if n == 1:
		var b := _pick_free_lane([])
		blocked = [b]
		free_l = _pick_free_lane([b])
	else:
		for l in [-1, 0, 1]:
			if l != free_l:
				blocked.append(l)
	for l: int in blocked:
		spawn_obstacle("block", l, s0, _dir_icon(l, blocked))
	_coin_line(free_l, s0 - 5.0, 8, 1.6)
	return 6.0


func _pat_bar(s0: float, kind: String) -> float:
	var icon := "up" if kind == "low" else "down"
	var cnt := 1 if level <= 4 else (1 + rng.randi() % 3)
	var lanes: Array = []
	if cnt == 3:
		lanes = [-1, 0, 1]
	elif cnt == 2:
		var skip: int = [-1, 0, 1][rng.randi() % 3]
		for l in [-1, 0, 1]:
			if l != skip:
				lanes.append(l)
	else:
		lanes = [[-1, 0, 1][rng.randi() % 3]]
	for l: int in lanes:
		spawn_obstacle(kind, l, s0, icon)
		if kind == "low":
			_coin_arc(l, s0)
		else:
			_coin_line(l, s0 - 3.5, 5, 1.7, 0.55)
	return 5.0


func _pat_combo(s0: float) -> float:
	var r := rng.randf()
	if r < 0.4:
		# lane block + jump bar next to it
		var a: int = [-1, 0, 1][rng.randi() % 3]
		var b := _pick_free_lane([a])
		var c := _pick_free_lane([a, b])
		spawn_obstacle("block", a, s0, _dir_icon(a, [a]))
		spawn_obstacle("low", b, s0, "up")
		_coin_arc(b, s0)
		_coin_line(c, s0 - 4.0, 7, 1.6)
		return 6.0
	elif r < 0.75:
		# jump then duck in a row, full width
		for l in [-1, 0, 1]:
			spawn_obstacle("low", l, s0, "up")
			spawn_obstacle("high", l, s0 + base_speed * 1.3, "down")
		_coin_arc(0, s0)
		_coin_line(0, s0 + base_speed * 1.3 - 3.0, 4, 1.5, 0.55)
		return base_speed * 1.3 + 4.0
	else:
		# two lane switches
		var a: int = [-1, 1][rng.randi() % 2]
		spawn_obstacle("block", a, s0, _dir_icon(a, [a]))
		spawn_obstacle("block", 0, s0 + base_speed * 1.2, _dir_icon(0, [0]))
		_coin_line(-a, s0 - 3.0, 6, 1.6)
		_coin_line(-a, s0 + base_speed * 1.2 - 3.0, 6, 1.6)
		return base_speed * 1.2 + 4.0


func _pat_train(_s0: float) -> float:
	return 8.0


func _pat_ramp(_s0: float) -> float:
	return 8.0


func _place(e: RunEntity) -> void:
	e.position = Vector3(e.lane * LANE_W + e.off.x, e.base_y + e.off.y, dist - e.s + e.off.z)


# =========================================================== INPUT REACTIONS
func _on_lane_changed(l: int) -> void:
	lane_from = px
	lane_to = l * LANE_W
	lane_t = 0.0
	if running:
		_sfx("click", -8.0)


func _on_jumped() -> void:
	if not running or finished or ending >= 0.0:
		return
	if grounded:
		_do_jump()
	else:
		jump_buffer = 0.18


func _do_jump() -> void:
	vy = JUMP_V
	grounded = false
	ramp_air = false
	on_ramp = null
	_sfx("jump", -3.0)


# =========================================================== PER FRAME
func _game_process(delta: float) -> void:
	var dt := minf(delta, 0.04)
	t_run += dt
	_banner_cool = maxf(0.0, _banner_cool - dt)
	# --- speed
	var target := base_speed * clampf(0.85 + t_run / 6.0 * 0.15, 0.85, 1.0)
	if ending >= 0.0:
		target = 0.0
	elif stumble > 0.0:
		target *= 0.55
	speed = move_toward(speed, target, dt * (14.0 if target < speed else 4.0))
	# --- lateral
	if lane_t < 1.0:
		lane_t = minf(1.0, lane_t + dt / 0.18)
		var k := lane_t * lane_t * (3.0 - 2.0 * lane_t)
		px = lerpf(lane_from, lane_to, k)
	# --- vertical
	_update_vertical(dt)
	# --- world
	dist += speed * dt
	_update_chunks()
	_update_entities(dt)
	if ending < 0.0:
		_spawn_ahead()
	_collide(dt)
	# --- timers
	invuln = maxf(0.0, invuln - dt)
	stumble = maxf(0.0, stumble - dt)
	if shield_t > 0.0:
		shield_t -= dt
		hud3.power_frac = shield_t / 7.0
		if shield_t <= 0.0:
			_clear_power("shield")
	if magnet_t > 0.0:
		magnet_t -= dt
		hud3.power_frac = magnet_t / 9.0
		if magnet_t <= 0.0:
			_clear_power("magnet")
	shield_fx.visible = shield_t > 0.0 and (shield_t > 1.5 or int(shield_t * 8.0) % 2 == 0)
	magnet_fx.visible = magnet_t > 0.0
	if magnet_fx.visible:
		magnet_fx.rotation.y += dt * 4.0
		magnet_fx.scale = Vector3.ONE * (1.0 + 0.1 * sin(t_run * 8.0))
	hud3.progress = (dist - dist0) / (goal - dist0)
	_update_trick(dt)
	_update_player(dt)
	_update_cam(dt, false)
	_update_fx(dt)
	# --- end of level
	if ending < 0.0 and dist >= goal:
		ending = 0.0
		_sfx("star")
		_spark(Vector3(px, 1.5, 0))
		show_banner("Bitti! Harika!", 1.6)
	if ending >= 0.0:
		ending += dt
		if int(ending * 6.0) != int((ending - dt) * 6.0):
			_spark(Vector3(px + rng.randf_range(-2, 2), rng.randf_range(1.0, 3.0), rng.randf_range(-2, 1)),
					Color.from_hsv(rng.randf(), 0.6, 1.0))
		if ending > 2.0:
			level_complete(_star_rating())


func _star_rating() -> int:
	var ratio := float(coins_got) / maxf(1.0, float(coins_spawned))
	var st := 1
	if ratio >= 0.4:
		st += 1
	if ratio >= 0.65 and hits <= 3:
		st += 1
	return st


func _update_vertical(dt: float) -> void:
	# ramp ride (ramp low end is at +z, the end the player meets first)
	if on_ramp != null:
		var z := dist - on_ramp.s
		var u := clampf((z + on_ramp.hl) / (on_ramp.hl * 2.0), 0.0, 1.0)
		py = u * on_ramp.y1
		if u >= 1.0:
			vy = RAMP_V
			grounded = false
			ramp_air = true
			trick_hold = 0.0
			on_ramp = null
			_sfx("jump", -2.0)
			set_hud_text("Kollarını yukarı aç!")
		return
	if not grounded:
		vy -= (RAMP_G if ramp_air else JUMP_G) * dt
		py += vy * dt
		if py <= 0.0:
			py = 0.0
			vy = 0.0
			grounded = true
			if ramp_air:
				set_hud_text("")
				_spark(Vector3(px, 0.2, 0), Color(1, 1, 1))
			ramp_air = false
			trick_spin = -1.0
			if jump_buffer > 0.0:
				_do_jump()
	jump_buffer = maxf(0.0, jump_buffer - dt)


func _update_chunks() -> void:
	for c in chunks:
		c.position.z = dist - float(c.get_meta("s"))
	var first := chunks[0]
	if first.position.z > CHUNK_LEN * 1.5 + 6.0:
		chunks.pop_front()
		var last := chunks[chunks.size() - 1]
		first.set_meta("s", float(last.get_meta("s")) + CHUNK_LEN)
		first.position.z = dist - float(first.get_meta("s"))
		chunks.append(first)
		_recycle_chunk_content(first, int(float(first.get_meta("s")) / CHUNK_LEN))


func _update_entities(dt: float) -> void:
	var i := live.size() - 1
	var bob := sin(t_run * 5.0)
	while i >= 0:
		var e := live[i]
		if e.vel != 0.0:
			e.s -= e.vel * dt
		if e.pulled and not e.taken:
			e.off = e.off.lerp(Vector3(px - e.lane * LANE_W, py + 0.9 - e.base_y, 0), clampf(dt * 9.0, 0, 1))
			e.s = lerpf(e.s, dist, clampf(dt * 9.0, 0, 1))
		e.position = Vector3(e.lane * LANE_W + e.off.x, e.base_y + e.off.y, dist - e.s + e.off.z)
		if e.icon != null and e.icon.visible:
			e.icon.scale = Vector3.ONE * (1.0 + 0.12 * bob)
		if e.spin_node != null:
			e.spin_node.position.y = 1.3 + 0.18 * bob
		if e.spin:
			e.rotation.y = t_run * 2.6
		if e.position.z > 9.0 or e.taken:
			ent_pool.give(e)
			live[i] = live[live.size() - 1]
			live.pop_back()
		i -= 1


func _player_h() -> float:
	if crouching and grounded and on_ramp == null:
		return CROUCH_H
	return STAND_H if grounded else 1.15


func _collide(_dt: float) -> void:
	var ph := _player_h()
	for e in live:
		var z := e.position.z
		if absf(z) > e.hl + 12.0:
			continue
		match e.kind:
			"coin":
				if e.taken:
					continue
				if magnet_t > 0.0 and not e.pulled and z > -12.0 and z < 2.0 and absf(e.position.x - px) < 6.0:
					e.pulled = true
				if absf(z) < 0.9 and absf(e.position.x - px) < 0.95 and e.position.y > py - 0.4 and e.position.y < py + ph + 0.4:
					_collect(e)
			"magnet", "shield":
				if not e.taken and absf(z) < 1.0 and absf(e.position.x - px) < 1.1:
					e.taken = true
					_power(e.kind)
			"ramp":
				if on_ramp == null and grounded and not e.hit and absf(px - e.lane * LANE_W) < e.hw + 0.1 \
						and z + e.hl > 0.0 and z + e.hl < e.hl * 1.0:
					on_ramp = e
					e.hit = true
			"block", "train", "low", "high":
				if e.hit:
					continue
				if absf(z) > e.hl * 0.88 + 0.3:
					continue
				if absf(px - e.lane * LANE_W) > e.hw + 0.02:
					continue
				var ytop := py + ph
				var bad := false
				if e.kind == "high":
					bad = ytop > e.y0 + 0.08 and py < e.y1
				else:
					bad = py < e.y1 - 0.12
				if bad:
					_on_hit(e)


func _collect(e: RunEntity) -> void:
	e.taken = true
	coins_got += 1
	streak += 1
	add_score(10)
	_sfx("coin", -4.0, 0.12)
	_spark(e.global_position)
	coin_collected.emit()
	if _banner_cool <= 0.0:
		var msg := ""
		if streak == 10:
			msg = "Süper!"
		elif streak == 25:
			msg = "Harika!"
		elif streak == 50 or streak == 100:
			msg = "Muhteşem!"
		if msg != "":
			show_banner(msg, 0.9)
			_banner_cool = 1.2


func _on_hit(e: RunEntity) -> void:
	e.hit = true
	if shield_t > 0.0:
		_spark(e.global_position + Vector3(0, 1, 0), Color(1, 1, 0.5))
		return
	if invuln > 0.0:
		return
	hits += 1
	streak = 0
	invuln = 1.7
	stumble = 0.9
	shake = 0.55
	_sfx("bump")
	if level >= 3:
		hearts -= 1
		hud3.set_hearts(maxi(hearts, 0), 3)
		hit_taken.emit(hearts)
		if hearts <= 0:
			game_over()
			return
		show_banner("Dikkat!", 0.7)
	else:
		show_banner("Hoop!", 0.7)


func _power(kind: String) -> void:
	_sfx("star")
	_spark(Vector3(px, 1.2, 0), Color(0.8, 0.6, 1.0))
	if kind == "shield":
		shield_t = 7.0
		magnet_t = 0.0
		hud3.power_icon = "star"
		show_banner("Yıldız Kalkan!", 1.0)
	else:
		magnet_t = 9.0
		shield_t = 0.0
		hud3.power_icon = "magnet"
		show_banner("Mıknatıs!", 1.0)
	hud3.power_frac = 1.0


func _clear_power(_kind: String) -> void:
	if shield_t <= 0.0 and magnet_t <= 0.0:
		hud3.power_icon = ""


func arms_open() -> bool:
	if body == null or not body.tracked:
		return false
	var hl := body.joint(KJ.HAND_L)
	var hr := body.joint(KJ.HAND_R)
	var head := body.joint(KJ.HEAD)
	return hl.y > head.y and hr.y > head.y and absf(hl.x - hr.x) > HAND_APART * body.height


func _update_trick(dt: float) -> void:
	if trick_spin >= 0.0:
		trick_spin += dt
		return
	if not ramp_air or grounded:
		return
	if arms_open():
		trick_hold += dt
		if trick_hold > 0.12:
			tricks += 1
			trick_spin = 0.0
			coins_got += 4
			add_score(50)
			_sfx("star")
			_spark(Vector3(px, py + 1.0, 0), Color(0.4, 1, 0.7))
			show_banner("Şahane!", 1.0)
			set_hud_text("")
			trick_done.emit()
	else:
		trick_hold = 0.0


func _update_player(dt: float) -> void:
	player.position = Vector3(px, py, 0)
	var sy := 1.0
	if crouching and grounded and on_ramp == null:
		sy = T.get("crouch_squash", 1.0)
	var spin := 0.0
	if trick_spin >= 0.0:
		spin = clampf(trick_spin / 0.55, 0.0, 1.0) * TAU
	var lean := 0.0
	if lane_t < 1.0:
		lean = (lane_to - lane_from) / LANE_W * -0.28 * sin(lane_t * PI)
	var wob := 0.0
	if stumble > 0.0:
		wob = sin(stumble * 28.0) * 0.28 * minf(1.0, stumble / 0.3)
	pivot.rotation = Vector3(0, PI + spin * 1.0, lean + wob)
	pivot.scale = Vector3(1, sy, 1)
	player.visible = invuln <= 0.0 or int(invuln * 14.0) % 2 == 0
	# animation
	var want: String = T["anim_run"]
	if ending >= 0.0:
		want = T["anim_win"]
	elif not grounded:
		want = T["anim_jump"]
	elif crouching and on_ramp == null:
		want = T["anim_slide"]
	_play(want)
	if anim != null:
		anim.speed_scale = clampf(speed / 10.0, 0.7, 1.5) if want == T["anim_run"] else 1.0


func _play(n: String) -> void:
	if anim == null or n == _anim_name or not anim.has_animation(n):
		return
	_anim_name = n
	anim.play(n, 0.12)


func _update_cam(dt: float, snap: bool) -> void:
	var tx := px * 0.55
	_cam_x = tx if snap else lerpf(_cam_x, tx, clampf(dt * 7.0, 0.0, 1.0))
	var lift := clampf(py * 0.35, 0.0, 1.2)
	var off := Vector3.ZERO
	if shake > 0.0:
		shake = maxf(0.0, shake - dt * 1.6)
		off = Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), 0) * shake * 0.18
	var pos := Vector3(_cam_x, 3.3 + lift * 0.6, 5.5) + off
	cam.look_at_from_position(pos, Vector3(_cam_x * 0.6, 0.9 + lift, -9.0), Vector3.UP)


func _update_fx(dt: float) -> void:
	dust.emitting = grounded and running and speed > 3.0 and ending < 0.0
	dust.initial_velocity_min = 0.5
	dust.gravity = Vector3(0, -1.2, speed * 0.9)
	var vis := speed > base_speed * 0.8 and ending < 0.0
	for mi in lines:
		mi.visible = vis
		if vis:
			mi.position.z += speed * 2.4 * dt
			if mi.position.z > 8.0:
				_reset_line(mi, false)
			(mi.mesh as BoxMesh).size.z = speed * 0.28


func _apply_visuals() -> void:
	pass


# =========================================================== TEST / DEBUG API
## Screenshot helper (--kosu-demo): a fixed row of every obstacle type right in front of the player.
func _has_arg_prefix(p: String) -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(p):
			return true
	return false


func _demo() -> void:
	var k := 1.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--kosu-demo="):
			k = float(a.substr(12))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--kosu-only="):
			var what := a.substr(12)
			if what == "ramp":
				debug_spawn("ramp", 0, 16.0)
				_coin_line(0, dist + 24.0, 4, 1.6, 2.0)
			elif what == "train":
				var e := spawn_obstacle("train", 0, dist + 22.0, "right")
				spawn_obstacle("train", 1, dist + 22.0, "left")
				_spawn_power(dist + 14.0)
			elif what == "finish":
				goal = dist + 22.0
				_spawn_finish()
			return
	spawn_obstacle("block", -1, dist + 30.0 * k, "right")
	spawn_obstacle("low", 0, dist + 24.0 * k, "up")
	spawn_obstacle("high", 1, dist + 34.0 * k, "down")
	_coin_line(0, dist + 28.0 * k, 5)
	_coin_line(1, dist + 18.0 * k, 5)
	if T["variants"].has("train"):
		spawn_obstacle("train", -1, dist + 52.0 * k, "right")
	if T.get("ramps", false):
		debug_spawn("ramp", 0, 48.0 * k)
	_spawn_power(dist + 40.0 * k)


func debug_spawn(kind: String, lane_i: int, ahead: float) -> RunEntity:
	var e: RunEntity
	if kind == "coin":
		e = spawn_coin(lane_i, dist + ahead, 0.75)
	elif kind == "ramp":
		e = ent_pool.take("ramp")
		e.lane = lane_i
		e.s = dist + ahead
		live.append(e)
		_place(e)
	else:
		e = spawn_obstacle(kind, lane_i, dist + ahead, "")
	return e
