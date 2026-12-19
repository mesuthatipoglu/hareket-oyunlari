extends RunnerBase
## Şehir Koşusu – 3-lane city runner along train tracks.

const K := "res://assets/kenney/"
const BUILDINGS := ["building-a", "building-b", "building-c", "building-d", "building-e", "building-f", "building-g",
	"building-h", "building-i", "building-j", "building-k", "building-l", "building-m", "building-n"]
const SKY := ["building-skyscraper-a", "building-skyscraper-b", "building-skyscraper-c",
	"building-skyscraper-d", "building-skyscraper-e"]
const CARS := {"car_sedan": "sedan", "car_taxi": "taxi", "car_suv": "suv", "car_van": "van",
	"car_police": "police", "car_delivery": "delivery", "car_hatch": "hatchback-sports"}
const TRAINS := {
	"train_a": ["train-electric-city-a", "train-electric-city-b"],
	"train_b": ["train-electric-subway-a", "train-electric-subway-b"],
	"train_c": ["train-diesel-a", "train-carriage-container-red"],
	"train_d": ["train-electric-bullet-a", "train-electric-bullet-b"],
}


func _theme() -> Dictionary:
	return {
		"music": "res://assets/audio/music/happy_adventure.ogg",
		"sky_top": Color("2f7fe0"), "sky_horizon": Color("ffe3b8"), "fog": Color("f4dfc2"),
		"sun": Color("fff0d2"), "sun_energy": 1.0, "ambient": 0.6, "exposure": 0.9, "fog_density": 0.0052,
		"dust": Color(0.85, 0.78, 0.66, 0.8), "slope": 0.0,
		"anim_run": "sprint", "anim_slide": "crouch", "anim_jump": "jump", "anim_idle": "idle", "anim_win": "emote-yes",
		"variants": {
			"block": CARS.keys(),
			"train": TRAINS.keys(),
			"low": ["barrier", "crates"],
			"high": ["bar_a", "bar_b"],
			"coin": ["star"],
		},
	}


func _allowed_patterns() -> Array:
	var p: Array = ["coins", "block1", "block1", "coins"]
	if level >= 2:
		p += ["low", "low"]
	if level >= 3:
		p += ["high", "high"]
	if level >= 4:
		p += ["block2", "low", "high"]
	if level >= 5:
		p += ["combo", "train"]
	if level >= 7:
		p += ["combo", "train", "block2"]
	return p


# ------------------------------------------------------------------ player
func _build_player(pv: Node3D) -> AnimationPlayer:
	var m := RunFit.model(K + "mini-characters/character-female-c.glb", 1, 1.7)
	pv.add_child(m)
	return m.find_child("AnimationPlayer", true, false) as AnimationPlayer


# ------------------------------------------------------------------ ground & scenery
func _build_chunk_static(chunk: Node3D) -> void:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	float x = lp.x; float z = lp.z; float ax = abs(x);
	vec3 col = vec3(0.30, 0.30, 0.34);
	float rough = 0.9; float met = 0.0;
	if (ax < 3.6) {
		float lc = floor((x + 3.6) / 2.4) * 2.4 - 3.6 + 1.2;
		float dx = x - lc;
		col = vec3(0.50, 0.46, 0.43);
		col += (fract(sin(floor(x * 9.0) * 12.9 + floor(z * 9.0) * 7.3) * 43758.5) - 0.5) * 0.06;
		if (abs(dx) < 1.0 && abs(mod(z, 0.8) - 0.4) < 0.11) col = vec3(0.42, 0.27, 0.16);
		if (abs(abs(dx) - 0.55) < 0.055) { col = vec3(0.78, 0.8, 0.86); met = 0.6; rough = 0.35; }
		if (abs(abs(dx) - 1.2) < 0.03) col = vec3(0.95, 0.85, 0.3);
	} else if (ax < 5.7) {
		col = vec3(0.86, 0.80, 0.70);
		if (abs(mod(z, 1.0) - 0.5) > 0.47 || abs(mod(ax, 1.0) - 0.5) > 0.47) col *= 0.88;
		if (ax < 3.75) col = vec3(0.95, 0.85, 0.3);
	} else {
		col = vec3(0.36, 0.38, 0.42);
	}
	ALBEDO = col; ROUGHNESS = rough; METALLIC = met;
}"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60.0, CHUNK_LEN)
	mi.mesh = pm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk.add_child(mi)


func _make_scenery(key: String) -> RunEntity:
	var e := RunEntity.new()
	var m: Node3D
	if key.begins_with("building-skyscraper"):
		m = RunFit.model(K + "city-kit-commercial/%s.glb" % key, 0, 6.0)
	elif key.begins_with("building-"):
		m = RunFit.model(K + "city-kit-commercial/%s.glb" % key, 0, 5.2)
	elif key == "lamp":
		m = RunFit.model(K + "city-kit-roads/light-square.glb", 1, 4.4)
	elif key == "tree":
		m = RunFit.model(K + "city-kit-suburban/tree-large.glb", 1, 3.0)
	else:
		m = Node3D.new()
	RunFit.no_shadow(m)
	if key.begins_with("building-"):
		var tints := [Color("ffd9b8"), Color("ffc4d0"), Color("bfe3ff"), Color("c8f0d0"), Color("fff0a8"), Color("ddd0ff"), Color("ffb89a")]
		RunFit.tint(m, tints[rng.randi() % tints.size()])
	e.add_child(m)
	return e


