extends MotionGame
## Şekil Duvarı – colourful jelly walls slide towards the player; each has a cut-out in the shape of
## a body pose. Strike the pose before the wall arrives and the cartoon figure passes through.

const Z_START := -17.0
const Z_IMPACT := 0.3
const FIGURE_Z := 0.45
const LANE_X := 2.3
const WALL_COLORS: Array[Color] = [Color("9b5de5"), Color("ff5d8f"), Color("3fa9f5"), Color("ff8a3d"),
	Color("2fc98a"), Color("f2b705")]
const COUNTS := [4, 5, 6, 8, 9, 10, 11, 12, 13, 14]
const PRAISE := ["Süper!", "Harika!", "Bravo!", "Muhteşem!", "Çok güzel!"]
const OOPS := ["Olsun!", "Bir daha!", "Önemli değil!"]

var _cam: Camera3D
var _figure: SekilFigure
var _fig_root: Node3D
var _ground_mat: ShaderMaterial
var _decor: MultiMeshInstance3D
var _decor_pos: Array[Vector3] = []
var _decor_spin := PackedFloat32Array()
var _walls: Array[SekilWall] = []
var _plan: Array[Dictionary] = []
var _active: Array[SekilWall] = []
var _clock := 0.0
var _speed := 3.0
var _zone := 5.0
var _need := 0.4
var _tol := 0.0
var _use_lanes := false
var _matcher := SekilPoses.Matcher.new()
var _front: SekilWall = null
var _done := 0
var _hits := 0
var _total := 0
var _streak := 0
var _end_timer := -1.0
var _bump := 0.0
var _fig_x := 0.0
var _card: SekilPoseCard
var _next_card: SekilPoseCard
var _card_name: Label
var _feedback: Label
var _lane_label: Label
var _dots: HBoxContainer
var _confetti: Array[CPUParticles3D] = []
var _confetti_i := 0
var _scroll := 0.0
var _t := 0.0
## Test hooks
var current_target := {}
var result := {}


func _game_ready() -> void:
	_build_world()
	_build_ui()
	Audio.play_music("res://assets/audio/music/flowerbed_fields.ogg")


