extends MotionGame
## Minik Kaleci – the child is the goalkeeper. Balls fly towards the goal; block them with
## the hands (and on easy levels the body). The TV is a mirror: gloves follow the child's hands.

const GlovesScript := preload("res://games/kaleci/gloves.gd")
const MA := "res://assets/kenney/mini-arena/"
const MC := "res://assets/kenney/mini-characters/"

const CAM_POS := Vector3(0.0, 4.6, 10.0)
const CAM_LOOK := Vector3(0.0, 0.7, -6.0)
const GOAL_HALF_W := 5.0
const GOAL_H := 3.0
const NET_DEPTH := 1.8
const BALL_R := 0.4
const KICK_LEAD := 0.34       # seconds between start of kick animation and ball launch
const KICKER_Z := -7.5
const POOL := 5

enum S { IDLE, WINDUP, FLY, NET, SAVED }

class Ball extends RefCounted:
	var node: Node3D
	var mesh: MeshInstance3D
	var marker: MeshInstance3D
	var blob: MeshInstance3D
	var state := S.IDLE
	var start := Vector3.ZERO
	var target := Vector3.ZERO
	var flight := 1.0
	var e := 0.0
	var delay := 0.0
	var arc := 1.0
	var curve := 0.0
	var golden := false
	var vel := Vector3.ZERO
	var timer := 0.0
	var spin := Vector3.ZERO
	var kicker := 0
	var pos := Vector3.ZERO

# --- public/test state -------------------------------------------------------------------
var saves := 0
var goals := 0
var auto_spawn := true
var target_saves := 10
var goals_allowed := -1
var streak := 0

var cam: Camera3D
var _balls: Array[Ball] = []
var _kickers: Array[Node3D] = []
var _kicker_anim: Array[AnimationPlayer] = []
var _gloves: Node2D
var _fx: CanvasLayer
var _particles: Array[CPUParticles2D] = []
var _part_i := 0
var _net_mat: ShaderMaterial
var _crowd_mat: ShaderMaterial
var _cheer_player: AudioStreamPlayer
var _spawn_cd := 1.0
var _queued: Array[Dictionary] = []
var _ending := 0.0
var _end_kind := ""
var _last_target := Vector2(-999, -999)
var _ball_mat: ShaderMaterial
var _gold_mat: ShaderMaterial
var _shots_fired := 0
var hit_hand_r := 150.0
var hit_body_r := 110.0
var body_counts := true


func _game_ready() -> void:
	_build_world()
	_build_overlay()
	_cheer_player = AudioStreamPlayer.new()
	_cheer_player.stream = _make_cheer()
	_cheer_player.volume_db = -9.0
	add_child(_cheer_player)


func _start_level(lv: int) -> void:
	saves = 0
	goals = 0
	streak = 0
	score = 0
	_score_label.text = "0"
	_shots_fired = 0
	_ending = 0.0
	_queued.clear()
	_last_target = Vector2(-999, -999)
	for b in _balls:
		_release(b)
	target_saves = int(10 + (lv - 1) * 1.3)
	if lv <= 2:
		goals_allowed = -1
	else:
		goals_allowed = maxi(3, int(round(difficulty(10.0, 4.0)))) + (3 if age < 6 else 0)
	_gloves.lives_total = goals_allowed
	_gloves.lives_left = goals_allowed
	body_counts = lv <= 3
	hit_hand_r = difficulty(150.0, 80.0)
	hit_body_r = difficulty(120.0, 60.0)
	_spawn_cd = 1.2
	# kickers: one in the middle, two from level 6
	if lv >= 6:
		_kickers[0].position.x = -3.6
		_kickers[1].position.x = 3.6
		_kickers[1].visible = true
	else:
		_kickers[0].position.x = -3.0
		_kickers[1].visible = false
	_update_hud()
	Audio.play_music("res://assets/audio/music/%s.ogg" % ("let_the_games_begin" if lv < 6 else "winning_the_race"))


func _update_hud() -> void:
	set_hud_text("Kurtarış %d / %d" % [saves, target_saves])