func _decorate_chunk(chunk: Node3D, idx: int) -> void:
	for side: float in [-1.0, 1.0]:
		var rot := -PI / 2.0 * side * -1.0   # face the street
		for zi in 2:
			var key: String = BUILDINGS[rng.randi() % BUILDINGS.size()]
			var e := place_scenery(chunk, key, Vector3(side * 9.0, 0, -3.0 + zi * 6.0), rot)
			e.position.x = side * (8.6 + 2.0 * rng.randf())
		var sk: String = SKY[rng.randi() % SKY.size()]
		place_scenery(chunk, sk, Vector3(side * rng.randf_range(15.0, 19.0), 0, rng.randf_range(-3.0, 3.0)), rot)
		place_scenery(chunk, "lamp", Vector3(side * 4.7, 0, 2.5), PI / 2.0 * side * -1.0 + PI)
		if (idx + (1 if side > 0 else 0)) % 2 == 0:
			place_scenery(chunk, "tree", Vector3(side * 4.7, 0, -3.0), rng.randf() * TAU)


func _extra_world() -> void:
	for k in BUILDINGS + SKY:
		scn_pool.prewarm(k, 2)


# ------------------------------------------------------------------ obstacles
func _build_entity(key: String) -> RunEntity:
	var e := RunEntity.new()
	if key == "star":
		return make_star_coin()
	if CARS.has(key):
		e.kind = "block"
		var m := RunFit.model(K + "car-kit/%s.glb" % CARS[key], 2, 3.4, 180.0)
		var sz: Vector3 = m.get_meta("size")
		e.add_child(m)
		e.hw = minf(sz.x * 0.5, 1.0)
		e.hl = sz.z * 0.5
		e.y1 = sz.y
		return e
	if TRAINS.has(key):
		e.kind = "train"
		var z := 0.0
		var parts: Array = TRAINS[key]
		var total := 0.0
		var models: Array[Node3D] = []
		for p: String in parts:
			var m := RunFit.model(K + "train-kit/%s.glb" % p, 0, 1.9, 180.0)
			models.append(m)
			total += (m.get_meta("size") as Vector3).z
			e.y1 = maxf(e.y1, (m.get_meta("size") as Vector3).y)
		z = -total * 0.5
		for m in models:
			var sz: Vector3 = m.get_meta("size")
			m.position.z = z + sz.z * 0.5
			z += sz.z
			e.add_child(m)
		e.hw = 0.95
		e.hl = total * 0.5
		return e
	match key:
		"barrier":
			e.kind = "low"
			var sh := Shader.new()
			sh.code = """shader_type spatial;
void fragment() { float st = mod(floor((UV.x * 7.0 + UV.y * 1.2)), 2.0); vec3 c = mix(vec3(1.0, 0.25, 0.2), vec3(1.0), st); ALBEDO = c; EMISSION = c * 0.25; }"""
			var sm := ShaderMaterial.new()
			sm.shader = sh
			var leg := RunFit.mat(Color("5a5f78"))
			for sx: float in [-0.9, 0.9]:
				e.add_child(RunFit.box(Vector3(0.14, 0.62, 0.14), leg, Vector3(sx, 0.31, 0)))
			e.add_child(RunFit.box(Vector3(2.15, 0.34, 0.2), sm, Vector3(0, 0.55, 0)))
			e.add_child(RunFit.box(Vector3(2.15, 0.2, 0.2), RunFit.mat(Color("ffd23c"), 0.4), Vector3(0, 0.3, 0)))
			e.hw = 1.1
			e.hl = 0.5
			e.y1 = 0.75
		"crates":
			e.kind = "low"
			for i in 3:
				var c := RunFit.model(K + "car-kit/box.glb", 1, 0.78)
				c.position.x = (i - 1) * 0.8
				e.add_child(c)
			e.hw = 1.2
			e.hl = 0.5
			e.y1 = 0.78
		"bar_a", "bar_b":
			e.kind = "high"
			var col := Color("ffc61a") if key == "bar_a" else Color("ff5d8f")
			var sh := Shader.new()
			sh.code = """shader_type spatial;
uniform vec4 c1 : source_color; 
void fragment() { float st = mod(floor((UV.x * 8.0 + UV.y * 1.0)), 2.0); vec3 c = mix(c1.rgb, vec3(0.12, 0.12, 0.2), st); ALBEDO = c; EMISSION = c * 0.2; }"""
			var sm := ShaderMaterial.new()
			sm.shader = sh
			sm.set_shader_parameter("c1", col)
			var post := RunFit.mat(Color("5a5f78"))
			for sx: float in [-1.12, 1.12]:
				e.add_child(RunFit.box(Vector3(0.16, 2.6, 0.16), post, Vector3(sx, 1.3, 0)))
			e.add_child(RunFit.box(Vector3(2.4, 0.5, 0.22), sm, Vector3(0, 1.45, 0)))
			e.hw = 1.15
			e.hl = 0.5
			e.y0 = 1.15
			e.y1 = 3.0
	return e


func _pat_train(s0: float) -> float:
	var l: int = [-1, 0, 1][rng.randi() % 3]
	var e := spawn_obstacle("train", l, s0 + 4.0, _dir_icon(l, [l]))
	var moving := level >= 6 and rng.randf() < 0.6
	if moving:
		e.vel = 6.0 + (level - 6) * 0.9
		e.s += 22.0
	var free_l := _pick_free_lane([l])
	_coin_line(free_l, s0 - 4.0, 8, 1.7)
	if level >= 8 and rng.randf() < 0.5:
		var l2 := _pick_free_lane([l, free_l])
		var e2 := spawn_obstacle("train", l2, s0 + 4.0, _dir_icon(l2, [l, l2]))
		e2.s = e.s + (5.0 if not moving else 0.0)
		e2.vel = e.vel
	return e.hl * 2.0 + 8.0


## lint.sh parses scripts stand-alone, where autoloads are unknown. A script that (indirectly)
## extends MotionGame only passes if it has such an error of its own (the lint filter ignores those).
func _autoload_probe() -> bool:
	return Audio != null
