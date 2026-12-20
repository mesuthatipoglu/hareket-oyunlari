extends MotionGame
## "Balon Patlat" – pop colourful balloons with your hands (head / elbows on higher levels).
## 2.5D look: balloons are pre-shaded textures (see bp_art.gd) with a glossy highlight, drawn
## in ONE canvas item together with pooled confetti / rings / score texts → very cheap.
##
## Levels: 1-2 any colour; 2+ star balloons; 3+ colour mission; 4+ golden balloon + head;
## 5+ "don't pop" clouds; 6+ elbows; 7+ big two-hand balloons.

const Art := preload("res://games/balon_patlat/bp_art.gd")

enum Kind { NORMAL, STAR, GOLD, CLOUD, BIG }

const SCREEN := Vector2(1920, 1080)
const MAX_BALLOONS := 24
const MAX_PARTS := 340
const MAX_RINGS := 10
const MAX_FLOATERS := 16
const HIT_EXTRA_HAND := 48.0  # on top of balloon radius (>= 40 px required)
const HIT_EXTRA_HEAD := 30.0
const HIT_EXTRA_ELBOW := 26.0

const GOALS := [15, 18, 20, 24, 26, 28, 30, 32, 34, 36]
const TIMES := [90.0, 85.0, 85.0, 80.0, 80.0, 75.0, 75.0, 70.0, 70.0, 65.0]
const HINTS := {
	1: "Balonlara elinle dokun!", 2: "Yıldızlı balon bonus!", 3: "Söylenen rengi patlat!",
	4: "Altın balon çok puan! Kafanla da dokun!", 5: "Bulutlara dokunma!",
	6: "Dirseğinle de patlatabilirsin!", 7: "Büyük balon: iki elle dokun!",
}

class Balloon:
	var alive := false
	var kind := 0
	var ci := 0
	var pos := Vector2.ZERO
	var vel := 100.0
	var r := 90.0
	var phase := 0.0
	var sway := 30.0
	var sway_f := 1.0
	var x0 := 0.0
	var age := 0.0
	var wob := 0.0
	var cool := 0.0
	var hover_y := -1.0
	var hover_t := 0.0
	var touch_l := 0.0
	var touch_r := 0.0
	var seed_off := 0.0

var _col_names: PackedStringArray = ["Kırmızı", "Mavi", "Sarı", "Yeşil", "Mor", "Turuncu"]
var _cols: PackedColorArray = [
	Color("f0343f"), Color("2f8cf7"), Color("ffd21f"), Color("2fd06a"), Color("a45cf0"), Color("ff8a1f")]

# --- scene nodes
var _bg: Node2D
var _rays: Node2D
var _wheel: Node2D
var _clouds: Array[Sprite2D] = []
var _hills: Node2D
var _sil: Node2D
var _field: Node2D
var _gloves: Node2D
var _ghud_layer: CanvasLayer
var _ghud: Node2D
var _font: Font
var _sky: GradientTexture2D
var _pill: StyleBoxFlat
var _star_poly := Art.star_polygon()

# --- pools
var balloons: Array[Balloon] = []
var _ppos := PackedVector2Array()
var _pvel := PackedVector2Array()
var _prot := PackedFloat32Array()
var _pspin := PackedFloat32Array()
var _plife := PackedFloat32Array()
var _pmax := PackedFloat32Array()
var _psize := PackedFloat32Array()
var _pcol := PackedColorArray()
var _pi := 0
var _rpos := PackedVector2Array()
var _rt := PackedFloat32Array()
var _rcol := PackedColorArray()
var _rmax := PackedFloat32Array()
var _ri := 0
var _ftext: PackedStringArray = []
var _fpos := PackedVector2Array()
var _ft := PackedFloat32Array()
var _fcol := PackedColorArray()
var _fsize := PackedInt32Array()
var _fi := 0
var _players: Array[AudioStreamPlayer] = []
var _pnext := 0

# --- level state
var goal := 15
var progress := 0
var time_left := 90.0
var time_total := 90.0
var good := 0
var bad := 0
var combo := 0
var combo_t := 0.0
var mission_ci := -1
var mission_hits := 0
var mission_need := 3
var _spawn_t := 0.0
var _hint_t := 0.0
var _p_interval := 1.5
var _p_alive := 5
var _p_speed := 115.0
var _p_radius := 105.0
var _p_xhalf := 480.0
var _p_sway := 18.0
var auto_spawn := true
var _demo := false

# --- input state
var _hand_cur := [Vector2(960, 700), Vector2(960, 700)]  # index 0 = left, 1 = right
var _hand_prev := [Vector2(960, 700), Vector2(960, 700)]
var _glove := [Vector2(960, 700), Vector2(960, 700)]
var _glove_pulse := [0.0, 0.0]
var _head_prev := Vector2.ZERO
var _elb_prev := [Vector2.ZERO, Vector2.ZERO]
var _have_prev := false
var _time := 0.0


# =============================================================================================
func _game_ready() -> void:
	_font = UIStyle.bold_font()
	_pill = UIStyle.panel(Color(0.1, 0.1, 0.4, 0.78), 34)
	_pill.shadow_size = 6
	_build_world()
	for i in MAX_BALLOONS:
		balloons.append(Balloon.new())
	_ppos.resize(MAX_PARTS)
	_pvel.resize(MAX_PARTS)
	_prot.resize(MAX_PARTS)
	_pspin.resize(MAX_PARTS)
	_plife.resize(MAX_PARTS)
	_pmax.resize(MAX_PARTS)
	_psize.resize(MAX_PARTS)
	_pcol.resize(MAX_PARTS)
	_rpos.resize(MAX_RINGS)
	_rt.resize(MAX_RINGS)
	_rcol.resize(MAX_RINGS)
	_rmax.resize(MAX_RINGS)
	_ftext.resize(MAX_FLOATERS)
	_fpos.resize(MAX_FLOATERS)
	_ft.resize(MAX_FLOATERS)
	_fcol.resize(MAX_FLOATERS)
	_fsize.resize(MAX_FLOATERS)
	for i in 8:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_players.append(p)
	Audio.play_music("res://assets/audio/music/carnival_rides.ogg")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bp-level="):
			level = int(a.substr(11))
		elif a == "--bp-demo":
			_demo = true