# --- per-frame ----------------------------------------------------------------------------
func _game_process(dt: float) -> void:
	for b in _balls:
		if b.state != S.IDLE:
			_update_ball(b, dt)
	var i := 0
	while i < _queued.size():
		_queued[i]["t"] = float(_queued[i]["t"]) - dt
		if float(_queued[i]["t"]) <= 0.0:
			var q: Dictionary = _queued[i]
			_queued.remove_at(i)
			fire_at(q["target"], q["flight"], q["kicker"], q["golden"])
		else:
			i += 1
	if _ending > 0.0:
		if _active_count() == 0 and _queued.is_empty():
			_ending -= dt
			if _ending <= 0.0:
				if _end_kind == "win":
					level_complete(_stars())
				else:
					game_over()
		return
	if auto_spawn:
		_spawn_cd -= dt
		if _spawn_cd <= 0.0:
			_next_shot()


func _active_count() -> int:
	var n := 0
	for b in _balls:
		if b.state != S.IDLE:
			n += 1
	return n


func _stars() -> int:
	var ratio := float(saves) / maxf(1.0, float(saves + goals))
	if ratio >= 0.8:
		return 3
	if ratio >= 0.6:
		return 2
	return 1


# --- shot generation ----------------------------------------------------------------------
func _goal_rect() -> Rect2:
	var tl := cam.unproject_position(Vector3(-GOAL_HALF_W * 0.88, GOAL_H - 0.45, 0.0))
	var br := cam.unproject_position(Vector3(GOAL_HALF_W * 0.88, 0.45, 0.0))
	return Rect2(tl, br - tl)


func _aim_rect() -> Rect2:
	var g := _goal_rect()
	var spread := difficulty(0.55, 1.0)
	var half_w := minf(g.size.x * 0.5, 600.0) * spread
	var c := g.get_center()
	var half_h := g.size.y * 0.5 * lerpf(0.6, 1.0, spread)
	return Rect2(c.x - half_w, c.y - half_h, half_w * 2.0, half_h * 2.0)


func _pick_target() -> Vector2:
	var rect := _aim_rect()
	var t := Vector2.ZERO
	var near_p := difficulty(0.92, 0.05)
	if randf() < near_p and body.tracked:
		var anchors: Array[Vector2] = [
			hand_screen(-1), hand_screen(1), body_screen(body.joint(KJ.SPINE_SHOULDER)),
			body_screen(body.joint(KJ.SPINE_MID)),
		]
		var a: Vector2 = anchors[randi() % anchors.size()]
		t = a + Vector2(randf_range(-110, 110), randf_range(-90, 90))
	elif randf() < difficulty(0.15, 0.6) and level >= 2:
		var cx := -1.0 if randf() < 0.5 else 1.0
		var cy := 0.0 if (randf() < 0.55 or level < 3) else 1.0
		t = Vector2(rect.get_center().x + cx * rect.size.x * randf_range(0.36, 0.5),
			rect.position.y + cy * rect.size.y * randf_range(0.8, 1.0) + (1.0 - cy) * rect.size.y * randf_range(0.0, 0.2))
	else:
		t = Vector2(randf_range(rect.position.x, rect.end.x), randf_range(rect.position.y, rect.end.y))
	t.x = clampf(t.x, rect.position.x, rect.end.x)
	t.y = clampf(t.y, rect.position.y, rect.end.y)
	if t.distance_to(_last_target) < 150.0:
		t.x = clampf(t.x + (260.0 if t.x < 960.0 else -260.0), rect.position.x, rect.end.x)
	_last_target = t
	return t


func _next_shot() -> void:
	_spawn_cd = difficulty(4.0, 2.3) * randf_range(0.9, 1.15)
	var fl := difficulty(2.1, 0.85) * randf_range(0.95, 1.05)
	var k := 0
	if level >= 6:
		k = randi() % 2
	var golden := level >= 8 and randf() < 0.15 and _shots_fired > 2
	fire_at(_pick_target(), fl, k, golden)
	if level >= 6 and not golden and randf() < difficulty(0.0, 0.5):
		_queued.append({"t": 0.6, "target": _pick_target(), "flight": fl, "kicker": 1 - k, "golden": false})
		_spawn_cd += 0.8


