extends MotionGame
## "Meyve Dilimle" – fruits are tossed up from the orchard; swipe a hand through them to slice
## them and fill the juice glass (the level goal) before the time runs out.
##
## 3D fruits with real cut faces (md_fruit.gdshader); juice, sparkles, hand trails and the HUD are
## drawn in 2D on top (pooled, one canvas item each → cheap).
##
## Levels: 1 apple/orange/watermelon/banana, single throws, big and slow (a touch also slices);
## 2 pairs + strawberry, lemon + golden apple; 3 spiky balls (hearts) + kiwi, peach; 4 ice crystal
## (slow motion) + pear; 5 side throws + plum; 6 rainbow star (fruit rain) + pineapple;
## 7-10 bigger waves, faster and smaller fruits.

const Art := preload("res://games/meyve_dilimle/md_art.gd")
const Mesh3 := preload("res://games/meyve_dilimle/md_mesh.gd")
const World := preload("res://games/meyve_dilimle/md_world.gd")
const K := Mesh3.K
const SFX := "res://games/meyve_dilimle/sfx/"

const MAX_PIECES := 48
const MAX_DROPS := 460
const MAX_BLOBS := 64
const MAX_SPARKS := 180
const MAX_SLASH := 8
const MAX_FLOAT := 12
const TRAIL_T := 0.16
const SWIPE_T := 0.07
const COMBO_GAP := 0.32

const GOALS := [12, 18, 24, 30, 36, 42, 48, 55, 62, 70]
const TIMES := [75.0, 80.0, 80.0, 85.0, 85.0, 90.0, 90.0, 95.0, 95.0, 100.0]
const HINTS := {
	1: "Elini meyvenin içinden geçir, kes!", 2: "Altın elma çok puan!", 3: "Dikenli toplara dokunma!",
	4: "Buz kristali zamanı yavaşlatır!", 5: "Meyveler yandan da geliyor!", 6: "Gökkuşağı yıldızı: meyve yağmuru!",
}

class Piece:
	var mi: MeshInstance3D
	var alive := false
	var kind := 0
	var whole := true
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var axis := Vector3.UP
	var spin := 0.0
	var radius := 0.6
	var age := 0.0
	var flash := 0.0
	var seen := false

# --- scene
var _cam: Camera3D
var _world: Node3D
var _fruit_root: Node3D
var _fx_layer: CanvasLayer
var _fx: Node2D
var _fx_add: Node2D
var _ghud_layer: CanvasLayer
var _ghud: Node2D
var _frost: TextureRect
var _font: Font
var _pill: StyleBoxFlat
var _players: Array[AudioStreamPlayer] = []
var _pnext := 0
var _snd := {}
var _cam_base := Vector3.ZERO
var _shake := 0.0

# --- screen plane bounds (world, z = 0)
var _xmin := -8.0
var _xmax := 8.0
var _ybot := 0.0
var _ytop := 8.5

# --- pools
var pieces: Array[Piece] = []
var _dpos := PackedVector2Array()
var _dvel := PackedVector2Array()
var _dlife := PackedFloat32Array()
var _dmax := PackedFloat32Array()
var _dsize := PackedFloat32Array()
var _dcol := PackedColorArray()
var _di := 0
var _bpos := PackedVector2Array()
var _br := PackedFloat32Array()
var _blife := PackedFloat32Array()
var _bmax := PackedFloat32Array()
var _bcol := PackedColorArray()
var _bi := 0
var _spos := PackedVector2Array()
var _svel := PackedVector2Array()
var _slife := PackedFloat32Array()
var _smax := PackedFloat32Array()
var _ssize := PackedFloat32Array()
var _scol := PackedColorArray()
var _si := 0
var _la := PackedVector2Array()
var _lb := PackedVector2Array()
var _llife := PackedFloat32Array()
var _lcol := PackedColorArray()
var _li := 0
var _ftext: PackedStringArray = []
var _fpos := PackedVector2Array()
var _ft := PackedFloat32Array()
var _fcol := PackedColorArray()
var _fsize := PackedInt32Array()
var _fi := 0

# --- hands (0 = left, 1 = right)
var _hp := [Vector2(700, 700), Vector2(1220, 700)]
var _hok := [false, false]
var _hist_p: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array()]
var _hist_t: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
var _speed := [0.0, 0.0]
var _blade := [false, false]
var _combo_n := [0, 0]
var _combo_t := [9.0, 9.0]
var _combo_pos := [Vector2.ZERO, Vector2.ZERO]
var _hand_fresh := false
var _clock := 0.0
const HAND_COL := [Color(1.0, 0.55, 0.9), Color(0.45, 0.95, 1.0)]

# --- level state
var goal := 12
var progress := 0
var time_left := 75.0
var time_total := 75.0
var sliced := 0
var missed := 0
var spiky_hits := 0
var hearts := 0
var max_hearts := 0
var slow_t := 0.0
var frenzy_t := 0.0
var auto_spawn := true
var _wave_t := 1.0
var _queue: Array[Dictionary] = []
var _frenzy_spawn := 0.0
var _gravity := 5.0
var _size_k := 1.1
var _thresh := 260.0
var _hit_extra := 60.0
var _touch_ok := false
var _max_alive := 2
var _interval := 2.0
var _kinds: Array[int] = []
var _p_spiky := 0.0
var _p_gold := 0.0
var _p_ice := 0.0
var _p_star := 0.0
var _hint_t := 0.0
var _juice_col := Color("ff9a1a")
var _juice_show := 0.0
var _demo := false
var _demo_freeze := false
## Tests: screen positions for [left, right] hand (null = not visible) instead of the body.
var hand_override: Array = []