func _build_world() -> void:
	_bg = Node2D.new()
	add_child(_bg)
	_bg.draw.connect(_draw_sky)
	_rays = Node2D.new()
	_rays.position = Vector2(1620, 190)
	add_child(_rays)
	_rays.draw.connect(_draw_rays)
	var ctex := Art.cloud()
	for i in 6:
		var s := Sprite2D.new()
		s.texture = ctex
		s.position = Vector2(randf_range(0, 1920), randf_range(90, 430))
		var sc := randf_range(0.8, 1.7)
		s.scale = Vector2(sc, sc)
		s.modulate = Color(1, 1, 1, 0.92)
		s.set_meta("spd", randf_range(8.0, 24.0) * (1.6 - sc * 0.5))
		add_child(s)
		_clouds.append(s)
	_wheel = Node2D.new()
	_wheel.position = Vector2(1290, 560)
	add_child(_wheel)
	_wheel.draw.connect(_draw_wheel)
	_hills = Node2D.new()
	add_child(_hills)
	_hills.draw.connect(_draw_hills)
	_sil = Node2D.new()
	add_child(_sil)
	_sil.draw.connect(_draw_silhouette)
	_field = Node2D.new()
	add_child(_field)
	_field.draw.connect(_draw_field)
	_gloves = Node2D.new()
	add_child(_gloves)
	_gloves.draw.connect(_draw_gloves)
	_ghud_layer = CanvasLayer.new()
	_ghud_layer.layer = 5
	add_child(_ghud_layer)
	_ghud = Node2D.new()
	_ghud_layer.add_child(_ghud)
	_ghud.draw.connect(_draw_hud)
	_bg.queue_redraw()
	_hills.queue_redraw()


# =============================================================================================
# Levels
# =============================================================================================
func _start_level(lv: int) -> void:
	level = lv
	for b in balloons:
		b.alive = false
	_plife.fill(0.0)
	_rt.fill(0.0)
	_ft.fill(0.0)
	goal = int(GOALS[clampi(lv - 1, 0, 9)] * difficulty(0.85, 1.0))
	time_total = TIMES[clampi(lv - 1, 0, 9)]
	time_left = time_total
	progress = 0
	good = 0
	bad = 0
	combo = 0
	combo_t = 0.0
	mission_ci = -1
	mission_hits = 0
	_p_interval = difficulty(1.05, 0.45)
	_p_alive = int(difficulty(6.0, 13.0))
	_p_speed = difficulty(170.0, 285.0)
	_p_radius = difficulty(105.0, 64.0)
	_p_xhalf = difficulty(470.0, 860.0)
	_p_sway = difficulty(16.0, 55.0)
	_spawn_t = 0.3
	_hint_t = 9.0
	_have_prev = false
	if lv >= 3:
		_next_mission()
	set_hud_text(HINTS.get(lv, "Balonları patlat!"))
	if _demo:
		_demo_fill()
	_ghud.queue_redraw()


## Screenshot helper: scatter balloons over the screen.
func _demo_fill() -> void:
	for i in 9:
		var kind := Kind.NORMAL
		if level >= 2 and i == 1:
			kind = Kind.STAR
		elif level >= 4 and i == 4:
			kind = Kind.GOLD
		elif level >= 5 and (i == 6 or i == 7):
			kind = Kind.CLOUD
		elif level >= 7 and i == 2:
			kind = Kind.BIG
		var ci := i % _cols.size()
		if kind == Kind.NORMAL and mission_ci >= 0 and i % 3 == 0:
			ci = mission_ci
		spawn_balloon(kind, ci, Vector2(300.0 + i * 170.0 + randf_range(-40, 40), 330.0 + (i * 211) % 600), _p_speed * 0.2)


func _next_mission() -> void:
	var n := randi() % _cols.size()
	while n == mission_ci:
		n = randi() % _cols.size()
	mission_ci = n
	mission_hits = 0
	mission_need = 3 if level < 6 else 4


func _finish(stars: int) -> void:
	for i in 70:
		_spawn_part(Vector2(randf_range(0, 1920), randf_range(-60, 120)), Vector2(randf_range(-120, 120), randf_range(100, 420)),
			_cols[randi() % _cols.size()], 2.5)
	level_complete(stars)


func _end_level_by_time() -> void:
	if progress >= goal:
		return
	if progress >= int(goal * 0.5) or level <= 2:
		level_complete(1)
	else:
		game_over()


func _calc_stars() -> int:
	var acc := float(good) / maxf(1.0, float(good + bad))
	var tf := time_left / time_total
	var s := 1
	if tf > 0.25 or acc >= 0.85:
		s = 2
	if tf > 0.4 and acc >= 0.8:
		s = 3
	return s


# =============================================================================================
# Per-frame logic
# =============================================================================================
func _game_process(dt: float) -> void:
	time_left -= dt
	combo_t -= dt
	if combo_t <= 0.0:
		combo = 0
	_hint_t -= dt
	if _hint_t <= 0.0 and level >= 3:
		set_hud_text("")
	elif _hint_t <= 0.0:
		set_hud_text("")
	# spawning
	if auto_spawn:
		_spawn_t -= dt
		if _spawn_t <= 0.0:
			_spawn_t = _p_interval * randf_range(0.8, 1.2)
			if _alive_count() < _p_alive:
				_spawn_one()
	_update_balloons(dt)
	_collide(dt)
	if progress >= goal:
		_finish(_calc_stars())
	elif time_left <= 0.0:
		time_left = 0.0
		_end_level_by_time()


func _alive_count() -> int:
	var n := 0
	for b in balloons:
		if b.alive:
			n += 1
	return n


func _free_balloon() -> Balloon:
	for b in balloons:
		if not b.alive:
			return b
	return null


