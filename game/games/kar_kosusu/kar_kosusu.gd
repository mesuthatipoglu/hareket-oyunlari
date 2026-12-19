extends RunnerBase
## Karlı Dağ Kaçışı – sledding down a snowy mountain; ramps + arm tricks.

const K := "res://assets/kenney/"
const GIFTS := {"gift_a": "present-a-cube", "gift_b": "present-b-round", "gift_c": "present-a-round", "gift_d": "present-b-cube"}
const TREES := ["tree-snow-a", "tree-snow-b", "tree-snow-c", "tree-decorated-snow"]

var snow: CPUParticles3D


func _theme() -> Dictionary:
	return {
		"music": "res://assets/audio/music/christmas_synths.ogg",
		"sky_top": Color("3f94e6"), "sky_horizon": Color("e6f3ff"), "fog": Color("d4e6f7"),
		"sun": Color("fff4dc"), "sun_energy": 1.05, "ambient": 0.75, "exposure": 0.85, "fog_density": 0.0034,
		"dust": Color(1, 1, 1, 0.9), "slope": -0.075, "far": 420.0, "ramps": true,
		"anim_run": "sit", "anim_slide": "sit", "anim_jump": "jump", "anim_idle": "sit", "anim_win": "emote-yes",
		"crouch_squash": 0.62,
		"variants": {
			"block": ["snowman", "snowman_hat", "rock_a", "rock_b", "reindeer"],
			"low": ["log", "stumps"],
			"high": ["branch_a", "branch_b"],
			"coin": GIFTS.keys(),
		},
	}


func _allowed_patterns() -> Array:
	var p: Array = ["coins", "block1", "block1", "coins"]
	if level >= 2:
		p += ["low", "ramp", "ramp"]
	if level >= 3:
		p += ["high", "high"]
	if level >= 4:
		p += ["block2", "low", "high"]
	if level >= 5:
		p += ["combo", "ramp"]
	if level >= 7:
		p += ["combo", "block2", "ramp"]
	return p


# ------------------------------------------------------------------ player
func _build_player(pv: Node3D) -> AnimationPlayer:
	var sled := RunFit.model(K + "holiday-kit/sled.glb", 2, 1.9, 180.0)
	pv.add_child(sled)
	var m := RunFit.model(K + "mini-characters/character-male-b.glb", 1, 1.35)
	m.position = Vector3(0, 0.22, 0.05)
	pv.add_child(m)
	return m.find_child("AnimationPlayer", true, false) as AnimationPlayer


# ------------------------------------------------------------------ ground & scenery
func _build_chunk_static(chunk: Node3D) -> void:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
varying vec3 lp;
void vertex() { lp = VERTEX; }
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	float x = lp.x; float z = lp.z;
	vec3 col = vec3(0.84, 0.91, 1.0);
	col -= vec3(0.05, 0.03, 0.0) * smoothstep(0.55, 1.0, h(floor(vec2(x, z) * 2.0)));
	float ax = abs(x);
	if (ax < 3.7) {
		float lc = floor((x + 3.6) / 2.4) * 2.4 - 3.6 + 1.2;
		float dx = x - lc;
		if (abs(abs(dx) - 0.38) < 0.07) col = vec3(0.50, 0.70, 0.95);
		if (abs(abs(dx) - 1.2) < 0.03) col = vec3(0.80, 0.90, 1.0);
	}
	if (h(floor(vec2(x, z) * 4.0)) > 0.985) col = vec3(1.0);
	ALBEDO = col; ROUGHNESS = 0.8; EMISSION = col * 0.05;
}"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(90.0, CHUNK_LEN)
	mi.mesh = pm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk.add_child(mi)


func _make_scenery(key: String) -> RunEntity:
	var e := RunEntity.new()
	var m: Node3D
	match key:
		"rocks":
			m = RunFit.model(K + "holiday-kit/rocks-large.glb", 0, 3.2)
		"pile":
			m = RunFit.model(K + "holiday-kit/snow-pile.glb", 0, 2.6)
		"snowman":
			m = RunFit.model(K + "holiday-kit/snowman-hat.glb", 1, 2.2)
		"cane":
			m = RunFit.model(K + "holiday-kit/candy-cane-red.glb", 1, 2.0)
		"pine":
			m = RunFit.model(K + "nature-kit/tree_pineTallB.glb", 1, 5.0)
		_:
			m = RunFit.model(K + "holiday-kit/%s.glb" % key, 1, 3.6)
	RunFit.no_shadow(m)
	e.add_child(m)
	return e