# =============================================================================================
func _game_ready() -> void:
	_font = UIStyle.bold_font()
	_pill = UIStyle.panel(Color(0.1, 0.1, 0.4, 0.78), 34)
	_pill.shadow_size = 6
	_world = Node3D.new()
	add_child(_world)
	var q := get_node_or_null("/root/Quality")
	_cam = World.build(_world, q != null and int(q.get("level")) >= 1)
	_cam.current = true
	_cam_base = _cam.position
	_fruit_root = Node3D.new()
	_world.add_child(_fruit_root)
	for i in MAX_PIECES:
		var p := Piece.new()
		p.mi = MeshInstance3D.new()
		p.mi.visible = false
		p.mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fruit_root.add_child(p.mi)
		pieces.append(p)
	# warm up meshes/materials (avoids a hitch on the first throw of each kind)
	for k in K.size():
		Art.material(k)
		Mesh3.mesh(k)
	_build_fx()
	_build_game_hud()
	_alloc_pools()
	for i in 10:
		var pl := AudioStreamPlayer.new()
		pl.bus = "SFX"
		add_child(pl)
		_players.append(pl)
	for n in ["swish_1", "swish_2", "swish_3", "slice_1", "slice_2", "splat_1", "splat_2", "splat_3", "splat_4"]:
		_snd[n] = load(SFX + n + ".ogg")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--md-level="):
			level = int(a.substr(11))
		elif a == "--md-demo":
			_demo = true
	_compute_bounds.call_deferred()


func _compute_bounds() -> void:
	var vp := get_viewport().get_visible_rect().size
	var tl := _screen_to_plane(Vector2(0, 0))
	var br := _screen_to_plane(vp)
	_xmin = tl.x
	_xmax = br.x
	_ytop = tl.y
	_ybot = br.y


## Point on the fruit plane (z = 0) under a screen position.
func _screen_to_plane(sp: Vector2) -> Vector3:
	var o := _cam.project_ray_origin(sp)
	var d := _cam.project_ray_normal(sp)
	if absf(d.z) < 1e-4:
		return o
	return o + d * (-o.z / d.z)


func _build_fx() -> void:
	_fx_layer = CanvasLayer.new()
	_fx_layer.layer = 1
	add_child(_fx_layer)
	_fx = Node2D.new()
	_fx_layer.add_child(_fx)
	_fx.draw.connect(_draw_fx)
	_fx_add = Node2D.new()
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_fx_add.material = m
	_fx_layer.add_child(_fx_add)
	_fx_add.draw.connect(_draw_fx_add)


func _build_game_hud() -> void:
	_ghud_layer = CanvasLayer.new()
	_ghud_layer.layer = 5
	add_child(_ghud_layer)
	_frost = TextureRect.new()
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.05, 1.05)
	var gr := Gradient.new()
	gr.set_color(0, Color(0.7, 0.9, 1.0, 0.0))
	gr.set_color(1, Color(0.75, 0.93, 1.0, 0.85))
	gr.add_point(0.55, Color(0.7, 0.9, 1.0, 0.0))
	gt.gradient = gr
	gt.width = 256
	gt.height = 256
	_frost.texture = gt
	_frost.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frost.stretch_mode = TextureRect.STRETCH_SCALE
	_frost.modulate.a = 0.0
	_ghud_layer.add_child(_frost)
	_ghud = Node2D.new()
	_ghud_layer.add_child(_ghud)
	_ghud.draw.connect(_draw_hud)


func _alloc_pools() -> void:
	_dpos.resize(MAX_DROPS)
	_dvel.resize(MAX_DROPS)
	_dlife.resize(MAX_DROPS)
	_dmax.resize(MAX_DROPS)
	_dsize.resize(MAX_DROPS)
	_dcol.resize(MAX_DROPS)
	_bpos.resize(MAX_BLOBS)
	_br.resize(MAX_BLOBS)
	_blife.resize(MAX_BLOBS)
	_bmax.resize(MAX_BLOBS)
	_bcol.resize(MAX_BLOBS)
	_spos.resize(MAX_SPARKS)
	_svel.resize(MAX_SPARKS)
	_slife.resize(MAX_SPARKS)
	_smax.resize(MAX_SPARKS)
	_ssize.resize(MAX_SPARKS)
	_scol.resize(MAX_SPARKS)
	_la.resize(MAX_SLASH)
	_lb.resize(MAX_SLASH)
	_llife.resize(MAX_SLASH)
	_lcol.resize(MAX_SLASH)
	_ftext.resize(MAX_FLOAT)
	_fpos.resize(MAX_FLOAT)
	_ft.resize(MAX_FLOAT)
	_fcol.resize(MAX_FLOAT)
	_fsize.resize(MAX_FLOAT)


# =============================================================================================
# Levels
# =============================================================================================
func _start_level(lv: int) -> void:
	level = lv
	for p in pieces:
		_release(p)
	_dlife.fill(0.0)
	_blife.fill(0.0)
	_slife.fill(0.0)
	_llife.fill(0.0)
	_ft.fill(0.0)
	_queue.clear()
	var i := clampi(lv - 1, 0, 9)
	goal = maxi(8, int(GOALS[i] * difficulty(0.85, 1.0)))
	time_total = TIMES[i]
	time_left = time_total
	progress = 0
	sliced = 0
	missed = 0
	spiky_hits = 0
	slow_t = 0.0
	frenzy_t = 0.0
	_juice_show = 0.0
	_combo_n = [0, 0]
	max_hearts = 0 if lv < 3 else (4 if age <= 5 else 3)
	hearts = max_hearts
	_gravity = difficulty(4.6, 9.0)
	_size_k = difficulty(1.15, 0.86)
	_thresh = difficulty(240.0, 470.0)
	_hit_extra = difficulty(70.0, 38.0)
	_touch_ok = lv == 1 or (age <= 5 and lv <= 3)
	_max_alive = int(round(difficulty(2.0, 7.0)))
	_interval = difficulty(2.1, 1.05)
	_kinds = [K.APPLE, K.ORANGE, K.WATERMELON, K.BANANA]
	if lv >= 2:
		_kinds.append_array([K.STRAWBERRY, K.LEMON])
	if lv >= 3:
		_kinds.append_array([K.KIWI, K.PEACH])
	if lv >= 4:
		_kinds.append(K.PEAR)
	if lv >= 5:
		_kinds.append(K.PLUM)
	if lv >= 6:
		_kinds.append(K.PINEAPPLE)
	var young := 0.7 if age <= 5 else 1.0
	_p_spiky = 0.0 if lv < 3 else (0.1 + 0.02 * (lv - 3)) * young
	_p_gold = 0.0 if lv < 2 else 0.06
	_p_ice = 0.0 if lv < 4 else 0.05
	_p_star = 0.0 if lv < 6 else 0.035
	_wave_t = 0.4
	_hint_t = 7.0
	set_hud_text(HINTS.get(lv, "Meyveleri kes, bardağı doldur!"))
	Audio.play_music("res://assets/audio/music/%s.ogg" % ("sideways_city" if lv < 6 else "blue_meadow"))
	if _demo and is_inside_tree():
		_demo_fill.call_deferred()
	_ghud.queue_redraw()