func _target_alive() -> bool:
	for b in balloons:
		if b.alive and b.kind == Kind.NORMAL and b.ci == mission_ci:
			return true
	return false


func _big_alive() -> bool:
	for b in balloons:
		if b.alive and b.kind == Kind.BIG:
			return true
	return false


func _pick_x(half: float) -> float:
	var best := 960.0
	var best_d := -1.0
	for i in 4:
		var x := 960.0 + randf_range(-half, half)
		var md := 1e9
		for b in balloons:
			if b.alive and b.pos.y > 600.0:
				md = minf(md, absf(b.pos.x - x))
		if md > best_d:
			best_d = md
			best = x
	return best


func _spawn_one() -> void:
	var kind := Kind.NORMAL
	var roll := randf()
	var young := 0.75 if age <= 5 else 1.0
	var p_big := 0.0 if level < 7 else (0.07 + 0.015 * (level - 7))
	var p_cloud := 0.0 if level < 5 else (0.08 + 0.012 * (level - 5)) * young
	var p_gold := 0.0 if level < 4 else 0.03
	var p_star := 0.0 if level < 2 else 0.08
	if roll < p_big and not _big_alive():
		kind = Kind.BIG
	elif roll < p_big + p_cloud:
		kind = Kind.CLOUD
	elif roll < p_big + p_cloud + p_gold:
		kind = Kind.GOLD
	elif roll < p_big + p_cloud + p_gold + p_star:
		kind = Kind.STAR
	var ci := randi() % _cols.size()
	if kind == Kind.NORMAL and mission_ci >= 0:
		if not _target_alive() or randf() < 0.42:
			ci = mission_ci
	var x := _pick_x(_p_xhalf)
	var r := _p_radius * randf_range(0.9, 1.1)
	var vel := _p_speed * randf_range(0.85, 1.15)
	var b := spawn_balloon(kind, ci, Vector2(x, 0), vel, r)
	if b == null:
		return
	b.pos.y = SCREEN.y + b.r * 1.5 + 30.0


## Places a balloon (also used by tests). Returns null if the pool is exhausted.
func spawn_balloon(kind: int, ci: int, pos: Vector2, vel: float, r := -1.0) -> Balloon:
	var b := _free_balloon()
	if b == null:
		return null
	b.alive = true
	b.kind = kind
	b.ci = ci
	b.pos = pos
	b.x0 = pos.x
	b.vel = vel
	b.r = _p_radius if r < 0.0 else r
	b.phase = randf() * TAU
	b.sway = _p_sway * randf_range(0.6, 1.2)
	b.sway_f = randf_range(0.7, 1.3)
	b.age = 0.0
	b.wob = 0.0
	b.cool = 0.0
	b.touch_l = 0.0
	b.touch_r = 0.0
	b.hover_y = -1.0
	b.hover_t = 0.0
	match kind:
		Kind.BIG:
			b.r = maxf(b.r * 1.75, 135.0)
			b.vel *= 0.8
			b.hover_y = 560.0
			b.x0 = clampf(pos.x, 640.0, 1280.0)
			b.sway *= 0.5
		Kind.CLOUD:
			b.r = maxf(b.r * 0.95, 70.0)
			b.vel *= 0.85
		Kind.GOLD:
			b.vel *= 1.15
		Kind.STAR:
			pass
	return b


func _update_balloons(dt: float) -> void:
	for b in balloons:
		if not b.alive:
			continue
		b.age += dt
		b.phase += b.sway_f * dt
		b.cool -= dt
		b.wob = maxf(0.0, b.wob - dt * 2.2)
		b.touch_l = maxf(0.0, b.touch_l - dt)
		b.touch_r = maxf(0.0, b.touch_r - dt)
		var v := b.vel
		if b.hover_y > 0.0:
			if b.pos.y <= b.hover_y:
				b.hover_t += dt
				v = 0.0
				b.pos.y = b.hover_y + sin(b.hover_t * 1.4) * 14.0
				if b.hover_t > 16.0:
					b.hover_y = -1.0
			else:
				v = lerpf(b.vel * 0.3, b.vel, clampf((b.pos.y - b.hover_y) / 250.0, 0.0, 1.0))
		b.pos.y -= v * dt
		b.pos.x = b.x0 + sin(b.phase) * b.sway
		if b.pos.y < -b.r * 3.0:
			b.alive = false


## Distance from point p to segment a-b.
func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _sample_input() -> void:
	for s in 2:
		var side := -1 if s == 0 else 1
		var c := hand_screen(side)
		_hand_prev[s] = _hand_cur[s] if _have_prev else c
		if (_hand_prev[s] as Vector2).distance_to(c) > 650.0:
			_hand_prev[s] = c  # tracking jump: don't sweep across the screen
		_hand_cur[s] = c
	_head_prev = _head_prev if _have_prev else body_screen(body.joint(KJ.HEAD))
	_have_prev = true


func _collide(_dt: float) -> void:
	_sample_input()
	var head := body_screen(body.joint(KJ.HEAD))
	var elb := [body_screen(body.joint(KJ.ELBOW_L)), body_screen(body.joint(KJ.ELBOW_R))]
	for b in balloons:
		if not b.alive:
			continue
		var hit_r := b.r * 1.15
		var hand_hit := [false, false]
		for s in 2:
			if _seg_dist(b.pos, _hand_prev[s], _hand_cur[s]) < hit_r + HIT_EXTRA_HAND:
				hand_hit[s] = true
		var other_hit := false
		if level >= 4 and b.kind != Kind.CLOUD and b.kind != Kind.BIG:
			if _seg_dist(b.pos, _head_prev, head) < hit_r + HIT_EXTRA_HEAD:
				other_hit = true
		if level >= 6 and b.kind != Kind.CLOUD and b.kind != Kind.BIG:
			for s in 2:
				if _seg_dist(b.pos, _elb_prev[s] if _elb_prev[s] != Vector2.ZERO else elb[s], elb[s]) < hit_r + HIT_EXTRA_ELBOW:
					other_hit = true
		var any_hand: bool = hand_hit[0] or hand_hit[1]
		match b.kind:
			Kind.NORMAL:
				if any_hand or other_hit:
					if mission_ci >= 0 and b.ci != mission_ci:
						_wrong_touch(b)
					else:
						_pop(b)
			Kind.STAR, Kind.GOLD:
				if any_hand or other_hit:
					_pop(b)
			Kind.CLOUD:
				if any_hand:
					_pop(b)
			Kind.BIG:
				if hand_hit[0]:
					b.touch_l = 0.9
					_glove_pulse[0] = 1.0
				if hand_hit[1]:
					b.touch_r = 0.9
					_glove_pulse[1] = 1.0
				if (hand_hit[0] or hand_hit[1]) and b.cool <= 0.0 and not (b.touch_l > 0.0 and b.touch_r > 0.0):
					b.cool = 0.5
					b.wob = 0.6
					play_sound("click", 0.7)
				if b.touch_l > 0.0 and b.touch_r > 0.0:
					_pop(b)
	_head_prev = head
	_elb_prev = elb


