class_name DancePoseIcon
extends RefCounted
## Draws a clear stick-figure pictogram of a dance move on any CanvasItem.
## The figure is shown in mirror view: the child's right arm is on the right of the screen.
## Unit space: x -1..1, y -1.15 (above the head) .. 1 (feet); scale `s` = pixels per unit.

const HEAD := Vector2(0, -0.70)
const NECK := Vector2(0, -0.50)
const SL := Vector2(-0.2, -0.45)
const SR := Vector2(0.2, -0.45)
const HIP := Vector2(0, 0.15)


static func _pose(move: String) -> Dictionary:
	# arm = [elbow, hand] for the screen-left (al) / screen-right (ar) arm; legs = [knee, foot] each.
	var d := {
		"al": [Vector2(-0.30, -0.12), Vector2(-0.33, 0.22)],
		"ar": [Vector2(0.30, -0.12), Vector2(0.33, 0.22)],
		"ll": [Vector2(-0.14, 0.58), Vector2(-0.18, 0.98)],
		"lr": [Vector2(0.14, 0.58), Vector2(0.18, 0.98)],
		"dx": 0.0, "dy": 0.0,
	}
	match move:
		"v_up":
			d["al"] = [Vector2(-0.44, -0.78), Vector2(-0.64, -1.08)]
			d["ar"] = [Vector2(0.44, -0.78), Vector2(0.64, -1.08)]
		"t_pose":
			d["al"] = [Vector2(-0.55, -0.45), Vector2(-0.92, -0.45)]
			d["ar"] = [Vector2(0.55, -0.45), Vector2(0.92, -0.45)]
		"right_up":
			d["ar"] = [Vector2(0.30, -0.82), Vector2(0.30, -1.15)]
		"left_up":
			d["al"] = [Vector2(-0.30, -0.82), Vector2(-0.30, -1.15)]
		"hips":
			d["al"] = [Vector2(-0.50, -0.12), Vector2(-0.16, 0.14)]
			d["ar"] = [Vector2(0.50, -0.12), Vector2(0.16, 0.14)]
		"clap":
			d["al"] = [Vector2(-0.40, -0.05), Vector2(-0.06, -0.30)]
			d["ar"] = [Vector2(0.40, -0.05), Vector2(0.06, -0.30)]
		"step_l":
			d["dx"] = -0.38
			d["ll"] = [Vector2(-0.45, 0.58), Vector2(-0.78, 0.98)]
			d["lr"] = [Vector2(0.02, 0.58), Vector2(0.06, 0.98)]
			d["al"] = [Vector2(-0.46, -0.20), Vector2(-0.62, 0.05)]
			d["ar"] = [Vector2(0.40, -0.22), Vector2(0.50, 0.02)]
		"step_r":
			d["dx"] = 0.38
			d["lr"] = [Vector2(0.45, 0.58), Vector2(0.78, 0.98)]
			d["ll"] = [Vector2(-0.02, 0.58), Vector2(-0.06, 0.98)]
			d["ar"] = [Vector2(0.46, -0.20), Vector2(0.62, 0.05)]
			d["al"] = [Vector2(-0.40, -0.22), Vector2(-0.50, 0.02)]
		"jump":
			d["dy"] = -0.22
			d["ll"] = [Vector2(-0.30, 0.70), Vector2(-0.14, 0.80)]
			d["lr"] = [Vector2(0.30, 0.70), Vector2(0.14, 0.80)]
			d["al"] = [Vector2(-0.52, -0.30), Vector2(-0.82, -0.08)]
			d["ar"] = [Vector2(0.52, -0.30), Vector2(0.82, -0.08)]
		"crouch":
			d["dy"] = 0.34
			d["ll"] = [Vector2(-0.58, 0.70), Vector2(-0.36, 1.0)]
			d["lr"] = [Vector2(0.58, 0.70), Vector2(0.36, 1.0)]
			d["al"] = [Vector2(-0.44, 0.04), Vector2(-0.52, 0.42)]
			d["ar"] = [Vector2(0.44, 0.04), Vector2(0.52, 0.42)]
		"wave":
			d["ar"] = [Vector2(0.50, -0.58), Vector2(0.52, -0.98)]
		"point":
			d["ar"] = [Vector2(0.42, -0.80), Vector2(0.66, -1.10)]
			d["al"] = [Vector2(-0.50, -0.12), Vector2(-0.16, 0.14)]
	return d


static func _p(c: Vector2, s: float, u: Vector2, dx: float, dy: float) -> Vector2:
	return c + Vector2((u.x + dx) * s, (u.y + dy) * s)