func _calc_stars() -> int:
	var tf := time_left / maxf(1.0, time_total)
	var miss_rate := float(missed) / maxf(1.0, float(sliced + missed))
	var s := 1
	if tf > 0.2 or miss_rate < 0.35:
		s = 2
	if tf > 0.3 and miss_rate < 0.3 and spiky_hits == 0:
		s = 3
	return s


func _finish() -> void:
	for i in 60:
		_spark(Vector2(randf_range(0, 1920), randf_range(-40, 200)), Vector2(randf_range(-150, 150), randf_range(120, 420)),
			Color.from_hsv(randf(), 0.6, 1.0), randf_range(10, 22), 2.4)
	level_complete(_calc_stars())


func _end_by_time() -> void:
	if progress >= goal:
		return
	if progress >= int(goal * 0.5) or level <= 2:
		level_complete(1)
	else:
		game_over()


# =============================================================================================
# Per frame
# =============================================================================================
func _process(dt: float) -> void:
	_clock += dt
	_update_hands(dt)
	super(dt)
	if not _demo_freeze:
		_update_fx(dt)
	var target_a := clampf(slow_t / 0.6, 0.0, 1.0) * 0.8
	_frost.modulate.a = lerpf(_frost.modulate.a, target_a, clampf(dt * 6.0, 0.0, 1.0))
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - dt)
		var k := _shake * 0.5
		_cam.position = _cam_base + Vector3(randf_range(-k, k), randf_range(-k, k), 0.0)
	elif _cam != null:
		_cam.position = _cam_base
	_juice_show = lerpf(_juice_show, float(progress), clampf(dt * 5.0, 0.0, 1.0))
	_fx.queue_redraw()
	_fx_add.queue_redraw()
	_ghud.queue_redraw()


func _game_process(dt: float) -> void:
	time_left -= dt
	_hint_t -= dt
	if _hint_t <= 0.0:
		set_hud_text("")
	slow_t = maxf(0.0, slow_t - dt)
	var pdt := dt * (0.45 if slow_t > 0.0 else 1.0)
	if auto_spawn and not _demo:
		_spawner(dt)
	if not _demo_freeze:
		_update_pieces(pdt)
	if _hand_fresh:
		_hand_fresh = false
		_collide()
	for s in 2:
		_combo_t[s] = float(_combo_t[s]) + dt
		if _combo_n[s] >= 3 and float(_combo_t[s]) > COMBO_GAP:
			_award_combo(s)
		elif float(_combo_t[s]) > COMBO_GAP:
			_combo_n[s] = 0
	if progress >= goal:
		_finish()
	elif time_left <= 0.0:
		time_left = 0.0
		_end_by_time()


# --- spawning --------------------------------------------------------------------------------
func _whole_alive() -> int:
	var n := 0
	for p in pieces:
		if p.alive and p.whole:
			n += 1
	return n


func _spawner(dt: float) -> void:
	# queued launches of the current wave
	var i := 0
	while i < _queue.size():
		var q: Dictionary = _queue[i]
		q["t"] = float(q["t"]) - dt
		if float(q["t"]) <= 0.0:
			_launch_from(q)
			_queue.remove_at(i)
		else:
			i += 1
	if frenzy_t > 0.0:
		frenzy_t -= dt
		_frenzy_spawn -= dt
		if _frenzy_spawn <= 0.0:
			_frenzy_spawn = 0.2
			var side := -1.0 if randf() < 0.5 else 1.0
			if randf() < 0.5:
				_launch_bottom(_random_fruit(), randf_range(_xmin * 0.7, _xmax * 0.7))
			else:
				_launch_side(_random_fruit(), side)
		return
	_wave_t -= dt
	if _wave_t <= 0.0 and _queue.is_empty() and _whole_alive() < _max_alive:
		_wave_t = _interval * randf_range(0.85, 1.15)
		_make_wave()


func _random_fruit() -> int:
	return _kinds[randi() % _kinds.size()]


func _pick_kind() -> int:
	var r := randf()
	if r < _p_star:
		return K.STAR
	r -= _p_star
	if r < _p_ice:
		return K.ICE
	r -= _p_ice
	if r < _p_gold:
		return K.GOLD
	r -= _p_gold
	if r < _p_spiky:
		return K.SPIKY
	return _random_fruit()


func _make_wave() -> void:
	# level 1 keeps the fruit where a small child reaches without stepping
	var w := _xmax * difficulty(0.42, 0.75)
	var roll := randf()
	var pairs := level >= 2
	var fans := level >= 4
	var arcs := level >= 5
	var sides := level >= 5
	var big := level >= 7
	if big and roll < 0.18:
		# big mixed wave
		var n := 4 + randi() % 3
		for k in n:
			_queue.append({"t": k * 0.18, "kind": _pick_kind(), "x": randf_range(-w, w), "mode": "bottom"})
	elif arcs and roll < 0.32:
		var n := 4 + (1 if level >= 8 else 0)
		var dir := -1.0 if randf() < 0.5 else 1.0
		for k in n:
			var x := lerpf(-w, w, float(k) / (n - 1)) * dir
			_queue.append({"t": k * 0.22, "kind": _pick_kind() if k != 2 else _random_fruit(), "x": x, "mode": "bottom"})
	elif sides and roll < 0.48:
		var side := -1.0 if randf() < 0.5 else 1.0
		var n := 1 + randi() % 2
		for k in n:
			_queue.append({"t": k * 0.35, "kind": _random_fruit(), "side": side, "mode": "side"})
	elif fans and roll < 0.62:
		var x := randf_range(-w * 0.6, w * 0.6)
		for k in 3:
			_queue.append({"t": 0.0, "kind": _pick_kind() if k == 1 else _random_fruit(), "x": x, "spread": (k - 1) * 1.6, "mode": "bottom"})
	elif pairs and roll < 0.8:
		var x1 := randf_range(-w, -w * 0.15)
		var x2 := randf_range(w * 0.15, w)
		_queue.append({"t": 0.0, "kind": _pick_kind(), "x": x1, "mode": "bottom"})
		_queue.append({"t": 0.12, "kind": _random_fruit(), "x": x2, "mode": "bottom"})
	else:
		var kind := _pick_kind() if level >= 2 else _random_fruit()
		_queue.append({"t": 0.0, "kind": kind, "x": randf_range(-w * 0.85, w * 0.85), "mode": "bottom"})


