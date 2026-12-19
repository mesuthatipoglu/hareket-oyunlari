class_name DanceCardTrack
extends Control
## The rhythm strip at the bottom: dance cards scroll to the "now" line, plus the 2D effects
## (feedback words, sparks). Everything is drawn in one _draw() call; sparks/feedback are pooled.

const NOW_X := 340.0
const BAR_Y := 790.0
const BAR_H := 262.0
const CARD_W := 214.0
const CARD_H := 246.0
const PX_PER_BEAT := 230.0
const MAX_SPARKS := 72
const MAX_FB := 6

var cards: Array[Dictionary] = []
var song_t := 0.0
var px_per_sec := 460.0
var band_half := 300.0
var beat_pulse := 0.0
var beat_len := 0.5
var beat_offset := 0.0
var streak := 0
var flash_ok := 0.0
var _styles := {}
var _inner: StyleBoxFlat
var _bar: StyleBoxFlat
var _font: Font
var _spark_pos := PackedVector2Array()
var _spark_vel := PackedVector2Array()
var _spark_life := PackedFloat32Array()
var _spark_col := PackedColorArray()
var _spark_sz := PackedFloat32Array()
var _next_spark := 0
var _fb: Array[Dictionary] = []
var _next_fb := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_font = UIStyle.bold_font()
	for m: String in DanceData.MOVES:
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(34)
		sb.corner_detail = 8
		sb.set_border_width_all(8)
		sb.anti_aliasing = true
		sb.shadow_size = 10
		sb.shadow_color = Color(0, 0, 0, 0.35)
		sb.shadow_offset = Vector2(0, 6)
		_styles[m] = sb
	_inner = StyleBoxFlat.new()
	_inner.bg_color = Color(UIStyle.INK, 0.42)
	_inner.set_corner_radius_all(24)
	_inner.corner_detail = 6
	_bar = StyleBoxFlat.new()
	_bar.bg_color = Color(0.06, 0.03, 0.16, 0.74)
	_bar.set_corner_radius_all(40)
	_bar.corner_detail = 8
	_bar.set_border_width_all(5)
	_bar.border_color = Color(1, 1, 1, 0.35)
	_bar.anti_aliasing = true
	_spark_pos.resize(MAX_SPARKS)
	_spark_vel.resize(MAX_SPARKS)
	_spark_life.resize(MAX_SPARKS)
	_spark_col.resize(MAX_SPARKS)
	_spark_sz.resize(MAX_SPARKS)
	for i in MAX_FB:
		_fb.append({"text": "", "col": Color.WHITE, "pos": Vector2.ZERO, "t": 9.0, "size": 90})


func reset() -> void:
	for i in MAX_SPARKS:
		_spark_life[i] = 0.0
	for f in _fb:
		f["t"] = 9.0
	streak = 0


func feedback(text: String, col: Color, pos: Vector2, size := 96) -> void:
	var f := _fb[_next_fb]
	_next_fb = (_next_fb + 1) % MAX_FB
	f["text"] = text
	f["col"] = col
	f["pos"] = pos
	f["t"] = 0.0
	f["size"] = size


func burst(pos: Vector2, col: Color, n := 18) -> void:
	for i in n:
		var k := _next_spark
		_next_spark = (_next_spark + 1) % MAX_SPARKS
		var a := randf() * TAU
		var sp := randf_range(180.0, 620.0)
		_spark_pos[k] = pos
		_spark_vel[k] = Vector2(cos(a), sin(a)) * sp
		_spark_life[k] = randf_range(0.5, 0.95)
		_spark_col[k] = col.lerp(Color.WHITE, randf() * 0.5)
		_spark_sz[k] = randf_range(7.0, 15.0)


func _process(dt: float) -> void:
	for i in MAX_SPARKS:
		if _spark_life[i] > 0.0:
			_spark_life[i] -= dt
			_spark_vel[i].y += 900.0 * dt
			_spark_pos[i] += _spark_vel[i] * dt
	for f in _fb:
		if f["t"] < 2.0:
			f["t"] += dt
	flash_ok = maxf(0.0, flash_ok - dt * 2.5)
	queue_redraw()