func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color("6f4fd8")
	psm.sky_horizon_color = Color("ffb3d1")
	psm.ground_horizon_color = Color("ffb3d1")
	psm.ground_bottom_color = Color("f9a1c6")
	psm.sky_curve = 0.35
	sky.sky_material = psm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("ffe9f5")
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -25, 0)
	sun.light_energy = 0.9
	sun.shadow_enabled = false
	add_child(sun)
	_cam = Camera3D.new()
	_cam.fov = 52.0
	_cam.position = Vector3(0, 2.15, 6.6)
	add_child(_cam)
	_cam.look_at(Vector3(0, 1.45, 0), Vector3.UP)
	_cam.current = true
	# ground
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 80)
	var gi := MeshInstance3D.new()
	gi.mesh = pm
	gi.position = Vector3(0, 0, -30)
	_ground_mat = ShaderMaterial.new()
	_ground_mat.shader = preload("res://games/sekil_duvari/ground.gdshader")
	gi.material_override = _ground_mat
	gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(gi)
	# floating candy decor
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 14
	sm.rings = 7
	mm.mesh = sm
	var count := 36
	mm.instance_count = count
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_decor_spin.resize(count)
	for i in count:
		var side := -1.0 if i % 2 == 0 else 1.0
		_decor_pos.append(Vector3(side * rng.randf_range(6.5, 14.0), rng.randf_range(0.4, 4.5), rng.randf_range(-30.0, 2.0)))
		_decor_spin[i] = rng.randf_range(0.5, 1.4)
		mm.set_instance_color(i, WALL_COLORS[i % WALL_COLORS.size()].lightened(0.1))
	_decor = MultiMeshInstance3D.new()
	_decor.multimesh = mm
	var dm := StandardMaterial3D.new()
	dm.vertex_color_use_as_albedo = true
	dm.roughness = 0.35
	dm.rim_enabled = true
	_decor.material_override = dm
	_decor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_decor)
	# figure
	_fig_root = Node3D.new()
	_fig_root.position = Vector3(0, 0, FIGURE_Z)
	add_child(_fig_root)
	_figure = SekilFigure.new()
	_fig_root.add_child(_figure)
	# walls (pool)
	for i in 4:
		var w := SekilWall.new()
		add_child(w)
		_walls.append(w)
	# confetti
	for i in 3:
		var p := CPUParticles3D.new()
		p.emitting = false
		p.one_shot = true
		p.amount = 70
		p.lifetime = 1.4
		p.explosiveness = 0.95
		p.direction = Vector3(0, 1, 0.3)
		p.spread = 70.0
		p.initial_velocity_min = 3.0
		p.initial_velocity_max = 7.0
		p.gravity = Vector3(0, -7, 0)
		p.scale_amount_min = 0.5
		p.scale_amount_max = 1.2
		var qm := QuadMesh.new()
		qm.size = Vector2(0.1, 0.1)
		var cm := StandardMaterial3D.new()
		cm.vertex_color_use_as_albedo = true
		cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cm.cull_mode = BaseMaterial3D.CULL_DISABLED
		qm.material = cm
		p.mesh = qm
		var grad := Gradient.new()
		grad.colors = PackedColorArray([UIStyle.YELLOW, UIStyle.PINK, UIStyle.BLUE, UIStyle.GREEN, UIStyle.ORANGE])
		grad.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
		p.color_initial_ramp = grad
		p.position = Vector3(0, 1.4, FIGURE_Z + 0.5)
		add_child(p)
		_confetti.append(p)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	_card = SekilPoseCard.new()
	_card.position = Vector2(50, 160)
	_card.size = Vector2(330, 420)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_card)
	_card_name = UIStyle.label("", 46, UIStyle.YELLOW, 14)
	_card_name.position = Vector2(20, 640)
	_card_name.size = Vector2(390, 120)
	_card_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_card_name)
	_next_card = SekilPoseCard.new()
	_next_card.position = Vector2(420, 340)
	_next_card.size = Vector2(150, 190)
	_next_card.modulate = Color(1, 1, 1, 0.9)
	_next_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_next_card.visible = false
	root.add_child(_next_card)
	_feedback = UIStyle.label("", 150, UIStyle.YELLOW, 22)
	_feedback.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_feedback.position = Vector2(-600, 150)
	_feedback.size = Vector2(1200, 220)
	_feedback.pivot_offset = Vector2(600, 110)
	_feedback.modulate.a = 0.0
	root.add_child(_feedback)
	_lane_label = UIStyle.label("", 56, UIStyle.ORANGE, 14)
	_lane_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_lane_label.position = Vector2(-500, -110)
	_lane_label.size = Vector2(1000, 90)
	root.add_child(_lane_label)
	_dots = HBoxContainer.new()
	_dots.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_dots.add_theme_constant_override("separation", 10)
	_dots.alignment = BoxContainer.ALIGNMENT_CENTER
	_dots.position = Vector2(-300, -48)
	_dots.size = Vector2(600, 30)
	root.add_child(_dots)


## --------------------------------------------------------------------------------------------
## Level setup
## --------------------------------------------------------------------------------------------

func _pose_pool() -> Array[String]:
	var pool: Array[String] = []
	var defs := SekilPoses.defs()
	for id in SekilPoses.IDS:
		var lv: int = defs[id]["level"]
		if lv <= level:
			pool.append(id)
			if lv == level and level > 1:
				pool.append(id)
				pool.append(id)  # newest poses come up more often
	return pool


func _start_level(lv: int) -> void:
	_clock = 0.0
	_done = 0
	_hits = 0
	_streak = 0
	_end_timer = -1.0
	_bump = 0.0
	_front = null
	_active.clear()
	_matcher.reset()
	for w in _walls:
		w.visible = false
	_use_lanes = lv >= 6
	var n: int = COUNTS[clampi(lv - 1, 0, 9)]
	_total = n
	var t_app := difficulty(12.0, 4.8)
	_speed = absf(Z_START - Z_IMPACT) / t_app
	_zone = minf(t_app * 0.6, difficulty(7.0, 3.6))
	_need = difficulty(0.32, 0.5)
	_tol = difficulty(0.0, 1.0)
	_matcher.need = _need
	var gap := minf(difficulty(15.0, 3.6), (95.0 - t_app) / float(n))
	var pair_gap := difficulty(3.6, 1.8)
	var pair_chance := difficulty(0.0, 0.5) if lv >= 3 else 0.0
	var pool := _pose_pool()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + lv * 17
	_plan.clear()
	var t := t_app + 0.5
	var last := ""
	var i := 0
	var color_i := rng.randi() % WALL_COLORS.size()
	while i < n:
		var pair := i + 1 < n and rng.randf() < pair_chance
		var count := 2 if pair else 1
		for k in count:
			var id: String = pool[rng.randi() % pool.size()]
			var tries := 0
			while id == last and tries < 8:
				id = pool[rng.randi() % pool.size()]
				tries += 1
			last = id
			var ln := 0
			if _use_lanes:
				var chance := difficulty(0.0, 0.7) + 0.2
				if rng.randf() < chance:
					ln = -1 if rng.randf() < 0.5 else 1
			color_i = (color_i + 1) % WALL_COLORS.size()
			_plan.append({"t": t + k * pair_gap, "pose": id, "lane": ln, "color": WALL_COLORS[color_i], "spawned": false})
			i += 1
		t += (pair_gap if pair else 0.0) + gap
	_build_dots()
	set_hud_text("Şekli yap!")
	_update_cards()