func _launch_from(q: Dictionary) -> void:
	if q["mode"] == "side":
		_launch_side(int(q["kind"]), float(q["side"]))
	else:
		var p := _launch_bottom(int(q["kind"]), float(q["x"]))
		if p != null and q.has("spread"):
			p.vel.x += float(q["spread"])


func _launch_bottom(kind: int, x0: float) -> Piece:
	var h := _ytop - _ybot
	var y0 := _ybot - 1.4
	var apex := _ybot + h * randf_range(difficulty(0.42, 0.5), difficulty(0.7, 0.85))
	var vy := sqrt(2.0 * _gravity * (apex - y0))
	var t_up := vy / _gravity
	var lim := _xmax * difficulty(0.4, 0.6)
	var xt := clampf(x0 + randf_range(-0.3, 0.3) * (_xmax - _xmin), -lim, lim)
	var vx := (xt - x0) / (t_up * 1.6)
	return spawn_fruit(kind, Vector3(x0, y0, randf_range(-0.3, 0.3)), Vector3(vx, vy, 0.0))


func _launch_side(kind: int, side: float) -> Piece:
	var h := _ytop - _ybot
	var y0 := _ybot + h * randf_range(0.2, 0.42)
	var x0 := (_xmax + 1.4) * side
	var apex := _ybot + h * randf_range(0.6, 0.85)
	var vy := sqrt(2.0 * _gravity * maxf(0.5, apex - y0))
	var t_air := 2.0 * vy / _gravity
	var vx := -side * (_xmax - _xmin) * randf_range(0.55, 0.8) / t_air
	return spawn_fruit(kind, Vector3(x0, y0, randf_range(-0.3, 0.3)), Vector3(vx, vy, 0.0))


func _alloc() -> Piece:
	for p in pieces:
		if not p.alive:
			return p
	return null


## Places a fruit (also used by tests and the demo). Returns null if the pool is full.
func spawn_fruit(kind: int, pos: Vector3, vel: Vector3) -> Piece:
	var p := _alloc()
	if p == null:
		return null
	p.alive = true
	p.kind = kind
	p.whole = true
	p.pos = pos
	p.vel = vel
	p.axis = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized()
	p.spin = randf_range(1.2, 3.0) * (0.5 if kind == K.BANANA else 1.0)
	p.age = 0.0
	p.flash = 0.0
	p.seen = false
	var sc := Art.scale_for(kind, _size_k)
	p.radius = Art.SIZE[kind] * _size_k
	p.mi.mesh = Mesh3.mesh(kind)
	p.mi.material_override = Art.material(kind)
	p.mi.transform = Transform3D(Basis.from_euler(Vector3(randf() * TAU, randf() * TAU, randf() * TAU)).scaled(Vector3.ONE * sc), pos)
	if kind == K.BANANA or kind == K.PINEAPPLE or kind == K.STAR:
		# keep the long ones mostly upright/sideways so they are easy to read
		p.mi.transform = Transform3D(Basis.from_euler(Vector3(randf_range(-0.4, 0.4), randf() * TAU, randf_range(-0.5, 0.5))).scaled(Vector3.ONE * sc), pos)
		p.axis = Vector3(randf_range(-0.3, 0.3), randf_range(-0.3, 0.3), 1.0).normalized()
	p.mi.set_instance_shader_parameter("cut", Vector4.ZERO)
	p.mi.set_instance_shader_parameter("flash", 0.0)
	p.mi.set_instance_shader_parameter("seed", randf())
	p.mi.visible = true
	return p


## Screen position (on the fruit plane) helper for tests.
func spawn_fruit_at_screen(kind: int, sp: Vector2, vel := Vector3.ZERO) -> Piece:
	var w := _screen_to_plane(sp)
	return spawn_fruit(kind, Vector3(w.x, w.y, 0.0), vel)


func _release(p: Piece) -> void:
	p.alive = false
	p.mi.visible = false


func _update_pieces(dt: float) -> void:
	for p in pieces:
		if not p.alive:
			continue
		p.age += dt
		p.vel.y -= _gravity * dt * (1.3 if not p.whole else 1.0)
		p.pos += p.vel * dt
		var b := p.mi.transform.basis
		b = Basis(p.axis, p.spin * dt) * b
		p.mi.transform = Transform3D(b, p.pos)
		if p.flash > 0.0:
			p.flash = maxf(0.0, p.flash - dt * 5.0)
			p.mi.set_instance_shader_parameter("flash", p.flash)
		if p.pos.y > _ybot + p.radius:
			p.seen = true
		if p.vel.y < 0.0 and p.pos.y < _ybot - p.radius - 0.6:
			if p.whole and p.seen and p.kind != K.SPIKY:
				missed += 1
			_release(p)
		elif p.age > 14.0 or absf(p.pos.x) > absf(_xmax) + 6.0:
			_release(p)


# --- hands -----------------------------------------------------------------------------------
func _update_hands(dt: float) -> void:
	if _demo_freeze:
		return
	var tracked := body != null and body.tracked
	for s in 2:
		var side := -1 if s == 0 else 1
		var j := KJ.HAND_L if s == 0 else KJ.HAND_R
		var ok := tracked and body.is_visible(j)
		if not hand_override.is_empty():
			ok = hand_override[s] != null
		var hp: PackedVector2Array = _hist_p[s]
		var ht: PackedFloat32Array = _hist_t[s]
		if not ok:
			_hok[s] = false
			_blade[s] = false
			_hist_p[s] = PackedVector2Array()
			_hist_t[s] = PackedFloat32Array()
			continue
		var c: Vector2 = hand_screen(side) if hand_override.is_empty() else hand_override[s]
		if hp.size() > 0 and hp[hp.size() - 1].distance_to(c) > 650.0:
			hp.clear()  # tracking jump: never sweep across the screen
			ht.clear()
		hp.append(c)
		ht.append(_clock)
		while ht.size() > 2 and _clock - ht[0] > TRAIL_T:
			hp.remove_at(0)
			ht.remove_at(0)
		_hist_p[s] = hp
		_hist_t[s] = ht
		_hp[s] = c
		_hok[s] = true
		# speed over the last SWIPE_T seconds
		var k := _hist_index(s, SWIPE_T)
		var span := maxf(_clock - ht[k], dt)
		var sp := hp[k].distance_to(c) / span if span > 0.0 else 0.0
		_speed[s] = lerpf(float(_speed[s]), sp, 0.6)
		if _blade[s]:
			_blade[s] = float(_speed[s]) > _thresh * 0.6
		else:
			_blade[s] = float(_speed[s]) > _thresh
	_hand_fresh = true