func _wrong_touch(b: Balloon) -> void:
	if b.cool > 0.0:
		return
	b.cool = 0.9
	b.wob = 1.0
	Audio.play_sfx("bump", -4.0)
	_add_floater("Başka renk!", b.pos + Vector2(0, -b.r), Color.WHITE, 44)


func _pop(b: Balloon) -> void:
	b.alive = false
	var col := Color(0.75, 0.78, 0.95)
	if b.kind == Kind.NORMAL or b.kind == Kind.BIG:
		col = _cols[b.ci]
	elif b.kind == Kind.STAR:
		col = Color("ff6fb5")
	elif b.kind == Kind.GOLD:
		col = Color("ffc928")
	if b.kind == Kind.CLOUD:
		_cloud_puff(b)
		return
	# combo bookkeeping
	combo += 1
	combo_t = 2.4
	var mult := 1 + mini(combo / 5, 3)
	var pts := 10
	var prog := 1
	var count := 26
	match b.kind:
		Kind.STAR:
			pts = 50
			prog = 2
			count = 40
		Kind.GOLD:
			pts = 150
			prog = 4
			count = 90
		Kind.BIG:
			pts = 60
			prog = 3
			count = 70
	pts *= mult if b.kind == Kind.NORMAL else 1
	add_score(pts)
	progress += prog
	good += 1
	# juicy feedback
	_burst(b.pos, col, count, 520.0 + b.r * 2.0)
	_add_ring(b.pos, col, b.r * 1.9)
	_add_floater("+%d" % pts, b.pos + Vector2(0, -b.r * 0.5), Color.WHITE if b.kind == Kind.NORMAL else UIStyle.YELLOW, 64 if b.kind == Kind.NORMAL else 84)
	var pitch := 1.0 + minf(combo, 8) * 0.035
	match b.kind:
		Kind.STAR:
			play_pop(pitch)
			Audio.play_sfx("star")
			_add_floater("Yıldız!", b.pos + Vector2(0, b.r * 0.6), UIStyle.PINK, 56)
		Kind.GOLD:
			play_pop(pitch)
			Audio.play_sfx("coin")
			Audio.play_sfx("star", -3.0)
			_add_floater("ALTIN!", b.pos + Vector2(0, b.r * 0.7), UIStyle.YELLOW, 90)
		Kind.BIG:
			play_pop(0.8)
			play_pop(1.0)
			_add_floater("Süper!", b.pos + Vector2(0, b.r * 0.6), UIStyle.GREEN, 80)
		_:
			play_pop(pitch)
	if b.kind == Kind.NORMAL:
		if combo == 5 or combo == 10 or combo == 15 or combo == 20:
			var words := {5: "Süper!", 10: "Harika!", 15: "Muhteşem!", 20: "Şahane!"}
			_add_floater("%s x%d" % [words[combo], mult], Vector2(960, 420), UIStyle.YELLOW, 100)
	if mission_ci >= 0 and b.kind == Kind.NORMAL:
		mission_hits += 1
		if mission_hits >= mission_need:
			_next_mission()
			Audio.play_sfx("star", -2.0)
			_add_floater("Yeni renk!", Vector2(960, 330), Color.WHITE, 70)
	_ghud.queue_redraw()


func _cloud_puff(b: Balloon) -> void:
	bad += 1
	combo = 0
	var lose := mini(5, score)
	if lose > 0:
		add_score(-lose)
	_burst(b.pos, Color(0.78, 0.8, 0.95), 16, 260.0)
	_add_ring(b.pos, Color(0.8, 0.82, 0.95), b.r * 1.5)
	_add_floater("Puf!", b.pos + Vector2(0, -b.r * 0.4), Color(0.85, 0.88, 1.0), 64)
	play_sound_stream(Art.puff(), 1.0, -2.0)


# =============================================================================================
# Effects
# =============================================================================================
func _spawn_part(p: Vector2, v: Vector2, c: Color, life: float) -> void:
	var i := _pi
	_pi = (_pi + 1) % MAX_PARTS
	_ppos[i] = p
	_pvel[i] = v
	_prot[i] = randf() * TAU
	_pspin[i] = randf_range(-12.0, 12.0)
	_plife[i] = life
	_pmax[i] = life
	_psize[i] = randf_range(7.0, 15.0)
	_pcol[i] = c


func _burst(p: Vector2, c: Color, n: int, speed: float) -> void:
	var palette := [c, c.lightened(0.35), c.darkened(0.15), Color.WHITE, Color("ffe14d")]
	for i in n:
		var a := randf() * TAU
		var s := speed * randf_range(0.25, 1.0)
		var col: Color = palette[randi() % palette.size()] if i % 3 != 0 else c
		_spawn_part(p, Vector2(cos(a), sin(a)) * s + Vector2(0, -80), col, randf_range(0.7, 1.35))


func _add_ring(p: Vector2, c: Color, r_max: float) -> void:
	var i := _ri
	_ri = (_ri + 1) % MAX_RINGS
	_rpos[i] = p
	_rt[i] = 0.35
	_rcol[i] = c
	_rmax[i] = r_max