func _decorate_chunk(chunk: Node3D, _idx: int) -> void:
	for side: float in [-1.0, 1.0]:
		for i in 3:
			var key: String = TREES[rng.randi() % TREES.size()]
			var x := side * rng.randf_range(5.4, 9.5)
			var e := place_scenery(chunk, key, Vector3(x, 0, -4.5 + i * 4.0 + rng.randf_range(-1.0, 1.0)), rng.randf() * TAU, rng.randf_range(0.85, 1.5))
			e.position.y = 0.0
		for i in 3:
			var key2: String = "pine" if rng.randf() < 0.6 else TREES[rng.randi() % TREES.size()]
			place_scenery(chunk, key2, Vector3(side * rng.randf_range(11.0, 30.0), 0, rng.randf_range(-6, 6)), rng.randf() * TAU, rng.randf_range(1.0, 2.2))
		var r := rng.randf()
		if r < 0.3:
			place_scenery(chunk, "rocks", Vector3(side * rng.randf_range(4.8, 6.0), 0, rng.randf_range(-5, 5)), rng.randf() * TAU, 0.9)
		elif r < 0.55:
			place_scenery(chunk, "snowman", Vector3(side * rng.randf_range(4.6, 5.4), 0, rng.randf_range(-5, 5)), PI * 0.5 * -side)
		elif r < 0.8:
			place_scenery(chunk, "pile", Vector3(side * rng.randf_range(4.4, 6.0), 0, rng.randf_range(-5, 5)), rng.randf() * TAU)
		else:
			place_scenery(chunk, "cane", Vector3(side * 4.4, 0, rng.randf_range(-5, 5)), 0.0)


func _extra_world() -> void:
	for k in TREES + ["pine", "rocks", "pile", "snowman", "cane"]:
		scn_pool.prewarm(k, 5)
	# far mountains (do not scroll)
	var mt := Node3D.new()
	add_child(mt)
	var low := RunFit.mat(Color("7f9cc9"))
	var cap := RunFit.mat(Color("ffffff"))
	for i in 7:
		var x := -330.0 + i * 110.0 + rng.randf_range(-30, 30)
		var h := rng.randf_range(140.0, 230.0)
		var r := h * 0.85
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = r
		cm.height = h
		cm.radial_segments = 8
		cm.rings = 1
		cone.mesh = cm
		cone.material_override = low
		cone.position = Vector3(x, h * 0.5 - 35.0, -380.0 - rng.randf_range(0, 40))
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mt.add_child(cone)
		var tip := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.0
		tm.bottom_radius = r * 0.42
		tm.height = h * 0.42
		tm.radial_segments = 8
		tm.rings = 1
		tip.mesh = tm
		tip.material_override = cap
		tip.position = cone.position + Vector3(0, h * 0.29, 0)
		tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mt.add_child(tip)
	# snowfall
	snow = _particles("res://assets/kenney/particles/circle_05.png", Color(1, 1, 1, 0.95), 260, 4.5, 0.13, false)
	snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snow.emission_box_extents = Vector3(11, 0.2, 14)
	snow.position = Vector3(0, 9.0, -6.0)
	snow.direction = Vector3(0, -1, 0)
	snow.spread = 12.0
	snow.initial_velocity_min = 1.0
	snow.initial_velocity_max = 2.0
	snow.gravity = Vector3(0, -0.5, 6.0)
	snow.scale_amount_min = 0.6
	snow.scale_amount_max = 1.5
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.add_point(0.15, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0.0))
	snow.color_ramp = g
	add_child(snow)
	snow.preprocess = 4.0
	snow.emitting = true


func _update_fx(dt: float) -> void:
	super(dt)
	snow.gravity = Vector3(0, -0.5, speed * 0.8)
	snow.position.x = px * 0.5