## Index of the oldest history sample not older than `age` seconds.
func _hist_index(s: int, age_s: float) -> int:
	var ht: PackedFloat32Array = _hist_t[s]
	var k := ht.size() - 1
	while k > 0 and _clock - ht[k - 1] <= age_s:
		k -= 1
	return k


func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _ppm(pos: Vector3) -> float:
	var vp := get_viewport().get_visible_rect().size
	var depth := (pos - _cam.global_position).dot(-_cam.global_transform.basis.z)
	return vp.y / (2.0 * maxf(depth, 0.5) * tan(deg_to_rad(_cam.fov) * 0.5))


func _collide() -> void:
	for s in 2:
		if not _hok[s]:
			continue
		var hp: PackedVector2Array = _hist_p[s]
		var k := _hist_index(s, 0.06)
		var a: Vector2 = hp[k] if hp.size() > 0 else _hp[s]
		var b: Vector2 = _hp[s]
		var blade: bool = _blade[s]
		var dir := (b - a)
		dir = dir.normalized() if dir.length() > 2.0 else Vector2(1, -0.3).normalized()
		for p in pieces:
			if not p.alive or not p.whole or p.pos.y < _ybot - p.radius:
				continue
			var sp := _cam.unproject_position(p.pos)
			var r := p.radius * _ppm(p.pos)
			if p.kind == K.SPIKY:
				if blade and _seg_dist(sp, a, b) < r * 0.85:
					_hit_spiky(p, sp)
				continue
			var hit := blade and _seg_dist(sp, a, b) < r * 1.05 + _hit_extra
			if not hit and _touch_ok and b.distance_to(sp) < r + _hit_extra * 0.8:
				hit = true
			if hit:
				_slice(p, dir, s, sp)


# --- slicing ---------------------------------------------------------------------------------
func _slice(p: Piece, dir: Vector2, s: int, sp: Vector2) -> void:
	var sw := Vector3(dir.x, -dir.y, 0.0).normalized()
	var view := (p.pos - _cam.global_position).normalized()
	var nw := sw.cross(view).normalized()
	var inv := p.mi.global_transform.basis.inverse()
	var no := (inv * nw).normalized()
	var q := _alloc()
	var sep := randf_range(1.6, 2.4)
	if q != null:
		q.alive = true
		q.kind = p.kind
		q.whole = false
		q.pos = p.pos
		q.radius = p.radius
		q.age = 0.0
		q.seen = true
		q.mi.mesh = p.mi.mesh
		q.mi.material_override = p.mi.material_override
		q.mi.transform = p.mi.transform
		q.mi.set_instance_shader_parameter("cut", Vector4(no.x, no.y, no.z, -1.0))
		q.mi.set_instance_shader_parameter("seed", p.mi.get_instance_shader_parameter("seed"))
		q.vel = p.vel * 0.5 + nw * sep + sw * 1.0
		q.axis = sw
		q.spin = -randf_range(2.5, 4.5)
		q.flash = 0.6
		q.mi.visible = true
	p.mi.set_instance_shader_parameter("cut", Vector4(no.x, no.y, no.z, 1.0))
	p.vel = p.vel * 0.5 - nw * sep + sw * 1.0
	p.axis = sw
	p.spin = randf_range(2.5, 4.5)
	p.whole = false
	p.flash = 0.6
	# effects
	var col: Color = Art.JUICE[p.kind]
	var r := p.radius * _ppm(p.pos)
	_splash(sp, dir, col, r, p.kind)
	_slash(sp - dir * r * 1.4, sp + dir * r * 1.4, HAND_COL[s])
	_play(["swish_1", "swish_2", "swish_3"][randi() % 3], -4.0, 0.12)
	_play(["splat_1", "splat_2", "splat_3", "splat_4"][randi() % 4], -9.0, 0.1)
	if randf() < 0.5:
		_play(["slice_1", "slice_2"][randi() % 2], -12.0, 0.1)
	sliced += 1
	_juice_col = _juice_col.lerp(col, 0.35) if progress > 0 else col
	_combo_n[s] = int(_combo_n[s]) + 1 if float(_combo_t[s]) <= COMBO_GAP else 1
	_combo_t[s] = 0.0
	_combo_pos[s] = sp
	match p.kind:
		K.GOLD:
			add_score(5)
			progress += 2
			_floater("Altın! +5", sp + Vector2(0, -r - 30), UIStyle.YELLOW, 72)
			for i in 26:
				var a := randf() * TAU
				_spark(sp, Vector2(cos(a), sin(a)) * randf_range(200, 520), Color(1.0, 0.85, 0.3), randf_range(12, 24), randf_range(0.6, 1.1))
			Audio.play_sfx("coin")
		K.ICE:
			add_score(2)
			progress += 1
			slow_t = 4.5
			_floater("Buz zamanı!", sp + Vector2(0, -r - 30), Color(0.7, 0.95, 1.0), 72)
			for i in 22:
				var a := randf() * TAU
				_spark(sp, Vector2(cos(a), sin(a)) * randf_range(150, 420), Color(0.6, 0.9, 1.0), randf_range(10, 20), randf_range(0.6, 1.0))
			Audio.play_sfx("res://assets/kenney/audio/interface-sounds/glass_002.ogg", -2.0)
		K.STAR:
			add_score(2)
			progress += 1
			frenzy_t = 4.0
			_frenzy_spawn = 0.3
			show_banner("Meyve Yağmuru!", 1.4)
			for i in 34:
				var a := randf() * TAU
				_spark(sp, Vector2(cos(a), sin(a)) * randf_range(200, 600), Color.from_hsv(randf(), 0.7, 1.0), randf_range(12, 26), randf_range(0.7, 1.3))
			Audio.play_sfx("star")
		_:
			add_score(1)
			progress += 1
			if randf() < 0.18:
				_floater(["Süper!", "Harika!", "Bravo!", "Çok iyi!"][randi() % 4], sp + Vector2(0, -r - 20), Color.WHITE, 56)