func _build_dots() -> void:
	for c in _dots.get_children():
		c.queue_free()
	for i in _total:
		var d := ColorRect.new()
		d.custom_minimum_size = Vector2(22, 22)
		d.color = Color(1, 1, 1, 0.35)
		_dots.add_child(d)


## --------------------------------------------------------------------------------------------
## Frame logic
## --------------------------------------------------------------------------------------------

func _game_process(dt: float) -> void:
	_clock += dt
	# spawn
	for p in _plan:
		if not p["spawned"] and _clock >= float(p["t"]) - (absf(Z_START - Z_IMPACT) / _speed):
			p["spawned"] = true
			var w := _free_wall()
			if w != null:
				w.setup(p["pose"], float(p["lane"]) * LANE_X, p["color"])
				w.lane = p["lane"]
				w.impact_t = p["t"]
				w.visible = true
				_active.append(w)
				_active.sort_custom(func(a: SekilWall, b: SekilWall) -> bool: return a.impact_t < b.impact_t)
	# front wall = first unresolved
	var front: SekilWall = null
	for w in _active:
		if not w.resolved:
			front = w
			break
	if front != _front:
		_front = front
		_matcher.reset()
		_update_cards()
	# match
	if _front != null:
		var tti := _front.impact_t - _clock
		var in_zone := tti <= _zone
		var lane_ok := (not _use_lanes) or lane == _front.lane
		if in_zone and not _front.matched:
			if _matcher.update(body, _front.pose, _tol, dt, lane_ok):
				_front.matched = true
				Audio.play_sfx("coin", -4.0)
		elif not in_zone:
			_matcher.last = SekilPoses.evaluate(body, _front.pose, _tol)
		_front_feedback(tti, lane_ok)
		if tti <= 0.0:
			_resolve(_front)
	else:
		_card.limbs = {}
	_move_walls(dt)
	_update_figure(dt)
	if _end_timer < 0.0 and _done >= _total:
		_end_timer = 1.4
	elif _end_timer >= 0.0:
		_end_timer -= dt
		if _end_timer <= 0.0:
			_finish()


func _free_wall() -> SekilWall:
	for w in _walls:
		if not w.visible:
			return w
	return null


func _move_walls(dt: float) -> void:
	for w: SekilWall in _active.duplicate():
		var tti := w.impact_t - _clock
		if not w.resolved:
			w.position.z = Z_IMPACT - tti * _speed
		if w.resolved:
			# after the impact the wall glides past the figure, then pops like a soap bubble
			w.age += dt
			w.position.z = Z_IMPACT + w.age * _speed * 0.8
			var k := clampf((w.age - (0.45 if w.matched else 0.25)) / 0.4, 0.0, 1.0)
			var sc := 1.0 - k * k
			w.scale = Vector3(sc, sc, 1.0)
			if k >= 1.0:
				w.visible = false
				_active.erase(w)
		elif w.matched:
			w.set_glow(minf(1.0, w.glow + dt * 4.0))


func _front_feedback(tti: float, lane_ok: bool) -> void:
	var last := _matcher.last
	var all_ok := _front.matched
	_figure.set_limb_states(last, all_ok)
	_card.limbs = last
	_card.matched = _front.matched
	_card.hold_frac = 1.0 if _front.matched else _matcher.hold / _matcher.need
	_card.time_frac = clampf(tti / maxf(_zone, 0.1), 0.0, 1.0)
	_lane_label.text = ""
	if _use_lanes and _front.lane != 0 and not lane_ok:
		_lane_label.text = "Sola geç!" if _front.lane < 0 else "Sağa geç!"