func _draw() -> void:
	var cy := BAR_Y + BAR_H * 0.5
	draw_style_box(_bar, Rect2(24, BAR_Y, 1872, BAR_H))
	# timing band: how early/late you may be
	var band := Rect2(NOW_X - band_half, BAR_Y + 14, band_half * 2.0, BAR_H - 28)
	draw_rect(band, Color(1, 1, 1, 0.10 + 0.05 * beat_pulse))
	draw_rect(Rect2(band.position.x, band.position.y, 4, band.size.y), Color(1, 1, 1, 0.25))
	draw_rect(Rect2(band.end.x - 4, band.position.y, 4, band.size.y), Color(1, 1, 1, 0.25))
	# beat dots
	var n0 := int(ceil((song_t - beat_offset - (NOW_X - 40.0) / px_per_sec) / beat_len))
	for n in range(n0, n0 + 16):
		var x := NOW_X + (beat_offset + n * beat_len - song_t) * px_per_sec
		if x > 1880.0:
			break
		if x > 60.0:
			draw_circle(Vector2(x, BAR_Y + BAR_H - 16), 6.0, Color(1, 1, 1, 0.55))
	# cards (only the visible ones are touched)
	var first := _first_visible()
	var next_pending := -1
	for i in range(first, cards.size()):
		var c := cards[i]
		var x := NOW_X + (float(c["time"]) - song_t) * px_per_sec
		if x > 2020.0:
			break
		if int(c["state"]) == 0 and next_pending < 0:
			next_pending = i
		_draw_card(c, x, cy, i == next_pending)
	# now frame
	var pulse := 1.0 + 0.06 * beat_pulse
	var fw := (CARD_W + 26.0) * pulse
	var fh := (CARD_H + 26.0) * pulse
	var fr := Rect2(NOW_X - fw * 0.5, cy - fh * 0.5, fw, fh)
	var ok_col := Color("7dffb0")
	var fcol := Color(1, 1, 1, 0.95).lerp(ok_col, clampf(flash_ok, 0.0, 1.0))
	_rounded_outline(fr, 38.0, Color(UIStyle.INK, 0.8), 16.0)
	_rounded_outline(fr, 38.0, fcol, 8.0)
	# sparks
	for i in MAX_SPARKS:
		var l := _spark_life[i]
		if l > 0.0:
			var col := _spark_col[i]
			col.a = clampf(l * 2.0, 0.0, 1.0)
			draw_circle(_spark_pos[i], _spark_sz[i] * clampf(l + 0.3, 0.3, 1.0), col)
	# feedback words
	for f in _fb:
		var t: float = f["t"]
		if t >= 1.1:
			continue
		var pop := 1.0 + 0.45 * maxf(0.0, 1.0 - t * 6.0)
		var fs := int(float(f["size"]) * pop)
		var col: Color = f["col"]
		col.a = clampf((1.1 - t) * 3.0, 0.0, 1.0)
		var pos: Vector2 = f["pos"] + Vector2(0, -t * 70.0)
		var txt: String = f["text"]
		var w := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
		var o := Color(UIStyle.INK, col.a)
		draw_string_outline(_font, pos + Vector2(-w * 0.5, 0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 16, o)
		draw_string(_font, pos + Vector2(-w * 0.5, 0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	if streak >= 3:
		var st := "Seri x%d" % streak
		var w2 := _font.get_string_size(st, HORIZONTAL_ALIGNMENT_CENTER, -1, 54).x
		draw_string_outline(_font, Vector2(NOW_X - w2 * 0.5, BAR_Y - 14), st, HORIZONTAL_ALIGNMENT_LEFT, -1, 54, 12, UIStyle.INK)
		draw_string(_font, Vector2(NOW_X - w2 * 0.5, BAR_Y - 14), st, HORIZONTAL_ALIGNMENT_LEFT, -1, 54, UIStyle.YELLOW)


func _first_visible() -> int:
	# cards are sorted by time; skip those far left of the line
	var lo := 0
	var hi := cards.size()
	var limit := song_t - (NOW_X + CARD_W) / px_per_sec
	while lo < hi:
		var mid := (lo + hi) >> 1
		if float(cards[mid]["time"]) < limit:
			lo = mid + 1
		else:
			hi = mid
	return lo


func _rounded_outline(r: Rect2, rad: float, col: Color, w: float) -> void:
	var pts := PackedVector2Array()
	var corners := [r.position + Vector2(rad, rad), Vector2(r.end.x - rad, r.position.y + rad),
		r.end - Vector2(rad, rad), Vector2(r.position.x + rad, r.end.y - rad)]
	for k in 4:
		for j in 7:
			var a := PI + k * PI * 0.5 + j * PI * 0.5 / 6.0
			pts.append(corners[k] + Vector2(cos(a), sin(a)) * rad)
	pts.append(pts[0])
	draw_polyline(pts, col, w, true)


func _draw_card(c: Dictionary, x: float, cy: float, is_next: bool) -> void:
	var m: String = c["move"]
	var st: int = c["state"]
	var info: Dictionary = DanceData.MOVES[m]
	var col: Color = info["color"]
	var alpha := 1.0
	var sc := 1.0
	var dist := x - NOW_X
	if st == 1 or st == 2:
		var since := song_t - float(c["t_res"])
		alpha = clampf(1.0 - (maxf(0.0, song_t - float(c["time"])) * 2.2), 0.0, 1.0)
		sc = 1.0 + 0.12 * clampf(1.0 - since * 4.0, 0.0, 1.0)
	elif st == 3:
		alpha = clampf((x - 70.0) / 120.0, 0.0, 0.85)
		col = col.lerp(Color(0.5, 0.5, 0.68), 0.8)
	elif dist < -40.0:
		alpha = clampf(1.0 + dist / 140.0, 0.0, 1.0)
	if is_next and st == 0:
		sc = 1.0 + 0.04 * beat_pulse + clampf(1.0 - maxf(0.0, dist) / 500.0, 0.0, 1.0) * 0.06
	if alpha <= 0.01:
		return
	var w := CARD_W * sc
	var h := CARD_H * sc
	var r := Rect2(x - w * 0.5, cy - h * 0.5, w, h)
	var sb: StyleBoxFlat = _styles[m]
	sb.bg_color = Color(col, alpha)
	var bc := Color.WHITE
	if st == 1:
		bc = Color("fff27a")
	elif st == 2:
		bc = Color("b9ffd0")
	sb.border_color = Color(bc, alpha)
	sb.shadow_color = Color(0, 0, 0, 0.35 * alpha)
	draw_style_box(sb, r)
	_inner.bg_color = Color(UIStyle.INK, 0.40 * alpha)
	draw_style_box(_inner, Rect2(r.position + Vector2(14, 14) * sc, Vector2(w - 28 * sc, h * 0.70)))
	var fc := r.position + Vector2(w * 0.5, 14 * sc + h * 0.70 * 0.5 + 6 * sc)
	var ph := fmod(song_t / beat_len, 1.0)
	DancePoseIcon.draw_figure(self, m, fc, 70.0 * sc, Color(1, 1, 1, alpha), Color(UIStyle.INK, alpha), ph)
	# name
	var txt: String = info["name"]
	var fs := 34
	var tw := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
	if tw > w - 20.0:
		fs = int(fs * (w - 20.0) / tw)
		tw = _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
	var tp := Vector2(r.position.x + (w - tw) * 0.5, r.end.y - 20 * sc)
	draw_string_outline(_font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 9, Color(UIStyle.INK, alpha))
	draw_string(_font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, alpha))
	if st == 1 or st == 2:
		var sc2 := r.position + Vector2(w - 24 * sc, 24 * sc)
		draw_circle(sc2, 30.0 * sc, Color(UIStyle.GREEN, alpha))
		draw_polyline(PackedVector2Array([sc2 + Vector2(-13, 0) * sc, sc2 + Vector2(-3, 11) * sc, sc2 + Vector2(15, -11) * sc]),
			Color(1, 1, 1, alpha), 8.0 * sc, true)