## Fires a ball whose arrival point on the goal plane projects to `screen_pos`.
func fire_at(screen_pos: Vector2, flight: float, kicker_i := 0, golden := false) -> void:
	var b := _free_ball()
	if b == null:
		return
	var origin := cam.project_ray_origin(screen_pos)
	var dir := cam.project_ray_normal(screen_pos)
	var tt := -origin.z / dir.z
	b.target = origin + dir * tt
	b.target.z = 0.0
	b.kicker = clampi(kicker_i, 0, 1)
	var kn := _kickers[b.kicker]
	b.start = Vector3(kn.position.x + 0.3, BALL_R, KICKER_Z + 1.3)
	b.flight = flight
	b.e = 0.0
	b.delay = KICK_LEAD
	b.golden = golden
	b.arc = lerpf(0.25, 1.6, clampf((b.target.y - 0.5) / 2.0, 0.0, 1.0)) if randf() < 0.7 else randf_range(0.2, 1.3)
	b.curve = 0.0
	if level >= 4 and randf() < difficulty(0.0, 0.75):
		b.curve = randf_range(1.0, 2.4) * (-1.0 if randf() < 0.5 else 1.0)
	b.spin = Vector3(randf_range(-8, 8), randf_range(-3, 3), randf_range(8, 14))
	b.state = S.WINDUP
	b.node.visible = true
	b.node.position = b.start
	b.mesh.material_override = _gold_mat if golden else _ball_mat
	b.marker.visible = true
	b.marker.position = b.target + Vector3(0, 0, 0.05)
	var sz := 1.5 if not golden else 1.8
	(b.marker.mesh as QuadMesh).size = Vector2(sz, sz)
	var mm := b.marker.material_override as ShaderMaterial
	mm.set_shader_parameter("progress", 0.0)
	mm.set_shader_parameter("col", Color("ffe14a") if not golden else Color("fff7a0"))
	b.blob.visible = true
	_shots_fired += 1
	_play_kick(kn_index(b), true)


func kn_index(b: Ball) -> int:
	return b.kicker


func _free_ball() -> Ball:
	for b in _balls:
		if b.state == S.IDLE:
			return b
	return null


func _play_kick(i: int, kick: bool) -> void:
	var ap := _kicker_anim[i]
	if ap == null:
		return
	ap.play("attack-kick-right" if kick else "idle")


# --- ball update ---------------------------------------------------------------------------
func _ball_pos_at(b: Ball, u: float) -> Vector3:
	var p := b.start.lerp(b.target, u)
	p.y = lerpf(b.start.y, b.target.y, u) + 4.0 * b.arc * u * (1.0 - u)
	p.x += b.curve * sin(PI * u) * (1.0 - u * 0.0)
	return p