func _resolve(w: SekilWall) -> void:
	w.resolved = true
	w.position.z = Z_IMPACT
	_done += 1
	var dot := _dots.get_child(_done - 1) as ColorRect
	if w.matched:
		_hits += 1
		_streak += 1
		var pts := 100 + 25 * mini(_streak - 1, 4)
		add_score(pts)
		_say(PRAISE[randi() % PRAISE.size()], UIStyle.YELLOW)
		_burst()
		Audio.play_sfx("star")
		if dot != null:
			dot.color = UIStyle.GREEN
		w.set_glow(1.0)
	else:
		_streak = 0
		_say(OOPS[randi() % OOPS.size()], UIStyle.ORANGE)
		_bump = 1.0
		Audio.play_sfx("bump", -2.0)
		if dot != null:
			dot.color = UIStyle.ORANGE
	set_hud_text("Duvar %d / %d" % [_done, _total])
	_figure.clear_limb_states()


func _burst() -> void:
	var p := _confetti[_confetti_i]
	_confetti_i = (_confetti_i + 1) % _confetti.size()
	p.position = Vector3(_fig_root.position.x, 1.5, FIGURE_Z + 0.6)
	p.restart()
	p.emitting = true


func _say(text: String, c: Color) -> void:
	_feedback.text = text
	_feedback.add_theme_color_override("font_color", c)
	_feedback.modulate.a = 1.0
	_feedback.scale = Vector2.ONE * 0.5
	var tw := create_tween()
	tw.tween_property(_feedback, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.7)
	tw.tween_property(_feedback, "modulate:a", 0.0, 0.4)


func _update_cards() -> void:
	var first: SekilWall = null
	var second: SekilWall = null
	for w in _active:
		if w.resolved:
			continue
		if first == null:
			first = w
		elif second == null:
			second = w
	if first == null:
		# nothing visible yet: preview the next planned wall
		for p in _plan:
			if not p["spawned"]:
				_set_card(_card, p["pose"], p["color"], p["lane"])
				_card_name.text = SekilPoses.defs()[p["pose"]]["name"]
				current_target = {"pose": p["pose"], "lane": p["lane"], "ready": false}
				break
		_next_card.visible = false
		return
	_set_card(_card, first.pose, first.tint, first.lane)
	_card_name.text = SekilPoses.defs()[first.pose]["name"]
	current_target = {"pose": first.pose, "lane": first.lane, "ready": true}
	if second != null and second.impact_t - first.impact_t < 6.0:
		_set_card(_next_card, second.pose, second.tint, second.lane)
		_next_card.visible = true
	else:
		_next_card.visible = false


func _set_card(c: SekilPoseCard, pose: String, col: Color, ln: int) -> void:
	c.pose = pose
	c.tint = col
	c.lane = ln if _use_lanes else 0
	c.limbs = {}
	c.matched = false
	c.hold_frac = 0.0


func _update_figure(dt: float) -> void:
	_t += dt
	_figure.update_from(body)
	var target_x := float(lane) * LANE_X if _use_lanes else 0.0
	_fig_x = lerpf(_fig_x, target_x, clampf(dt * 9.0, 0.0, 1.0))
	_bump = maxf(0.0, _bump - dt * 1.3)
	var wob := sin(_t * 28.0) * 0.14 * _bump
	_fig_root.position = Vector3(_fig_x, 0.0, FIGURE_Z + _bump * 1.1)
	_fig_root.rotation = Vector3(0, 0, wob)
	_figure.animate(dt)
	_scroll += _speed * dt
	_ground_mat.set_shader_parameter("scroll", -_scroll)
	var mm := _decor.multimesh
	for i in _decor_pos.size():
		var p := _decor_pos[i]
		p.z += _speed * 0.9 * dt
		if p.z > 2.5:
			p.z -= 40.0
		_decor_pos[i] = p
		var sc := 0.7 + 0.6 * fmod(float(i) * 0.37, 1.0)
		var bob := sin(_t * _decor_spin[i] + i) * 0.25
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * sc), p + Vector3(0, bob, 0)))


func _process(dt: float) -> void:
	super._process(dt)
	if not running:
		# keep the figure alive during countdown / pauses
		if body != null and body.tracked and _figure != null:
			_update_figure(dt)


func _finish() -> void:
	var ratio := float(_hits) / maxf(1.0, float(_total))
	var stars := 3 if ratio >= 0.75 else (2 if ratio >= 0.4 else 1)
	add_score(_hits * 10)
	result = {"stars": stars, "hits": _hits, "total": _total}
	level_complete(stars)
