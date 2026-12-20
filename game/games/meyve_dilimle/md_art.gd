extends RefCounted
## Materials and per-kind look data for "Meyve Dilimle".

const Mesh3 := preload("res://games/meyve_dilimle/md_mesh.gd")
const SHADER := preload("res://games/meyve_dilimle/md_fruit.gdshader")
const K := Mesh3.K

## Turkish names (for hints / floaters).
const NAMES := {
	K.APPLE: "Elma", K.ORANGE: "Portakal", K.WATERMELON: "Karpuz", K.LEMON: "Limon", K.KIWI: "Kivi",
	K.BANANA: "Muz", K.STRAWBERRY: "Çilek", K.PEACH: "Şeftali", K.PLUM: "Erik", K.PEAR: "Armut",
	K.PINEAPPLE: "Ananas", K.STAR: "Gökkuşağı Yıldızı", K.GOLD: "Altın Elma", K.ICE: "Buz Kristali",
	K.SPIKY: "Diken Topu",
}

## World radius (metres) at size factor 1.
const SIZE := {
	K.APPLE: 0.62, K.ORANGE: 0.6, K.WATERMELON: 0.82, K.LEMON: 0.56, K.KIWI: 0.52, K.BANANA: 0.5,
	K.STRAWBERRY: 0.55, K.PEACH: 0.6, K.PLUM: 0.52, K.PEAR: 0.5, K.PINEAPPLE: 0.68, K.STAR: 0.6,
	K.GOLD: 0.62, K.ICE: 0.58, K.SPIKY: 0.62,
}

## Juice colour (splash particles, juice glass).
const JUICE := {
	K.APPLE: Color("ffe58a"), K.ORANGE: Color("ff9a1a"), K.WATERMELON: Color("ff2f4a"),
	K.LEMON: Color("fff04d"), K.KIWI: Color("8fd448"), K.BANANA: Color("fff0a8"),
	K.STRAWBERRY: Color("ff2350"), K.PEACH: Color("ffae45"), K.PLUM: Color("c23a7a"),
	K.PEAR: Color("e9f28a"), K.PINEAPPLE: Color("ffd43d"), K.STAR: Color("ff7ad9"),
	K.GOLD: Color("ffd23a"), K.ICE: Color("a8e8ff"), K.SPIKY: Color("6b4c8a"),
}

static var _mats := {}


static func material(kind: int) -> ShaderMaterial:
	if _mats.has(kind):
		return _mats[kind]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("prof", Mesh3.profile(kind))
	m.set_shader_parameter("y_range", Mesh3.y_range(kind))
	m.set_shader_parameter("ban_rc", Mesh3.BAN_RC)
	m.set_shader_parameter("ban_a", Mesh3.BAN_A)
	m.set_shader_parameter("ban_yoff", Mesh3.ban_yoff())
	m.set_shader_parameter("ban_r", Mesh3.BAN_R)
	_mats[kind] = m
	return m


## Node scale that gives the kind its world radius.
static func scale_for(kind: int, size_factor := 1.0) -> float:
	return SIZE[kind] * size_factor / maxf(0.5, _body_radius(kind))


static func _body_radius(kind: int) -> float:
	match kind:
		K.BANANA:
			return 0.72
		K.PINEAPPLE:
			return 1.0
		K.SPIKY:
			return 1.0
		_:
			return 1.0