func _update_ball(b: Ball, dt: float) -> void:
	match b.state:
		S.WINDUP:
			b.delay -= dt
			b.node.position = b.start
			if b.delay <= 0.0:
				b.state = S.FLY
				Audio.play_sfx("res://assets/kenney/audio/impact-sounds/impactSoft_heavy_001.ogg", -4.0)
		S.FLY:
			b.e += dt
			var u := b.e / b.flight
			b.pos = _ball_pos_at(b, minf(u, 1.0))
			b.node.position = b.pos
			b.mesh.rotate_object_local(Vector3.RIGHT, b.spin.x * dt)
			b.mesh.rotate_object_local(Vector3.FORWARD, b.spin.z * dt)
			(b.marker.material_override as ShaderMaterial).set_shader_parameter("progress", clampf(u, 0.0, 1.0))
			var sc := 1.0 + 0.0 * u
			b.node.scale = Vector3.ONE * sc
			if u >= 0.86:
				var hit := _check_hit(b)
				if hit.x > -9000.0:
					_on_save(b, hit)
					return
			if u >= 1.0:
				_on_goal(b)
		S.NET:
			b.timer -= dt
			b.vel *= maxf(0.0, 1.0 - 2.2 * dt)
			b.pos += b.vel * dt
			b.pos.z = minf(b.pos.z, NET_DEPTH - BALL_R)
			b.pos.y = maxf(BALL_R, b.pos.y - 3.0 * dt)
			b.node.position = b.pos
			b.blob.position = Vector3(b.pos.x, 0.03, b.pos.z)
			if b.timer <= 0.0:
				_release(b)
		S.SAVED:
			b.timer -= dt
			b.vel.y -= 12.0 * dt
			b.pos += b.vel * dt
			if b.pos.y < BALL_R:
				b.pos.y = BALL_R
				b.vel.y = absf(b.vel.y) * 0.45
			b.node.position = b.pos
			b.mesh.rotate_object_local(Vector3.RIGHT, b.spin.x * dt)
			b.node.scale = Vector3.ONE * clampf(b.timer / 0.3, 0.0, 1.0)
			if b.timer <= 0.0:
				_release(b)
	if b.state != S.IDLE and b.state != S.NET:
		b.blob.position = Vector3(b.node.position.x, 0.03, b.node.position.z)
	if b.state == S.FLY or b.state == S.WINDUP:
		var hh := clampf(1.0 - (b.node.position.y - BALL_R) * 0.25, 0.4, 1.0)
		b.blob.scale = Vector3.ONE * hh


func _ball_screen(b: Ball) -> Vector2:
	return cam.unproject_position(b.pos)


func _ball_radius_px(b: Ball) -> float:
	var p0 := cam.unproject_position(b.pos)
	var right := cam.global_transform.basis.x
	return p0.distance_to(cam.unproject_position(b.pos + right * BALL_R))


## Returns the screen position of the contact point, or Vector2(-9999,-9999) if no contact.
func _check_hit(b: Ball) -> Vector2:
	var sp := _ball_screen(b)
	var br := _ball_radius_px(b)
	if body.tracked:
		for side in [-1, 1]:
			var hs := hand_screen(side)
			if hs.distance_to(sp) < br + hit_hand_r:
				return hs
		if body_counts:
			for j in [KJ.HEAD, KJ.SPINE_SHOULDER, KJ.SPINE_MID, KJ.SPINE_BASE]:
				var bs := body_screen(body.joint(j))
				if bs.distance_to(sp) < br + hit_body_r:
					return bs
	return Vector2(-9999, -9999)


func _on_save(b: Ball, contact: Vector2) -> void:
	var sp := _ball_screen(b)
	b.state = S.SAVED
	b.timer = 0.9
	b.marker.visible = false
	var away := (sp - contact)
	var dx := clampf(away.x / 120.0, -1.0, 1.0)
	b.vel = Vector3(dx * 4.5 + randf_range(-1.5, 1.5), randf_range(4.0, 6.5), -randf_range(7.0, 11.0))
	saves += 1
	streak += 1
	var pts := 40 if b.golden else (10 + mini(streak, 10))
	add_score(pts)
	_update_hud()
	_gloves.pulse(sp, Color("fff2a0") if not b.golden else Color("ffd23c"))
	_burst(sp, b.golden)
	_float_text("Kurtardın!" if not b.golden else "Altın top! +40", sp + Vector2(0, -90), UIStyle.YELLOW if not b.golden else Color("ffd23c"), 96)
	Audio.play_sfx("res://assets/kenney/audio/impact-sounds/impactPunch_medium_001.ogg", -2.0)
	Audio.play_sfx("coin", -4.0)
	if streak % 3 == 0 or b.golden:
		_cheer()
	var tw := create_tween()
	tw.tween_property(_crowd_mat, "shader_parameter/cheer", 1.0, 0.1)
	tw.tween_property(_crowd_mat, "shader_parameter/cheer", 0.0, 0.9)
	_kicker_react(b.kicker, false)
	_check_end()