func _award_combo(s: int) -> void:
	var n: int = _combo_n[s]
	_combo_n[s] = 0
	add_score(n)
	_floater("%d'li Kombo! +%d" % [n, n], _combo_pos[s] + Vector2(0, -90), Color(1.0, 0.85, 0.25), 80)
	for i in 20:
		var a := randf() * TAU
		_spark(_combo_pos[s], Vector2(cos(a), sin(a)) * randf_range(150, 450), Color.from_hsv(randf(), 0.5, 1.0), randf_range(10, 20), 0.9)
	Audio.play_sfx("star", -3.0)


func _hit_spiky(p: Piece, sp: Vector2) -> void:
	_release(p)
	spiky_hits += 1
	_shake = 0.35
	for i in 10:
		var a := randf() * TAU
		_blob(sp + Vector2(cos(a), sin(a)) * randf_range(0, 40), randf_range(30, 60), Color(0.45, 0.38, 0.55, 0.7), randf_range(0.5, 0.8))
	for i in 12:
		var a := randf() * TAU
		_spark(sp, Vector2(cos(a), sin(a)) * randf_range(150, 380), Color(1.0, 0.95, 0.6), randf_range(10, 18), 0.7)
	Audio.play_sfx("bump", 0.0)
	if max_hearts > 0:
		hearts -= 1
		_floater("Ay! Dikenli!", sp + Vector2(0, -80), Color(1.0, 0.6, 0.6), 70)
		if hearts <= 0:
			game_over()
	else:
		_floater("Ay! Dikenli!", sp + Vector2(0, -80), Color(1.0, 0.6, 0.6), 70)


# =============================================================================================
# 2D effects
# =============================================================================================
func _drop(pos: Vector2, vel: Vector2, col: Color, size: float, life: float) -> void:
	_dpos[_di] = pos
	_dvel[_di] = vel
	_dcol[_di] = col
	_dsize[_di] = size
	_dlife[_di] = life
	_dmax[_di] = life
	_di = (_di + 1) % MAX_DROPS


func _blob(pos: Vector2, r: float, col: Color, life: float) -> void:
	_bpos[_bi] = pos
	_br[_bi] = r
	_bcol[_bi] = col
	_blife[_bi] = life
	_bmax[_bi] = life
	_bi = (_bi + 1) % MAX_BLOBS


func _spark(pos: Vector2, vel: Vector2, col: Color, size: float, life: float) -> void:
	_spos[_si] = pos
	_svel[_si] = vel
	_scol[_si] = col
	_ssize[_si] = size
	_slife[_si] = life
	_smax[_si] = life
	_si = (_si + 1) % MAX_SPARKS


func _slash(a: Vector2, b: Vector2, col: Color) -> void:
	_la[_li] = a
	_lb[_li] = b
	_lcol[_li] = col
	_llife[_li] = 0.22
	_li = (_li + 1) % MAX_SLASH


func _floater(text: String, pos: Vector2, col: Color, size: int) -> void:
	_ftext[_fi] = text
	_fpos[_fi] = pos
	_fcol[_fi] = col
	_fsize[_fi] = size
	_ft[_fi] = 1.3
	_fi = (_fi + 1) % MAX_FLOAT


func _splash(sp: Vector2, dir: Vector2, col: Color, r: float, kind: int) -> void:
	var perp := Vector2(-dir.y, dir.x)
	var n := 30 if kind != K.WATERMELON else 40
	for i in n:
		var side := -1.0 if i % 2 == 0 else 1.0
		var v := (perp * side * randf_range(0.4, 1.0) + dir * randf_range(-0.6, 0.9) + Vector2(0, -0.5)).normalized()
		var c := col
		if kind == K.STAR:
			c = Color.from_hsv(randf(), 0.65, 1.0)
		c = c.lightened(randf_range(-0.08, 0.15))
		_drop(sp + Vector2(randf_range(-r, r), randf_range(-r, r)) * 0.4, v * randf_range(260, 820), c, randf_range(5, 14) * clampf(r / 80.0, 0.7, 1.4), randf_range(0.55, 1.0))
	for i in 4:
		_blob(sp + Vector2(randf_range(-r, r), randf_range(-r, r)) * 0.3, r * randf_range(0.35, 0.6), Color(col, 0.4), randf_range(0.2, 0.32))
	for i in 8:
		var a := randf() * TAU
		_spark(sp, Vector2(cos(a), sin(a)) * randf_range(120, 380), Color(1, 1, 0.9), randf_range(8, 14), randf_range(0.3, 0.55))


func _update_fx(dt: float) -> void:
	for i in MAX_DROPS:
		if _dlife[i] <= 0.0:
			continue
		_dlife[i] -= dt
		_dvel[i] = _dvel[i] * (1.0 - 1.2 * dt) + Vector2(0, 1500) * dt
		_dpos[i] += _dvel[i] * dt
	for i in MAX_BLOBS:
		if _blife[i] > 0.0:
			_blife[i] -= dt
			_br[i] += dt * 90.0
	for i in MAX_SPARKS:
		if _slife[i] <= 0.0:
			continue
		_slife[i] -= dt
		_svel[i] *= (1.0 - 2.5 * dt)
		_spos[i] += _svel[i] * dt
	for i in MAX_SLASH:
		_llife[i] -= dt
	for i in MAX_FLOAT:
		if _ft[i] > 0.0:
			_ft[i] -= dt
			_fpos[i] += Vector2(0, -60) * dt