func _add_floater(t: String, p: Vector2, c: Color, size: int) -> void:
	var i := _fi
	_fi = (_fi + 1) % MAX_FLOATERS
	_ftext[i] = t
	_fpos[i] = p
	_ft[i] = 1.1
	_fcol[i] = c
	_fsize[i] = size


func play_pop(pitch := 1.0) -> void:
	play_sound_stream(Art.pop(randi() % 3), pitch, 0.0)


func play_sound(sfx: String, pitch := 1.0) -> void:
	Audio.play_sfx(sfx, -3.0)


func play_sound_stream(s: AudioStream, pitch: float, db: float) -> void:
	var p := _players[_pnext]
	_pnext = (_pnext + 1) % _players.size()
	p.stream = s
	p.pitch_scale = pitch * randf_range(0.97, 1.03)
	p.volume_db = db
	p.play()


# =============================================================================================
# Visual update (runs also during countdown / result screen)
# =============================================================================================
func _process(dt: float) -> void:
	super._process(dt)
	_time += dt
	# gloves follow the hands softly
	for s in 2:
		var target: Vector2 = hand_screen(-1 if s == 0 else 1)
		_glove[s] = (_glove[s] as Vector2).lerp(target, 1.0 - exp(-22.0 * dt))
		_glove_pulse[s] = maxf(0.0, _glove_pulse[s] - dt * 3.0)
	# particles
	for i in MAX_PARTS:
		var l := _plife[i]
		if l > 0.0:
			_plife[i] = l - dt
			var v := _pvel[i]
			v.y += 1100.0 * dt
			v *= 1.0 - minf(1.0, 1.8 * dt)
			_pvel[i] = v
			_ppos[i] += v * dt
			_prot[i] += _pspin[i] * dt
	for i in MAX_RINGS:
		if _rt[i] > 0.0:
			_rt[i] -= dt
	for i in MAX_FLOATERS:
		if _ft[i] > 0.0:
			_ft[i] -= dt
			_fpos[i] += Vector2(0, -90.0 * dt)
	for c in _clouds:
		c.position.x += float(c.get_meta("spd")) * dt
		if c.position.x > 2100.0:
			c.position.x = -450.0
	_rays.rotation += dt * 0.12
	_wheel.rotation += dt * 0.1
	_sil.queue_redraw()
	_field.queue_redraw()
	_gloves.queue_redraw()
	_ghud.queue_redraw()


# =============================================================================================
# Drawing: field (balloons, confetti, rings, floaters)
# =============================================================================================
func _draw_field() -> void:
	var f := _field
	var body_tex := Art.body()
	var shine_tex := Art.shine()
	for b in balloons:
		if b.alive:
			_draw_balloon(f, b, body_tex, shine_tex)
	f.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for i in MAX_RINGS:
		var t := _rt[i]
		if t > 0.0:
			var k := 1.0 - t / 0.35
			var c := _rcol[i]
			c.a = t / 0.35 * 0.8
			f.draw_arc(_rpos[i], _rmax[i] * (0.35 + 0.65 * k), 0.0, TAU, 36, c, 14.0 * (1.0 - k) + 2.0, true)
	for i in MAX_PARTS:
		var l := _plife[i]
		if l > 0.0:
			var c := _pcol[i]
			c.a = clampf(l / 0.4, 0.0, 1.0)
			var fl := maxf(0.2, absf(cos(_prot[i] * 0.7 + float(i))))
			f.draw_set_transform(_ppos[i], _prot[i], Vector2(1.0, fl))
			var sz := _psize[i]
			f.draw_rect(Rect2(-sz, -sz * 0.5, sz * 2.0, sz), c)
	f.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for i in MAX_FLOATERS:
		var t := _ft[i]
		if t > 0.0:
			var a := clampf(t / 0.35, 0.0, 1.0)
			var sc := 1.0 + 0.25 * clampf((t - 0.85) / 0.25, 0.0, 1.0)
			var fs := int(_fsize[i] * sc)
			var pos: Vector2 = _fpos[i] - Vector2(300, -fs * 0.35)
			var col := _fcol[i]
			col.a = a
			var oc := UIStyle.INK
			oc.a = a
			f.draw_string_outline(_font, pos, _ftext[i], HORIZONTAL_ALIGNMENT_CENTER, 600, fs, 14, oc)
			f.draw_string(_font, pos, _ftext[i], HORIZONTAL_ALIGNMENT_CENTER, 600, fs, col)


func _balloon_color(b: Balloon) -> Color:
	match b.kind:
		Kind.STAR:
			return Color("ff6fb5")
		Kind.GOLD:
			var s := 0.5 + 0.5 * sin(_time * 5.0)
			return Color("ffc21f").lerp(Color("fff08a"), s * 0.6)
		_:
			return _cols[b.ci]