func _on_goal(b: Ball) -> void:
	b.state = S.NET
	b.timer = 1.0
	b.marker.visible = false
	b.vel = (b.target - b.start).normalized() * 3.5
	b.pos = b.target
	if not b.golden:
		goals += 1
		streak = 0
		if goals_allowed >= 0:
			_gloves.lives_left = maxi(0, goals_allowed - goals)
		_float_text("Olsun!", _ball_screen(b) + Vector2(0, -80), Color("bfe6ff"), 80)
	else:
		_float_text("Olsun!", _ball_screen(b) + Vector2(0, -80), Color("fff2a0"), 80)
	Audio.play_sfx("bump", -2.0)
	var tw := create_tween()
	tw.tween_property(_net_mat, "shader_parameter/shake", 0.35, 0.05)
	tw.tween_property(_net_mat, "shader_parameter/shake", 0.0, 0.8).set_trans(Tween.TRANS_SINE)
	_kicker_react(b.kicker, true)
	_check_end()


func _check_end() -> void:
	if _ending > 0.0:
		return
	if saves >= target_saves:
		_ending = 0.9
		_end_kind = "win"
		_cheer()
		show_banner("Harika!", 1.6)
	elif goals_allowed >= 0 and goals > goals_allowed:
		_ending = 0.9
		_end_kind = "lose"


func _kicker_react(i: int, scored: bool) -> void:
	var ap := _kicker_anim[i]
	if ap == null:
		return
	ap.play("emote-yes" if scored else "emote-no")


func _release(b: Ball) -> void:
	b.state = S.IDLE
	b.node.visible = false
	b.marker.visible = false
	b.blob.visible = false
	b.node.scale = Vector3.ONE


# --- effects -------------------------------------------------------------------------------
func _float_text(text: String, pos: Vector2, color: Color, size: int) -> void:
	var l := UIStyle.label(text, size, color, 16)
	l.size = Vector2(900, 160)
	l.position = pos - Vector2(450, 80)
	l.pivot_offset = Vector2(450, 80)
	l.scale = Vector2.ONE * 0.5
	_fx.add_child(l)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(l, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "position:y", l.position.y - 110.0, 1.1)
	tw.tween_property(l, "modulate:a", 0.0, 0.35).set_delay(0.8)
	tw.chain().tween_callback(l.queue_free)


func _burst(pos: Vector2, golden: bool) -> void:
	var p := _particles[_part_i]
	_part_i = (_part_i + 1) % _particles.size()
	p.position = pos
	p.color = Color("ffd23c") if golden else Color.WHITE
	p.emitting = false
	p.restart()
	p.emitting = true


func _cheer() -> void:
	_cheer_player.play()


func _make_cheer() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 1.5)
	var data := PackedByteArray()
	data.resize(n * 2)
	var lp := 0.0
	var lp2 := 0.0
	var slow := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in n:
		var t := float(i) / float(n)
		var env := pow(sin(PI * pow(t, 0.55)), 1.5)
		var x := rng.randf() * 2.0 - 1.0
		lp += (x - lp) * 0.28
		lp2 += (lp - lp2) * 0.4
		slow += (lp2 - slow) * 0.03
		var v := (lp2 - slow) * env * 1.6
		v += sin(float(i) / rate * TAU * (330.0 + 60.0 * sin(t * 9.0))) * 0.05 * env
		var s := clampi(int(v * 20000.0), -32000, 32000)
		data.encode_s16(i * 2, s)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w