func _draw_fx() -> void:
	var c := _fx
	# juice blobs (soft splash behind the drops)
	for i in MAX_BLOBS:
		if _blife[i] <= 0.0:
			continue
		var k := _blife[i] / _bmax[i]
		var col := _bcol[i]
		col.a *= k
		c.draw_circle(_bpos[i], _br[i], col)
	# drops: elongated along their motion, with a small highlight
	for i in MAX_DROPS:
		if _dlife[i] <= 0.0:
			continue
		var k := clampf(_dlife[i] / _dmax[i] * 1.6, 0.0, 1.0)
		var r := _dsize[i] * (0.5 + 0.5 * k)
		var col := _dcol[i]
		col.a = k
		var v := _dvel[i]
		var tail := v.normalized() * minf(v.length() * 0.025, r * 2.2)
		c.draw_line(_dpos[i] - tail, _dpos[i], col, r * 1.6, true)
		c.draw_circle(_dpos[i], r, col)
		c.draw_circle(_dpos[i] - Vector2(r, r) * 0.3, r * 0.35, Color(1, 1, 1, 0.55 * k))
	# floating texts
	for i in MAX_FLOAT:
		if _ft[i] <= 0.0:
			continue
		var a := clampf(_ft[i] / 0.4, 0.0, 1.0)
		var sc := 1.0 + maxf(0.0, _ft[i] - 1.1) * 2.0
		var fs := int(_fsize[i] * sc)
		var w := 900.0
		var pos := _fpos[i] - Vector2(w * 0.5, 0)
		var col := _fcol[i]
		col.a = a
		c.draw_string_outline(_font, pos, _ftext[i], HORIZONTAL_ALIGNMENT_CENTER, w, fs, 14, Color(UIStyle.INK, a))
		c.draw_string(_font, pos, _ftext[i], HORIZONTAL_ALIGNMENT_CENTER, w, fs, col)


func _draw_fx_add() -> void:
	var c := _fx_add
	# hand trails
	for s in 2:
		if not _hok[s] or finished:
			continue
		var hp: PackedVector2Array = _hist_p[s]
		var col: Color = HAND_COL[s]
		var head: Vector2 = _hp[s]
		var blade: bool = _blade[s]
		if blade and hp.size() >= 2:
			_ribbon(c, hp, 34.0, Color(col, 0.35))
			_ribbon(c, hp, 16.0, Color(col.lightened(0.5), 0.9))
		var pulse := 0.85 + 0.15 * sin(_clock * 6.0 + s)
		c.draw_circle(head, 34.0 * pulse, Color(col, 0.16))
		c.draw_circle(head, 20.0 * pulse, Color(col, 0.35))
		c.draw_circle(head, 9.0, Color(1, 1, 1, 0.9))
	# slashes
	for i in MAX_SLASH:
		if _llife[i] <= 0.0:
			continue
		var k := _llife[i] / 0.22
		var a := _la[i]
		var b := _lb[i]
		c.draw_line(a, b, Color(_lcol[i], 0.4 * k), 26.0 * k, true)
		c.draw_line(a, b, Color(1, 1, 1, 0.95 * k), 7.0 * k + 1.0, true)
	# sparkles (4-point stars)
	for i in MAX_SPARKS:
		if _slife[i] <= 0.0:
			continue
		var k := _slife[i] / _smax[i]
		var r := _ssize[i] * (0.4 + 0.6 * k)
		if r < 1.5:
			continue
		var p := _spos[i]
		var col := _scol[i]
		col.a = k
		var pts := PackedVector2Array([p + Vector2(0, -r), p + Vector2(r * 0.22, -r * 0.22), p + Vector2(r, 0), p + Vector2(r * 0.22, r * 0.22),
			p + Vector2(0, r), p + Vector2(-r * 0.22, r * 0.22), p + Vector2(-r, 0), p + Vector2(-r * 0.22, -r * 0.22)])
		c.draw_colored_polygon(pts, col)


## Tapered ribbon through the trail points (thin tail, thick head).
func _ribbon(c: Node2D, pts: PackedVector2Array, width: float, col: Color) -> void:
	var n := pts.size()
	if n < 2:
		return
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in n:
		var d: Vector2
		if i == 0:
			d = pts[1] - pts[0]
		elif i == n - 1:
			d = pts[n - 1] - pts[n - 2]
		else:
			d = pts[i + 1] - pts[i - 1]
		if d.length() < 0.01:
			d = Vector2(1, 0)
		var nrm := Vector2(-d.y, d.x).normalized()
		var w := width * (0.15 + 0.85 * float(i) / (n - 1))
		left.append(pts[i] + nrm * w * 0.5)
		right.append(pts[i] - nrm * w * 0.5)
	for i in n - 1:
		if pts[i].distance_squared_to(pts[i + 1]) < 0.25:
			continue
		var a0 := col
		a0.a *= float(i) / (n - 1)
		var a1 := col
		a1.a *= float(i + 1) / (n - 1)
		# draw_primitive: no triangulation, so sharp turns (crossed quads) are fine
		c.draw_primitive(PackedVector2Array([left[i], left[i + 1], right[i + 1], right[i]]), PackedColorArray([a0, a1, a1, a0]), PackedVector2Array())


# =============================================================================================
# HUD
# =============================================================================================
func _draw_hud() -> void:
	var h := _ghud
	# progress: juice glass + bar
	h.draw_style_box(_pill, Rect2(40, 118, 430, 84))
	var frac := clampf(_juice_show / maxf(1.0, float(goal)), 0.0, 1.0)
	_glass(h, Vector2(68, 126), Vector2(46, 68), frac)
	h.draw_rect(Rect2(130, 143, 180, 34), Color(1, 1, 1, 0.25))
	h.draw_rect(Rect2(130, 143, 180.0 * frac, 34), _juice_col)
	var txt := "%d/%d" % [mini(progress, goal), goal]
	h.draw_string_outline(_font, Vector2(318, 178), txt, HORIZONTAL_ALIGNMENT_LEFT, 150, 50, 10, UIStyle.INK)
	h.draw_string(_font, Vector2(318, 178), txt, HORIZONTAL_ALIGNMENT_LEFT, 150, 50, Color.WHITE)
	# time
	h.draw_style_box(_pill, Rect2(40, 212, 430, 68))
	var tf := clampf(time_left / maxf(1.0, time_total), 0.0, 1.0)
	var low := time_left < 12.0
	h.draw_circle(Vector2(82, 246), 25.0, UIStyle.INK)
	h.draw_circle(Vector2(82, 246), 21.0, Color.WHITE)
	h.draw_arc(Vector2(82, 246), 21.0, -PI / 2.0, -PI / 2.0 + TAU * tf, 24, UIStyle.BLUE if not low else UIStyle.RED, 10.0, true)
	h.draw_rect(Rect2(130, 229, 180, 34), Color(1, 1, 1, 0.25))
	h.draw_rect(Rect2(130, 229, 180.0 * tf, 34), UIStyle.YELLOW if not low else UIStyle.ORANGE)
	var secs := "%d" % int(ceil(time_left))
	h.draw_string_outline(_font, Vector2(318, 262), secs, HORIZONTAL_ALIGNMENT_LEFT, 150, 50, 10, UIStyle.INK)
	h.draw_string(_font, Vector2(318, 262), secs, HORIZONTAL_ALIGNMENT_LEFT, 150, 50, Color.WHITE)
	# hearts
	if max_hearts > 0:
		h.draw_style_box(_pill, Rect2(40, 290, 60 + 62 * max_hearts, 68))
		for i in max_hearts:
			_heart(h, Vector2(92 + i * 62, 326), 22.0, UIStyle.RED if i < hearts else Color(1, 1, 1, 0.25))
	# special states
	if slow_t > 0.0:
		_status(h, "Yavaş zaman: %d" % int(ceil(slow_t)), Color(0.7, 0.95, 1.0))
	elif frenzy_t > 0.0:
		_status(h, "Meyve yağmuru!", Color.from_hsv(fmod(_clock * 0.5, 1.0), 0.5, 1.0))