func _draw_balloon(f: Node2D, b: Balloon, body_tex: Texture2D, shine_tex: Texture2D) -> void:
	var k := b.r / 100.0
	var rot := sin(b.phase * 1.1 + b.age * 0.3) * 0.07 + sin(b.age * 26.0) * 0.14 * b.wob
	if b.kind == Kind.CLOUD:
		_draw_cloud_balloon(f, b, rot)
		return
	if b.kind == Kind.GOLD:
		var gc := Color(1.0, 0.85, 0.3, 0.45 + 0.15 * sin(_time * 6.0))
		f.draw_set_transform(b.pos, 0.0, Vector2.ONE)
		f.draw_texture_rect(Art.glow(), Rect2(Vector2(-3.0, -3.0) * b.r, Vector2(6.0, 6.0) * b.r), false, gc)
	f.draw_set_transform(b.pos, rot, Vector2.ONE)
	# string
	var s0 := Vector2(0.0, 146.0 * k)
	var sw := sin(b.phase * 1.7)
	var pts := PackedVector2Array([
		s0, s0 + Vector2(sw * 9.0 * k, 55.0 * k), s0 + Vector2(-sw * 12.0 * k, 110.0 * k),
		s0 + Vector2(sw * 8.0 * k, 165.0 * k)])
	f.draw_polyline(pts, Color(1, 1, 1, 0.85), 3.5, true)
	var rect := Rect2(Vector2(-Art.BODY_CX, -Art.BODY_CY) * k, Vector2(Art.BODY_W, Art.BODY_H) * k)
	var col := _balloon_color(b)
	f.draw_texture_rect(body_tex, rect, false, col)
	f.draw_texture_rect(shine_tex, rect, false, Color(1, 1, 1, 0.95))
	# decals
	if b.kind == Kind.STAR or b.kind == Kind.GOLD:
		var sc := b.r * (0.5 + 0.04 * sin(_time * 7.0))
		f.draw_set_transform(b.pos + Vector2(0, -b.r * 0.05).rotated(rot), rot, Vector2(sc, sc))
		f.draw_colored_polygon(_star_poly, Color(1, 1, 1, 0.95) if b.kind == Kind.STAR else Color(1, 0.98, 0.8, 0.95))
	if b.kind == Kind.GOLD:
		for i in 4:
			var a := _time * 2.0 + i * TAU / 4.0
			var p := b.pos + Vector2(cos(a), sin(a)) * b.r * 1.45
			var ss := b.r * (0.16 + 0.07 * sin(_time * 9.0 + i))
			f.draw_set_transform(p, a, Vector2(ss, ss))
			f.draw_colored_polygon(_star_poly, Color(1, 1, 0.7, 0.95))
	if b.kind == Kind.BIG:
		f.draw_set_transform(b.pos, rot, Vector2.ONE)
		for s in 2:
			var side := -1.0 if s == 0 else 1.0
			var on := (b.touch_l if s == 0 else b.touch_r) > 0.0
			var tint := UIStyle.BLUE if s == 0 else UIStyle.ORANGE
			var c := Vector2(side * b.r * 0.4, b.r * 0.05)
			var rr := b.r * 0.3
			f.draw_circle(c, rr + 6.0, UIStyle.INK)
			f.draw_circle(c, rr, UIStyle.GREEN if on else tint)
			# mitten icon (same look as the gloves)
			f.draw_circle(c + Vector2(-side * rr * 0.62, 0.0), rr * 0.26, Color.WHITE)
			f.draw_circle(c, rr * 0.56, Color.WHITE)


func _draw_cloud_balloon(f: Node2D, b: Balloon, rot: float) -> void:
	var w := b.r * 2.7
	var h := w * 200.0 / 300.0
	var bob := sin(b.phase * 2.0) * 6.0
	f.draw_set_transform(b.pos + Vector2(0, bob), rot, Vector2.ONE)
	f.draw_texture_rect(Art.cloud(), Rect2(-w * 0.5, -h * 0.5, w, h), false, Color(0.55, 0.58, 0.80))
	# sleepy face
	var ec := Color(0.12, 0.12, 0.35)
	f.draw_arc(Vector2(-b.r * 0.38, b.r * 0.1), b.r * 0.15, 0.2, PI - 0.2, 10, ec, 6.0, true)
	f.draw_arc(Vector2(b.r * 0.38, b.r * 0.1), b.r * 0.15, 0.2, PI - 0.2, 10, ec, 6.0, true)
	f.draw_circle(Vector2(0, b.r * 0.38), b.r * 0.08, ec)
	# "don't touch" sign
	var sp := Vector2(b.r * 0.85, -b.r * 0.55)
	f.draw_circle(sp, b.r * 0.34, Color.WHITE)
	f.draw_arc(sp, b.r * 0.27, 0.0, TAU, 24, UIStyle.RED, 9.0, true)
	f.draw_line(sp + Vector2(-0.19, 0.19) * b.r, sp + Vector2(0.19, -0.19) * b.r, UIStyle.RED, 9.0, true)


# =============================================================================================
# Drawing: gloves + silhouette
# =============================================================================================
func _draw_gloves() -> void:
	var g := _gloves
	var t := Art.glow()
	for s in 2:
		var side := -1.0 if s == 0 else 1.0
		var p: Vector2 = _glove[s]
		var tint := UIStyle.BLUE if s == 0 else UIStyle.ORANGE
		var pulse: float = _glove_pulse[s]
		g.draw_texture_rect(t, Rect2(p - Vector2(130, 130), Vector2(260, 260)), false, Color(tint.r, tint.g, tint.b, 0.55 + 0.3 * pulse))
		# cuff
		g.draw_rect(Rect2(p + Vector2(-34, 38), Vector2(68, 34)), UIStyle.INK)
		g.draw_rect(Rect2(p + Vector2(-29, 41), Vector2(58, 28)), tint)
		# mitten: thumb, palm
		g.draw_circle(p + Vector2(-side * 46, -4), 25.0, UIStyle.INK)
		g.draw_circle(p + Vector2(-side * 46, -4), 20.0, Color.WHITE)
		g.draw_circle(p, 58.0 + 6.0 * pulse, UIStyle.INK)
		g.draw_circle(p, 52.0 + 6.0 * pulse, Color.WHITE)
		g.draw_circle(p + Vector2(side * 10, -12), 36.0, Color(0.93, 0.96, 1.0))
		g.draw_arc(p, 46.0, 0.0, TAU, 32, tint, 7.0, true)
		g.draw_circle(p + Vector2(-side * 20, -22), 9.0, Color(1, 1, 1, 0.9))