# --- world ---------------------------------------------------------------------------------
func _mat(color: Color, rough := 0.8, emit := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emit
	return m


func _shader_mat(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	return m


func _add_mesh(parent: Node, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot
	parent.add_child(mi)
	return mi


func _build_world() -> void:
	var world := Node3D.new()
	world.name = "World"
	add_child(world)
	# environment
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color("3d9be8")
	psm.sky_horizon_color = Color("bfe6ff")
	psm.ground_horizon_color = Color("bfe6ff")
	psm.ground_bottom_color = Color("7fb86a")
	psm.sun_angle_max = 25.0
	sky.sky_material = psm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 6.0
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, 28, 0)
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 24.0
	sun.shadow_blur = 1.5
	world.add_child(sun)
	cam = Camera3D.new()
	cam.fov = 58.0
	cam.far = 160.0
	world.add_child(cam)
	cam.look_at_from_position(CAM_POS, CAM_LOOK)
	cam.current = true
	# pitch
	var pitch := PlaneMesh.new()
	pitch.size = Vector2(110, 120)
	_add_mesh(world, pitch, _shader_mat("res://games/kaleci/grass.gdshader"), Vector3(0, 0, -30))
	_build_goal(world)
	_build_stadium(world)
	_build_balls(world)
	_build_kickers(world)


func _build_goal(world: Node3D) -> void:
	var white := _mat(Color("f5f5f5"), 0.4, 0.15)
	var post := CylinderMesh.new()
	post.top_radius = 0.11
	post.bottom_radius = 0.11
	post.height = GOAL_H
	post.radial_segments = 10
	post.rings = 1
	for sx in [-1.0, 1.0]:
		_add_mesh(world, post, white, Vector3(sx * GOAL_HALF_W, GOAL_H * 0.5, 0))
		# back posts
		_add_mesh(world, post, white, Vector3(sx * GOAL_HALF_W, GOAL_H * 0.5, NET_DEPTH))
	var bar := CylinderMesh.new()
	bar.top_radius = 0.11
	bar.bottom_radius = 0.11
	bar.height = GOAL_HALF_W * 2.0 + 0.22
	bar.radial_segments = 10
	bar.rings = 1
	_add_mesh(world, bar, white, Vector3(0, GOAL_H, 0), Vector3(0, 0, 90))
	_add_mesh(world, bar, white, Vector3(0, GOAL_H, NET_DEPTH), Vector3(0, 0, 90))
	var side_bar := CylinderMesh.new()
	side_bar.top_radius = 0.08
	side_bar.bottom_radius = 0.08
	side_bar.height = NET_DEPTH
	side_bar.radial_segments = 8
	side_bar.rings = 1
	for sx in [-1.0, 1.0]:
		_add_mesh(world, side_bar, white, Vector3(sx * GOAL_HALF_W, GOAL_H, NET_DEPTH * 0.5), Vector3(90, 0, 0))
	# nets
	_net_mat = _shader_mat("res://games/kaleci/net.gdshader")
	_net_mat.set_shader_parameter("cells", Vector2(30, 10))
	_net_mat.set_shader_parameter("shake", 0.0)
	_net_mat.render_priority = 2
	var back := PlaneMesh.new()
	back.size = Vector2(GOAL_HALF_W * 2.0, GOAL_H)
	back.orientation = PlaneMesh.FACE_Z
	back.subdivide_width = 16
	back.subdivide_depth = 8
	_add_mesh(world, back, _net_mat, Vector3(0, GOAL_H * 0.5, NET_DEPTH))
	var other := _shader_mat("res://games/kaleci/net.gdshader")
	other.set_shader_parameter("cells", Vector2(20, 8))
	other.render_priority = 2
	var top := PlaneMesh.new()
	top.size = Vector2(GOAL_HALF_W * 2.0, NET_DEPTH)
	_add_mesh(world, top, other, Vector3(0, GOAL_H, NET_DEPTH * 0.5))
	var side := PlaneMesh.new()
	side.size = Vector2(GOAL_H, NET_DEPTH)
	side.orientation = PlaneMesh.FACE_X
	for sx in [-1.0, 1.0]:
		_add_mesh(world, side, other, Vector3(sx * GOAL_HALF_W, GOAL_H * 0.5, NET_DEPTH * 0.5), Vector3(0, 90, 0))


func _build_stadium(world: Node3D) -> void:
	# ad boards
	var texts := ["MİNİK KALECİ", "GOL!", "HAREKET", "OYUNLARI", "SÜPER!", "HARİKA!"]
	var cols := [Color("ff5d8f"), Color("3fa9f5"), Color("ffc93c"), Color("9b5de5"), Color("ff8a3d"), Color("3ddc84")]
	var board := BoxMesh.new()
	board.size = Vector3(6.0, 1.3, 0.25)
	for i in 14:
		var x := -39.0 + i * 6.0
		var c: Color = cols[i % cols.size()]
		_add_mesh(world, board, _mat(c, 0.6), Vector3(x, 0.65, -24.0))
		var l := Label3D.new()
		l.text = texts[i % texts.size()]
		l.font = UIStyle.bold_font()
		l.font_size = 120
		l.pixel_size = 0.0075
		l.outline_size = 10
		l.outline_modulate = Color("23214f")
		l.position = Vector3(x, 0.65, -23.85)
		l.shaded = false
		world.add_child(l)
	# stands + crowd
	var tier := BoxMesh.new()
	tier.size = Vector3(90, 1.0, 1.9)
	var stand_mat := _mat(Color("8a8fb8"), 0.9)
	var rows := 9
	for r in rows:
		_add_mesh(world, tier, stand_mat, Vector3(0, 0.5 + r * 1.0 + 0.5, -27.0 - r * 1.9))
	_add_mesh(world, BoxMesh.new(), _mat(Color("7f9fd8")), Vector3(0, 9.0, -46.0)).scale = Vector3(120, 20, 1)
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.2
	head_mesh.height = 0.4
	head_mesh.radial_segments = 8
	head_mesh.rings = 4
	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(0.5, 0.6, 0.35)
	_crowd_mat = _shader_mat("res://games/kaleci/crowd.gdshader")
	_crowd_mat.set_shader_parameter("cheer", 0.0)
	var per_row := 56
	var total := rows * per_row
	var mm_head := MultiMesh.new()
	mm_head.transform_format = MultiMesh.TRANSFORM_3D
	mm_head.use_colors = true
	mm_head.mesh = head_mesh
	mm_head.instance_count = total
	var mm_body := MultiMesh.new()
	mm_body.transform_format = MultiMesh.TRANSFORM_3D
	mm_body.use_colors = true
	mm_body.mesh = body_mesh
	mm_body.instance_count = total
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var skins := [Color("ffd3a8"), Color("e8b48a"), Color("a9714b"), Color("6b4430"), Color("ffe0c2")]
	var shirts := [Color("ff5d8f"), Color("ffc93c"), Color("3fa9f5"), Color("ffffff"), Color("ff4d4d"), Color("9b5de5"), Color("3ddc84"), Color("ff8a3d")]
	var idx := 0
	for r in rows:
		for i in per_row:
			var x := -39.0 + (float(i) + rng.randf_range(-0.2, 0.2)) * (78.0 / per_row) + (0.5 if r % 2 == 1 else 0.0)
			var y := 1.0 + r * 1.0
			var z := -27.0 - r * 1.9 + rng.randf_range(-0.3, 0.3)
			mm_body.set_instance_transform(idx, Transform3D(Basis(), Vector3(x, y + 0.5, z)))
			mm_body.set_instance_color(idx, shirts[rng.randi() % shirts.size()])
			mm_head.set_instance_transform(idx, Transform3D(Basis(), Vector3(x, y + 1.05, z)))
			mm_head.set_instance_color(idx, skins[rng.randi() % skins.size()])
			idx += 1
	for mm in [mm_head, mm_body]:
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _crowd_mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(mmi)
	# trees and flags
	for p in [Vector3(-17, 0, -6), Vector3(17, 0, -6), Vector3(-22, 0, -16), Vector3(22, 0, -16), Vector3(-13, 0, -19), Vector3(14, 0, -20)]:
		var tree := _load_glb(MA + "tree.glb")
		if tree:
			tree.position = p
			tree.scale = Vector3.ONE * 3.5
			world.add_child(tree)
	var flag_mesh := PlaneMesh.new()
	flag_mesh.size = Vector2(1.6, 1.0)
	flag_mesh.orientation = PlaneMesh.FACE_Z
	flag_mesh.subdivide_width = 8
	var pole := CylinderMesh.new()
	pole.top_radius = 0.04
	pole.bottom_radius = 0.05
	pole.height = 2.6
	pole.radial_segments = 6
	pole.rings = 1
	for fx in [[-6.2, 0.4, Color("ff5d8f")], [6.2, 0.4, Color("3fa9f5")], [-10.0, -24.0, Color("ffc93c")], [10.0, -24.0, Color("3ddc84")]]:
		_add_mesh(world, pole, _mat(Color("f0f0f0")), Vector3(fx[0], 1.3, fx[1]))
		var fm := _shader_mat("res://games/kaleci/flagwave.gdshader")
		fm.set_shader_parameter("col", fx[2])
		_add_mesh(world, flag_mesh, fm, Vector3(float(fx[0]) + 0.8, 2.1, fx[1]))


func _load_glb(path: String) -> Node3D:
	var ps := load(path) as PackedScene
	if ps == null:
		return null
	return ps.instantiate() as Node3D


func _build_balls(world: Node3D) -> void:
	_ball_mat = _shader_mat("res://games/kaleci/ball.gdshader")
	_gold_mat = _shader_mat("res://games/kaleci/ball.gdshader")
	_gold_mat.set_shader_parameter("base_color", Color("ffd23c"))
	_gold_mat.set_shader_parameter("spot_color", Color("ff9d1c"))
	_gold_mat.set_shader_parameter("golden", 1.0)
	var sphere := SphereMesh.new()
	sphere.radius = BALL_R
	sphere.height = BALL_R * 2.0
	sphere.radial_segments = 20
	sphere.rings = 10
	var blob_mesh := PlaneMesh.new()
	blob_mesh.size = Vector2(0.9, 0.9)
	var blob_mat := StandardMaterial3D.new()
	blob_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blob_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blob_mat.albedo_color = Color(0, 0, 0, 0.28)
	var qm := QuadMesh.new()
	for i in POOL:
		var b := Ball.new()
		b.node = Node3D.new()
		b.node.visible = false
		world.add_child(b.node)
		b.mesh = MeshInstance3D.new()
		b.mesh.mesh = sphere
		b.node.add_child(b.mesh)
		b.marker = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(1.5, 1.5)
		b.marker.mesh = q
		var mm := _shader_mat("res://games/kaleci/marker.gdshader")
		mm.render_priority = 5
		b.marker.material_override = mm
		b.marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.marker.visible = false
		world.add_child(b.marker)
		b.blob = MeshInstance3D.new()
		b.blob.mesh = blob_mesh
		b.blob.material_override = blob_mat
		b.blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.blob.visible = false
		world.add_child(b.blob)
		_balls.append(b)
	qm = null


func _build_kickers(world: Node3D) -> void:
	var files := [MC + "character-male-b.glb", MC + "character-female-d.glb"]
	for i in 2:
		var k := _load_glb(files[i])
		var holder := Node3D.new()
		holder.position = Vector3(0, 0, KICKER_Z)
		world.add_child(holder)
		var ap: AnimationPlayer = null
		if k:
			k.scale = Vector3.ONE * 6.0
			holder.add_child(k)
			ap = k.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap:
			ap.animation_finished.connect(func(n: StringName) -> void:
				if n != &"idle":
					ap.play("idle"))
			ap.play("idle")
			var idle := ap.get_animation("idle")
			if idle:
				idle.loop_mode = Animation.LOOP_LINEAR
		_kickers.append(holder)
		_kicker_anim.append(ap)


func _build_overlay() -> void:
	var gl := CanvasLayer.new()
	gl.layer = 5
	add_child(gl)
	_gloves = Node2D.new()
	_gloves.set_script(GlovesScript)
	_gloves.game = self
	gl.add_child(_gloves)
	_fx = CanvasLayer.new()
	_fx.layer = 6
	add_child(_fx)
	var tex := load("res://assets/kenney/particles/star_06.png") as Texture2D
	for i in 6:
		var p := CPUParticles2D.new()
		p.texture = tex
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 1.0
		p.amount = 22
		p.lifetime = 0.8
		p.direction = Vector2(0, -1)
		p.spread = 180.0
		p.initial_velocity_min = 260.0
		p.initial_velocity_max = 620.0
		p.gravity = Vector2(0, 500)
		p.scale_amount_min = 0.25
		p.scale_amount_max = 0.55
		p.angular_velocity_min = -300.0
		p.angular_velocity_max = 300.0
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 0.9, 0.3, 0))
		p.color_ramp = g
		_fx.add_child(p)
		_particles.append(p)
