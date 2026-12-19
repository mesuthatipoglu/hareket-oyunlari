class_name RunIcons
extends RefCounted
## Procedurally drawn icons (arrows for the obstacle hints, power-ups, heart) – no image files needed.

static var _cache := {}
const SZ := 112


static func get_icon(name: String) -> ImageTexture:
	if _cache.has(name):
		return _cache[name]
	var img := Image.create(SZ, SZ, false, Image.FORMAT_RGBA8)
	match name:
		"up": _disc(img, Color("2fcf6a"), _arrow(0.0))
		"down": _disc(img, Color("ff8a1f"), _arrow(PI))
		"left": _disc(img, Color("ff4d6a"), _arrow(-PI / 2.0))
		"right": _disc(img, Color("ff4d6a"), _arrow(PI / 2.0))
		"star": _disc(img, Color("3fa9f5"), _star_poly(), Color("ffd93c"))
		"magnet": _disc(img, Color("9b5de5"), _magnet_poly(), Color("ff3b3b"))
	var t := ImageTexture.create_from_image(img)
	_cache[name] = t
	return t


## Arrow polygon in the unit square (centre 0.5,0.5) pointing up, rotated by `ang`.
static func _arrow(ang: float) -> PackedVector2Array:
	var base := [Vector2(0, -0.30), Vector2(0.27, 0.0), Vector2(0.11, 0.0), Vector2(0.11, 0.27),
		Vector2(-0.11, 0.27), Vector2(-0.11, 0.0), Vector2(-0.27, 0.0)]
	var out := PackedVector2Array()
	for p: Vector2 in base:
		out.append(p.rotated(ang) + Vector2(0.5, 0.5))
	return out


static func _star_poly() -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 10:
		var a := -PI / 2.0 + i * PI / 5.0
		var r := 0.33 if i % 2 == 0 else 0.15
		out.append(Vector2(0.5 + cos(a) * r, 0.52 + sin(a) * r))
	return out


static func _magnet_poly() -> PackedVector2Array:
	var out := PackedVector2Array()
	var ro := 0.30
	var ri := 0.14
	var c := Vector2(0.5, 0.45)
	for i in 13:
		var a := PI + PI * i / 12.0
		out.append(c + Vector2(cos(a), sin(a)) * ro)
	out.append(Vector2(0.5 + ro, 0.72))
	out.append(Vector2(0.5 + ri, 0.72))
	for i in 13:
		var a := TAU - PI * i / 12.0
		out.append(c + Vector2(cos(a), sin(a)) * ri)
	out.append(Vector2(0.5 - ri, 0.72))
	out.append(Vector2(0.5 - ro, 0.72))
	return out


static func _disc(img: Image, ring: Color, poly: PackedVector2Array, fill := Color.WHITE) -> void:
	var n := SZ
	for y in n:
		for x in n:
			var acc := Color(0, 0, 0, 0)
			var cnt := 0.0
			var r := 0.0
			var g := 0.0
			var b := 0.0
			var a := 0.0
			for sy in 2:
				for sx in 2:
					var p := Vector2((x + 0.25 + sx * 0.5) / n, (y + 0.25 + sy * 0.5) / n)
					var d := p.distance_to(Vector2(0.5, 0.5))
					var c := Color(0, 0, 0, 0)
					if d < 0.5:
						c = Color("1d1b4b") if d > 0.455 else (ring if d > 0.40 else Color(1, 1, 1, 0.95))
						if d <= 0.40 and Geometry2D.is_point_in_polygon(p, poly):
							c = fill if fill != Color.WHITE else ring.darkened(0.05)
					r += c.r * c.a; g += c.g * c.a; b += c.b * c.a; a += c.a
					cnt += 1.0
			if a > 0.0:
				acc = Color(r / a, g / a, b / a, a / cnt)
			img.set_pixel(x, y, acc)
	acc_fix(img)


static func acc_fix(_img: Image) -> void:
	pass


## Heart outline polygon, centred, roughly -1..1.
static func heart_poly(scale_px: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 40:
		var t := TAU * i / 40.0
		var x := 16.0 * pow(sin(t), 3)
		var y := -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
		out.append(Vector2(x, y) / 17.0 * scale_px)
	return out