func _draw_silhouette() -> void:
	if not body.tracked:
		return
	var s := _sil
	var col := Color(0.16, 0.2, 0.6, 0.26)
	var chains := [
		[KJ.HIP_L, KJ.KNEE_L, KJ.ANKLE_L], [KJ.HIP_R, KJ.KNEE_R, KJ.ANKLE_R],
		[KJ.SHOULDER_L, KJ.ELBOW_L, KJ.WRIST_L, KJ.HAND_L], [KJ.SHOULDER_R, KJ.ELBOW_R, KJ.WRIST_R, KJ.HAND_R],
	]
	var w := 0.075 * maxf(body.height, 0.8) * (SCREEN.y / (maxf(body.height, 0.8) * 1.3))
	for ch: Array in chains:
		var pts := PackedVector2Array()
		for j: int in ch:
			pts.append(body_screen(body.joint(j)))
		s.draw_polyline(pts, col, w, true)
	var torso := PackedVector2Array([
		body_screen(body.joint(KJ.SHOULDER_L)), body_screen(body.joint(KJ.SHOULDER_R)),
		body_screen(body.joint(KJ.HIP_R)), body_screen(body.joint(KJ.HIP_L))])
	s.draw_colored_polygon(torso, col)
	var head := body_screen(body.joint(KJ.HEAD))
	s.draw_circle(head, w * 1.05, col)


# =============================================================================================
# Drawing: HUD (progress, time, mission)
# =============================================================================================
func _draw_hud() -> void:
	var h := _ghud
	var body_tex := Art.body()
	# progress pill
	h.draw_style_box(_pill, Rect2(40, 118, 430, 68))
	_icon_balloon(h, Vector2(82, 152), 26.0, UIStyle.PINK)
	var frac := clampf(float(progress) / maxf(1.0, float(goal)), 0.0, 1.0)
	h.draw_rect(Rect2(122, 135, 190, 34), Color(1, 1, 1, 0.25))
	h.draw_rect(Rect2(122, 135, 190.0 * frac, 34), UIStyle.GREEN)
	h.draw_string_outline(_font, Vector2(318, 168), "%d/%d" % [mini(progress, goal), goal], HORIZONTAL_ALIGNMENT_LEFT, 150, 50, 10, UIStyle.INK)
	h.draw_string(_font, Vector2(318, 168), "%d/%d" % [mini(progress, goal), goal], HORIZONTAL_ALIGNMENT_LEFT, 150, 50, Color.WHITE)
	# time pill
	h.draw_style_box(_pill, Rect2(40, 196, 430, 68))
	var tf := clampf(time_left / maxf(1.0, time_total), 0.0, 1.0)
	var low := time_left < 12.0
	h.draw_circle(Vector2(82, 230), 25.0, UIStyle.INK)
	h.draw_circle(Vector2(82, 230), 21.0, Color.WHITE)
	h.draw_arc(Vector2(82, 230), 21.0, -PI / 2.0, -PI / 2.0 + TAU * tf, 24, UIStyle.BLUE if not low else UIStyle.RED, 10.0, true)
	h.draw_rect(Rect2(122, 213, 190, 34), Color(1, 1, 1, 0.25))
	h.draw_rect(Rect2(122, 213, 190.0 * tf, 34), UIStyle.YELLOW if not low else UIStyle.ORANGE)
	var secs := "%d" % int(ceil(time_left))
	h.draw_string_outline(_font, Vector2(318, 246), secs, HORIZONTAL_ALIGNMENT_LEFT, 150, 50, 10, UIStyle.INK)
	h.draw_string(_font, Vector2(318, 246), secs, HORIZONTAL_ALIGNMENT_LEFT, 150, 50, Color.WHITE)
	# combo
	if combo >= 3:
		var cs := "x%d" % (1 + mini(combo / 5, 3))
		if combo >= 5:
			h.draw_string_outline(_font, Vector2(1500, 150), "Kombo %s" % cs, HORIZONTAL_ALIGNMENT_RIGHT, 380, 56, 12, UIStyle.INK)
			h.draw_string(_font, Vector2(1500, 150), "Kombo %s" % cs, HORIZONTAL_ALIGNMENT_RIGHT, 380, 56, UIStyle.YELLOW)
	# mission
	if mission_ci >= 0:
		var c := _cols[mission_ci]
		var r := Rect2(690, 118, 540, 150)
		h.draw_style_box(UIStyle.panel(Color(1, 1, 1, 0.82), 44, 8, c), r)
		_icon_balloon(h, Vector2(762, 190), 52.0, c)
		h.draw_string_outline(_font, Vector2(820, 218), _col_names[mission_ci], HORIZONTAL_ALIGNMENT_CENTER, 380, 96, 18, UIStyle.INK)
		h.draw_string(_font, Vector2(820, 218), _col_names[mission_ci], HORIZONTAL_ALIGNMENT_CENTER, 380, 96, c.darkened(0.1))
		for i in mission_need:
			var dc := UIStyle.GREEN if i < mission_hits else Color(0.7, 0.72, 0.85)
			h.draw_circle(Vector2(1010.0 + (i - (mission_need - 1) * 0.5) * 40.0, 250.0), 12.0, UIStyle.INK)
			h.draw_circle(Vector2(1010.0 + (i - (mission_need - 1) * 0.5) * 40.0, 250.0), 9.0, dc)
	if body_tex == null:
		return


## Small flat balloon icon for the HUD (uses the same shaded textures).
func _icon_balloon(h: Node2D, c: Vector2, r: float, col: Color) -> void:
	var k := r / 100.0
	var rect := Rect2(c + Vector2(-Art.BODY_CX, -Art.BODY_CY) * k, Vector2(Art.BODY_W, Art.BODY_H) * k)
	h.draw_texture_rect(Art.body(), rect, false, col)
	h.draw_texture_rect(Art.shine(), rect, false, Color(1, 1, 1, 0.95))


# =============================================================================================
# Drawing: static background
# =============================================================================================
func _hill_y(x: float, base: float, a1: float, f1: float, p1: float, a2: float, f2: float) -> float:
	return base + a1 * sin(x * f1 + p1) + a2 * sin(x * f2 + p1 * 2.3)