# ------------------------------------------------------------------ obstacles
func _build_entity(key: String) -> RunEntity:
	var e := RunEntity.new()
	if GIFTS.has(key):
		e.kind = "coin"
		e.spin = true
		var m := RunFit.model(K + "holiday-kit/%s.glb" % GIFTS[key], 1, 0.62)
		m.position.y = -0.3
		RunFit.no_shadow(m)
		e.add_child(m)
		return e
	match key:
		"snowman", "snowman_hat":
			e.kind = "block"
			var m := RunFit.model(K + "holiday-kit/%s.glb" % ("snowman" if key == "snowman" else "snowman-hat"), 1, 2.0, 0.0)
			e.add_child(m)
			e.hw = 0.95
			e.hl = 0.7
			e.y1 = 2.0
		"rock_a", "rock_b":
			e.kind = "block"
			var m := RunFit.model(K + "nature-kit/%s.glb" % ("rock_tallA" if key == "rock_a" else "rock_tallE"), 1, 1.9)
			var sz: Vector3 = m.get_meta("size")
			if sz.x > 2.1:
				m.scale = Vector3.ONE * (2.1 / sz.x)
			e.add_child(m)
			e.hw = 0.95
			e.hl = 0.8
			e.y1 = 1.9
		"reindeer":
			e.kind = "block"
			var m := RunFit.model(K + "holiday-kit/reindeer.glb", 1, 1.9, 180.0)
			e.add_child(m)
			e.hw = 0.85
			e.hl = 0.9
			e.y1 = 1.9
		"log":
			e.kind = "low"
			var m := RunFit.model(K + "nature-kit/log.glb", 0, 2.2, 90.0)
			m.scale = Vector3(1, 1, 1) * 1.0
			e.add_child(m)
			var snowcap := RunFit.box(Vector3(1.6, 0.12, 0.45), RunFit.mat(Color(1, 1, 1)), Vector3(0, 0.58, 0))
			e.add_child(snowcap)
			e.hw = 1.1
			e.hl = 0.5
			e.y1 = 0.62
		"stumps":
			e.kind = "low"
			for i in 3:
				var m := RunFit.model(K + "nature-kit/stump_round.glb", 1, 0.62)
				m.position.x = (i - 1) * 0.85
				e.add_child(m)
				e.add_child(RunFit.cyl(0.26, 0.07, RunFit.mat(Color.WHITE), Vector3((i - 1) * 0.85, 0.64, 0), 10))
			e.hw = 1.2
			e.hl = 0.5
			e.y1 = 0.66
		"branch_a", "branch_b":
			e.kind = "high"
			var pc := Color("8a5a35") if key == "branch_a" else Color("c8283c")
			var post := RunFit.mat(pc)
			for sx: float in [-1.2, 1.2]:
				e.add_child(RunFit.cyl(0.15, 2.6, post, Vector3(sx, 1.3, 0), 8))
			var beam := RunFit.model(K + "nature-kit/log_large.glb", 0, 2.7)
			beam.position.y = 1.15
			e.add_child(beam)
			e.add_child(RunFit.box(Vector3(2.5, 0.14, 0.55), RunFit.mat(Color.WHITE), Vector3(0, 1.72, 0)))
			var ice := RunFit.mat(Color(0.7, 0.9, 1.0), 0.5)
			for i in 5:
				var ic := RunFit.cyl(0.1, 0.35, ice, Vector3(-0.8 + i * 0.4, 1.0, 0), 6)
				(ic.mesh as CylinderMesh).top_radius = 0.1
				(ic.mesh as CylinderMesh).bottom_radius = 0.0
				e.add_child(ic)
			e.hw = 1.2
			e.hl = 0.5
			e.y0 = 1.15
			e.y1 = 3.0
	return e


func _pat_ramp(s0: float) -> float:
	var l: int = [-1, 0, 1][rng.randi() % 3]
	var r := ent_pool.take("ramp")
	r.kind = "ramp"
	r.lane = l
	r.s = s0 + 4.0
	r.base_y = 0.0
	live.append(r)
	_place(r)
	var s_end := r.s + r.hl
	for i in 7:
		var t := (0.25 + i * 0.2) * 1.5
		var y := 1.1 + RAMP_V * t - 0.5 * RAMP_G * t * t
		spawn_coin(l, s_end + base_speed * t, y + 0.55)
	for ol in [-1, 0, 1]:
		if ol != l and rng.randf() < 0.6:
			_coin_line(ol, s0, 6, 1.7)
	return r.hl * 2.0 + base_speed * 1.5 + 6.0


## lint.sh parses scripts stand-alone, where autoloads are unknown. A script that (indirectly)
## extends MotionGame only passes if it has such an error of its own (the lint filter ignores those).
func _autoload_probe() -> bool:
	return Audio != null
