extends RefCounted
## Procedural art + audio for "Balon Patlat" (no external assets): shaded balloon / cloud /
## glow textures are painted once into ImageTextures; pop sounds are synthesised.

static var _tex := {}
static var _snd := {}

const BODY_W := 220
const BODY_H := 270
## Egg centre and radii inside the body texture (pixels).
const BODY_CX := 110.0
const BODY_CY := 118.0
const BODY_RX := 100.0
const BODY_RY := 114.0
const KNOT_Y := 262.0


static func body() -> ImageTexture:
	if _tex.has("body"):
		return _tex["body"]
	var img := Image.create(BODY_W, BODY_H, false, Image.FORMAT_RGBA8)
	var light := Vector3(-0.42, -0.52, 0.74).normalized()
	for y in BODY_H:
		for x in BODY_W:
			var dx := (x + 0.5 - BODY_CX) / BODY_RX
			var dy := (y + 0.5 - BODY_CY) / BODY_RY
			var taper := 1.0 - 0.17 * clampf(dy, 0.0, 1.0)
			var u := dx / taper
			var r2 := u * u + dy * dy
			if r2 < 1.0:
				var r := sqrt(r2)
				var nz := sqrt(maxf(0.0, 1.0 - r2))
				var n := Vector3(u, dy, nz)
				var diff := maxf(0.0, n.dot(light))
				var shade := 0.58 + 0.42 * diff
				# warm bounce light on the lower right rim
				shade += 0.10 * pow(r, 4.0) * maxf(0.0, u * 0.6 + dy * 0.8)
				var a := clampf((1.0 - r) / 0.014, 0.0, 1.0)
				shade = clampf(shade, 0.0, 1.0)
				img.set_pixel(x, y, Color(shade, shade, shade, a))
			elif y > 222 and y < 264:
				# knot: small tied triangle below the egg
				var k := (y - 222.0) / 40.0
				var half := 5.0 + 11.0 * k
				var d := absf(x + 0.5 - BODY_CX)
				if d < half:
					var s := 0.62 + 0.25 * (1.0 - d / half)
					img.set_pixel(x, y, Color(s, s, s, clampf((half - d) / 1.5, 0.0, 1.0)))
	var t := ImageTexture.create_from_image(img)
	_tex["body"] = t
	return t


static func shine() -> ImageTexture:
	if _tex.has("shine"):
		return _tex["shine"]
	var img := Image.create(BODY_W, BODY_H, false, Image.FORMAT_RGBA8)
	var ang := -0.5
	var ca := cos(ang)
	var sa := sin(ang)
	for y in BODY_H:
		for x in BODY_W:
			var px := x - 70.0
			var py := y - 66.0
			var rx := px * ca + py * sa
			var ry := -px * sa + py * ca
			var d := sqrt((rx / 26.0) * (rx / 26.0) + (ry / 44.0) * (ry / 44.0))
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * 0.8
			var d2 := Vector2(x - 56.0, y - 40.0).length()
			a = maxf(a, clampf(1.0 - d2 / 8.0, 0.0, 1.0) * 0.95)
			# faint rim light on the right
			var ex := (x + 0.5 - BODY_CX) / BODY_RX
			var ey := (y + 0.5 - BODY_CY) / BODY_RY
			var rr := sqrt(ex * ex + ey * ey)
			if ex > 0.3 and rr < 0.97 and rr > 0.84:
				a = maxf(a, 0.22 * (1.0 - absf(rr - 0.9) / 0.07))
			img.set_pixel(x, y, Color(1, 1, 1, clampf(a, 0.0, 1.0)))
	var t := ImageTexture.create_from_image(img)
	_tex["shine"] = t
	return t


static func glow() -> ImageTexture:
	if _tex.has("glow"):
		return _tex["glow"]
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length() / (n * 0.5)
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	var t := ImageTexture.create_from_image(img)
	_tex["glow"] = t
	return t


## Fluffy cloud (white, shaded). Used for the sky clouds and for the "don't pop" cloud balloon.
static func cloud() -> ImageTexture:
	if _tex.has("cloud"):
		return _tex["cloud"]
	var w := 300
	var h := 200
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var circles := [
		Vector3(78, 128, 56), Vector3(150, 98, 72), Vector3(224, 128, 58),
		Vector3(150, 142, 56), Vector3(112, 150, 44), Vector3(190, 152, 44)]
	for y in h:
		for x in w:
			var best := 1e9
			var shade := 1.0
			for c: Vector3 in circles:
				var v := Vector2(x + 0.5 - c.x, y + 0.5 - c.y)
				var d := v.length() - c.z
				if d < best:
					best = d
					shade = 0.80 + 0.2 * (1.0 - float(y) / float(h)) * 1.0
			if best < 0.7:
				var a := clampf(0.7 - best, 0.0, 1.0)
				shade = clampf(shade, 0.0, 1.0)
				img.set_pixel(x, y, Color(shade, shade, shade, a))
	var t := ImageTexture.create_from_image(img)
	_tex["cloud"] = t
	return t


static func star_polygon() -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI / 2.0 + i * PI / 5.0
		var r := 1.0 if i % 2 == 0 else 0.46
		pts.append(Vector2(cos(a), sin(a)) * r)
	return pts


# --- Audio ---------------------------------------------------------------------------------

const RATE := 22050


static func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = bytes
	return s


## A short balloon "pop": noise crack + soft low thump.
static func pop(variant: int) -> AudioStreamWAV:
	var key := "pop%d" % variant
	if _snd.has(key):
		return _snd[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = 100 + variant * 31
	var n := int(RATE * 0.22)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var a := 0.75 - 0.15 * variant
	var f0 := 150.0 + 40.0 * variant
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		lp = lp + a * (rng.randf_range(-1.0, 1.0) - lp)
		var crack := lp * exp(-t * 45.0) * 1.1
		var f := f0 * exp(-t * 14.0) + 60.0
		ph += TAU * f / RATE
		var thump := sin(ph) * exp(-t * 22.0) * 0.7
		out[i] = (crack + thump) * 0.8
	_snd[key] = _wav(out)
	return _snd[key]


## Soft, slightly sad "pfffh" for a cloud / mistake: never harsh.
static func puff() -> AudioStreamWAV:
	if _snd.has("puff"):
		return _snd["puff"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var n := int(RATE * 0.45)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		lp = lp + 0.12 * (rng.randf_range(-1.0, 1.0) - lp)
		var env := minf(t / 0.03, 1.0) * exp(-t * 6.0)
		var f := 330.0 - 330.0 * t
		ph += TAU * f / RATE
		out[i] = (lp * 1.6 + sin(ph) * 0.25) * env * 0.55
	_snd["puff"] = _wav(out)
	return _snd["puff"]