func _status(h: Node2D, text: String, col: Color) -> void:
	h.draw_string_outline(_font, Vector2(560, 1040), text, HORIZONTAL_ALIGNMENT_CENTER, 800, 60, 14, UIStyle.INK)
	h.draw_string(_font, Vector2(560, 1040), text, HORIZONTAL_ALIGNMENT_CENTER, 800, 60, col)


func _heart(h: Node2D, c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 24:
		var t := TAU * i / 24.0
		var x := 16.0 * pow(sin(t), 3.0)
		var y := -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
		pts.append(c + Vector2(x, y) * r / 16.0)
	h.draw_colored_polygon(pts, UIStyle.INK)
	var inner := PackedVector2Array()
	for p in pts:
		inner.append(c + (p - c) * 0.8)
	h.draw_colored_polygon(inner, col)


## Juice glass icon: tapered glass, juice level with a wavy top, a straw.
func _glass(h: Node2D, pos: Vector2, size: Vector2, frac: float) -> void:
	var top_w := size.x
	var bot_w := size.x * 0.72
	var tl := pos
	var tr := pos + Vector2(top_w, 0)
	var br := pos + Vector2((top_w + bot_w) * 0.5, size.y)
	var bl := pos + Vector2((top_w - bot_w) * 0.5, size.y)
	# straw
	h.draw_line(pos + Vector2(top_w * 0.6, size.y * 0.5), pos + Vector2(top_w * 0.85, -18), Color(1, 1, 1), 7.0, true)
	h.draw_line(pos + Vector2(top_w * 0.6, size.y * 0.5), pos + Vector2(top_w * 0.85, -18), UIStyle.PINK, 4.0, true)
	h.draw_colored_polygon(PackedVector2Array([tl, tr, br, bl]), Color(1, 1, 1, 0.22))
	if frac > 0.02:
		var ly := minf(size.y * (1.0 - frac * 0.92), size.y - 4.0)
		var lw := lerpf(bot_w, top_w, 1.0 - ly / size.y)
		var lx := (top_w - lw) * 0.5
		var poly := PackedVector2Array()
		for i in 9:
			var t := float(i) / 8.0
			poly.append(pos + Vector2(lx + lw * t, ly + sin(t * TAU + _clock * 5.0) * 2.0))
		poly.append(br)
		poly.append(bl)
		h.draw_colored_polygon(poly, _juice_col)
	h.draw_polyline(PackedVector2Array([tl, bl, br, tr]), Color.WHITE, 4.0, true)
	h.draw_line(tl + Vector2(6, 8), bl + Vector2(5, -8), Color(1, 1, 1, 0.6), 3.0, true)


# =============================================================================================
# Audio
# =============================================================================================
func _play(name: String, vol := 0.0, pitch_var := 0.05) -> void:
	var s: AudioStream = _snd.get(name)
	if s == null:
		return
	var p := _players[_pnext]
	_pnext = (_pnext + 1) % _players.size()
	p.stream = s
	p.volume_db = vol
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.play()


# =============================================================================================
# Screenshot demo: a frozen moment full of fruit
# =============================================================================================
func _demo_fill() -> void:
	_demo_freeze = true
	var kinds := [K.WATERMELON, K.ORANGE, K.APPLE, K.BANANA, K.KIWI, K.STRAWBERRY, K.PINEAPPLE, K.GOLD, K.SPIKY, K.LEMON, K.PEACH]
	var spots := [Vector2(520, 380), Vector2(1440, 330), Vector2(820, 560), Vector2(1180, 620), Vector2(1650, 640),
		Vector2(300, 640), Vector2(980, 250), Vector2(640, 220), Vector2(1330, 840), Vector2(1700, 260), Vector2(250, 300)]
	for i in kinds.size():
		var p := spawn_fruit_at_screen(int(kinds[i]), spots[i])
		if p == null:
			continue
		if i < 3:
			var sp: Vector2 = spots[i]
			_slice(p, Vector2(1, -0.25).normalized() if i != 1 else Vector2(0.4, 1).normalized(), 1, sp)
			for q in pieces:
				if q.alive and not q.whole:
					q.pos += q.vel * 0.12
					q.mi.transform = Transform3D(Basis(q.axis, q.spin * 0.12) * q.mi.transform.basis, q.pos)
	_update_fx(0.12)
	# a long trail for the right hand
	var hp := PackedVector2Array()
	var ht := PackedFloat32Array()
	for i in 10:
		hp.append(Vector2(300 + i * 52, 470 - i * 8 - sin(i * 0.35) * 30))
		ht.append(_clock - (9 - i) * 0.015)
	_hist_p[1] = hp
	_hist_t[1] = ht
	_blade[1] = true
	_hok[1] = true
	_hp[1] = hp[9]
	progress = int(goal * 0.6)
	_juice_show = progress
	_juice_col = Art.JUICE[K.WATERMELON]