static func draw_figure(ci: CanvasItem, move: String, c: Vector2, s: float, fill: Color, ink: Color, phase := 0.0) -> void:
	var d := _pose(move)
	var dx: float = d["dx"]
	var dy: float = d["dy"]
	# crouch moves the head/torso down but the feet stay
	var head := _p(c, s, HEAD, dx, dy)
	var neck := _p(c, s, NECK, dx, dy)
	var hip := _p(c, s, HIP, dx, dy)
	if move == "crouch":
		hip = _p(c, s, HIP, dx, dy * 0.85)
	var sl := _p(c, s, SL, dx, dy)
	var sr := _p(c, s, SR, dx, dy)
	var limbs: Array = []
	# legs
	limbs.append(PackedVector2Array([hip, _p(c, s, d["ll"][0], dx * 0.4, 0.0), _p(c, s, d["ll"][1], dx * 0.3, 0.0)]))
	limbs.append(PackedVector2Array([hip, _p(c, s, d["lr"][0], dx * 0.4, 0.0), _p(c, s, d["lr"][1], dx * 0.3, 0.0)]))
	# arms
	limbs.append(PackedVector2Array([sl, _p(c, s, d["al"][0], dx, dy), _p(c, s, d["al"][1], dx, dy)]))
	limbs.append(PackedVector2Array([sr, _p(c, s, d["ar"][0], dx, dy), _p(c, s, d["ar"][1], dx, dy)]))
	var w := s * 0.19
	var torso := PackedVector2Array([sl, sr])
	# outline pass then fill pass
	for pass_i in 2:
		var col := ink if pass_i == 0 else fill
		var ww := w + s * 0.11 if pass_i == 0 else w
		draw_line_round(ci, neck, hip, col, ww * 1.35)
		draw_line_round(ci, sl, sr, col, ww)
		for l: PackedVector2Array in limbs:
			ci.draw_polyline(l, col, ww, true)
			for pt in l:
				ci.draw_circle(pt, ww * 0.5, col)
		ci.draw_circle(head, s * 0.22 + (s * 0.055 if pass_i == 0 else 0.0), col)
	# face dots
	ci.draw_circle(head + Vector2(-s * 0.08, -s * 0.03), s * 0.032, ink)
	ci.draw_circle(head + Vector2(s * 0.08, -s * 0.03), s * 0.032, ink)
	ci.draw_arc(head + Vector2(0, s * 0.02), s * 0.09, 0.3, PI - 0.3, 8, ink, maxf(2.0, s * 0.03), true)
	_extras(ci, move, c, s, ink, phase)


static func draw_line_round(ci: CanvasItem, a: Vector2, b: Vector2, col: Color, w: float) -> void:
	ci.draw_line(a, b, col, w, true)
	ci.draw_circle(a, w * 0.5, col)
	ci.draw_circle(b, w * 0.5, col)


static func _arrow(ci: CanvasItem, from: Vector2, to: Vector2, col: Color, w: float) -> void:
	var dir := (to - from).normalized()
	var n := Vector2(-dir.y, dir.x)
	ci.draw_line(from, to - dir * w * 1.2, col, w, true)
	ci.draw_colored_polygon(PackedVector2Array([to, to - dir * w * 2.4 + n * w * 1.5, to - dir * w * 2.4 - n * w * 1.5]), col)


static func _extras(ci: CanvasItem, move: String, c: Vector2, s: float, ink: Color, phase: float) -> void:
	var acc := Color("ffe45c")
	var wob := sin(phase * TAU) * s * 0.04
	match move:
		"clap":
			ci.draw_circle(c + Vector2(0, -0.30 * s), s * 0.17, ink)
			ci.draw_circle(c + Vector2(0, -0.30 * s), s * 0.12, Color(1, 1, 1, ink.a))
			for a in [-1.9, -1.4, 1.4, 1.9]:
				var dir := Vector2(sin(a), -cos(a))
				var p0 := c + Vector2(0, -0.30 * s) + dir * s * (0.26 + wob / s)
				var p1 := p0 + dir * s * 0.24
				ci.draw_line(p0, p1, ink, s * 0.12, true)
				ci.draw_line(p0, p1, acc, s * 0.07, true)
		"step_l":
			_arrow(ci, c + Vector2(0.15 * s, 1.1 * s), c + Vector2(-0.8 * s, 1.1 * s), acc, s * 0.13)
		"step_r":
			_arrow(ci, c + Vector2(-0.15 * s, 1.1 * s), c + Vector2(0.8 * s, 1.1 * s), acc, s * 0.13)
		"jump":
			for sx in [-1.0, 1.0]:
				_arrow(ci, c + Vector2(sx * 0.92 * s, -0.25 * s + wob), c + Vector2(sx * 0.92 * s, -0.85 * s + wob), acc, s * 0.13)
			ci.draw_set_transform(c + Vector2(0, 1.06 * s), 0.0, Vector2(1.0, 0.18))
			ci.draw_circle(Vector2.ZERO, 0.45 * s, Color(0, 0, 0, 0.35))
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"crouch":
			_arrow(ci, c + Vector2(0, -0.98 * s), c + Vector2(0, -0.42 * s), acc, s * 0.13)
		"wave":
			for k in 3:
				var r := s * (0.2 + 0.12 * k)
				ci.draw_arc(c + Vector2(0.56 * s, -0.98 * s), r, -0.9, 0.9, 10, ink, s * 0.09, true)
				ci.draw_arc(c + Vector2(0.56 * s, -0.98 * s), r, -0.9, 0.9, 10, acc, s * 0.05, true)
		"point":
			for a in [0.0, 1.2, -1.2]:
				var dir := Vector2(cos(a - 1.0), sin(a - 1.0))
				var base := c + Vector2(0.72 * s, -1.12 * s) + dir * s * 0.1
				ci.draw_line(base, base + dir * s * 0.2, ink, s * 0.09, true)
				ci.draw_line(base, base + dir * s * 0.2, acc, s * 0.05, true)
		"right_up", "left_up", "v_up":
			pass