func _hill_poly(base: float, a1: float, f1: float, p1: float, a2: float, f2: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var x := -20.0
	while x <= 1940.0:
		pts.append(Vector2(x, _hill_y(x, base, a1, f1, p1, a2, f2)))
		x += 30.0
	pts.append(Vector2(1940, 1100))
	pts.append(Vector2(-20, 1100))
	return pts


func _draw_sky() -> void:
	if _sky == null:
		var g := Gradient.new()
		g.colors = PackedColorArray([Color("2f9bff"), Color("7ccbff"), Color("cdeeff")])
		g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
		_sky = GradientTexture2D.new()
		_sky.gradient = g
		_sky.fill_from = Vector2(0, 0)
		_sky.fill_to = Vector2(0, 1)
		_sky.width = 8
		_sky.height = 256
	_bg.draw_texture_rect(_sky, Rect2(0, 0, 1920, 1080), false)
	# sun glow + disc
	_bg.draw_texture_rect(Art.glow(), Rect2(1620 - 380, 190 - 380, 760, 760), false, Color(1, 0.95, 0.6, 0.75))
	_bg.draw_circle(Vector2(1620, 190), 100, Color("ffd23c"))
	_bg.draw_circle(Vector2(1620, 190), 86, Color("ffe873"))
	_bg.draw_circle(Vector2(1620, 190), 62, Color("fff3b0"))


func _draw_rays() -> void:
	for i in 14:
		var a := i * TAU / 14.0
		var p0 := Vector2(cos(a), sin(a)) * 118.0
		var p1 := Vector2(cos(a - 0.1), sin(a - 0.1)) * 230.0
		var p2 := Vector2(cos(a + 0.1), sin(a + 0.1)) * 230.0
		_rays.draw_colored_polygon(PackedVector2Array([p0, p1, p2]), Color(1, 0.93, 0.5, 0.32))


func _draw_wheel() -> void:
	var w := _wheel
	var r := 190.0
	var rim := Color("ff7aa8")
	for i in 12:
		var a := i * TAU / 12.0
		var p := Vector2(cos(a), sin(a)) * r
		w.draw_line(Vector2.ZERO, p, Color(1, 1, 1, 0.9), 5.0, true)
	w.draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, rim, 10.0, true)
	w.draw_arc(Vector2.ZERO, r * 0.55, 0.0, TAU, 36, Color(1, 1, 1, 0.85), 5.0, true)
	var gc: PackedColorArray = [Color("ffd23c"), Color("3fa9f5"), Color("3ddc84"), Color("9b5de5")]
	for i in 12:
		var a := i * TAU / 12.0
		var p := Vector2(cos(a), sin(a)) * r
		w.draw_circle(p, 24.0, UIStyle.INK)
		w.draw_circle(p, 20.0, gc[i % 4])
	w.draw_circle(Vector2.ZERO, 22.0, UIStyle.INK)
	w.draw_circle(Vector2.ZERO, 16.0, Color("ffd23c"))


func _draw_hills() -> void:
	var h := _hills
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	# far hills
	h.draw_colored_polygon(_hill_poly(700, 36, 0.0045, 0.5, 18, 0.011), Color("8fdc9a"))
	# wheel legs (in front of the far hills' back, behind them visually)
	h.draw_line(Vector2(1290, 560), Vector2(1190, 760), Color("fff6e0"), 10.0, true)
	h.draw_line(Vector2(1290, 560), Vector2(1390, 760), Color("fff6e0"), 10.0, true)
	# circus tent
	var tx := 420.0
	var ty := _hill_y(tx, 700, 36, 0.0045, 0.5, 18, 0.011) + 30.0
	var tw := 150.0
	for i in 6:
		var x0 := tx - tw + i * tw / 3.0
		var x1 := x0 + tw / 3.0
		var c := Color("ff5d5d") if i % 2 == 0 else Color("fff6e0")
		h.draw_colored_polygon(PackedVector2Array([Vector2(tx, ty - 230), Vector2(x0, ty - 110), Vector2(x1, ty - 110)]), c)
		h.draw_rect(Rect2(x0, ty - 110, tw / 3.0, 110), c.darkened(0.04))
	h.draw_colored_polygon(PackedVector2Array([Vector2(tx - 28, ty), Vector2(tx, ty - 70), Vector2(tx + 28, ty)]), Color("5a3b7a"))
	h.draw_line(Vector2(tx, ty - 230), Vector2(tx, ty - 290), Color("fff6e0"), 5.0, true)
	h.draw_colored_polygon(PackedVector2Array([Vector2(tx, ty - 290), Vector2(tx + 54, ty - 272), Vector2(tx, ty - 254)]), Color("ffd23c"))
	# middle + near hills
	h.draw_colored_polygon(_hill_poly(830, 34, 0.0031, 2.0, 14, 0.009), Color("55cc6e"))
	h.draw_colored_polygon(_hill_poly(960, 28, 0.0042, 4.1, 12, 0.012), Color("36b85a"))
	h.draw_rect(Rect2(0, 1030, 1920, 60), Color("2ca24f"))
	# flowers
	var fc: PackedColorArray = [Color("ff6fb5"), Color("ffd23c"), Color.WHITE, Color("ff8a3d")]
	for i in 60:
		var fx := rng.randf_range(0, 1920)
		var fy := rng.randf_range(985, 1070)
		h.draw_circle(Vector2(fx, fy), 9.0, fc[i % 4])
		h.draw_circle(Vector2(fx, fy), 3.5, Color("ffe873") if i % 4 != 1 else Color("ff8a3d"))
	# bunting
	var flags: PackedColorArray = [Color("ff5d5d"), Color("ffd23c"), Color("3fa9f5"), Color("3ddc84"), Color("a45cf0"), Color("ff8a3d")]
	for seg in 3:
		var x0 := seg * 640.0
		var prev := Vector2(x0, 4)
		var n := 8
		for i in range(1, n + 1):
			var u := float(i) / n
			var p := Vector2(x0 + 640.0 * u, 4 + 46.0 * sin(u * PI))
			h.draw_line(prev, p, Color(1, 1, 1, 0.85), 3.0, true)
			var mid := (prev + p) * 0.5
			h.draw_colored_polygon(PackedVector2Array([mid + Vector2(-20, -2), mid + Vector2(20, -2), mid + Vector2(0, 40)]), flags[(i + seg) % 6])
			prev = p
