extends Node2D
## 2D overlay: friendly keeper avatar (translucent), big glowing gloves, save rings, lives row.

var game: MotionGame
var rings: Array[Dictionary] = []
var lives_total := -1
var lives_left := 0
var glove_radius := 60.0

const JERSEY := Color("2fb85a")
const SHORTS := Color("2a5bd7")
const SKIN := Color("ffd3a8")
const GLOVE := Color("ffe14a")


var _body_node: Node2D


func _ready() -> void:
	var grp := CanvasGroup.new()
	grp.modulate = Color(1, 1, 1, 0.5)
	add_child(grp)
	_body_node = Node2D.new()
	grp.add_child(_body_node)
	_body_node.draw.connect(_draw_body)


func pulse(pos: Vector2, color := Color("fff2a0")) -> void:
	rings.append({"pos": pos, "t": 0.0, "col": color})


func _process(dt: float) -> void:
	for r in rings:
		r["t"] = float(r["t"]) + dt
	rings = rings.filter(func(r: Dictionary) -> bool: return float(r["t"]) < 0.6)
	queue_redraw()


func _draw() -> void:
	if game == null:
		return
	_body_node.queue_redraw()
	var b: BodyState = game.body
	if b.tracked:
		glove_radius = clampf(0.075 * maxf(b.height, 0.8) * get_viewport_rect().size.y / (maxf(b.height, 0.8) * 1.3), 48.0, 84.0)
		for side in [-1, 1]:
			_glove(game.hand_screen(side), float(side))
	for r in rings:
		var k := float(r["t"]) / 0.6
		var c: Color = r["col"]
		c.a = (1.0 - k) * 0.9
		draw_arc(r["pos"], 60.0 + k * 150.0, 0, TAU, 40, c, 14.0 * (1.0 - k) + 3.0, true)
		c.a *= 0.4
		draw_circle(r["pos"], 40.0 + k * 100.0, c)
	_draw_lives()


func _draw_body() -> void:
	if game != null and game.body.tracked:
		_draw_avatar(game.body)


func _limb(pts: Array, w: float, col: Color) -> void:
	var line := PackedVector2Array()
	for p in pts:
		line.append(p)
	_body_node.draw_polyline(line, col, w, true)
	for p in line:
		_body_node.draw_circle(p, w * 0.5, col)


func _draw_avatar(b: BodyState) -> void:
	var h := maxf(b.height, 0.8)
	var px := get_viewport_rect().size.y / (h * 1.3)
	var a := 1.0
	var jersey := Color(JERSEY, a)
	var shorts := Color(SHORTS, a)
	var skin := Color(SKIN, 1.0)
	var s := func(j: int) -> Vector2: return game.body_screen(b.joint(j))
	_limb([s.call(KJ.HIP_L), s.call(KJ.KNEE_L), s.call(KJ.ANKLE_L)], 0.09 * h * px, shorts)
	_limb([s.call(KJ.HIP_R), s.call(KJ.KNEE_R), s.call(KJ.ANKLE_R)], 0.09 * h * px, shorts)
	_limb([s.call(KJ.SPINE_BASE), s.call(KJ.SPINE_MID), s.call(KJ.SPINE_SHOULDER)], 0.27 * h * px, jersey)
	_limb([s.call(KJ.SHOULDER_L), s.call(KJ.ELBOW_L), s.call(KJ.WRIST_L)], 0.075 * h * px, jersey)
	_limb([s.call(KJ.SHOULDER_R), s.call(KJ.ELBOW_R), s.call(KJ.WRIST_R)], 0.075 * h * px, jersey)
	var head: Vector2 = s.call(KJ.HEAD)
	_body_node.draw_circle(head, 0.1 * h * px, skin)
	_body_node.draw_arc(head, 0.1 * h * px, 0, TAU, 32, Color(1, 1, 1, 0.9), 4.0, true)
	# eyes + smile
	var er := 0.1 * h * px
	_body_node.draw_circle(head + Vector2(-er * 0.35, -er * 0.1), er * 0.1, Color("23214f"))
	_body_node.draw_circle(head + Vector2(er * 0.35, -er * 0.1), er * 0.1, Color("23214f"))
	_body_node.draw_arc(head + Vector2(0, er * 0.15), er * 0.45, 0.3, PI - 0.3, 12, Color("23214f"), 4.0, true)


func _glove(p: Vector2, side: float) -> void:
	var r := glove_radius
	draw_circle(p, r * 1.7, Color(0.4, 1.0, 0.5, 0.14))
	draw_circle(p, r * 1.35, Color(0.6, 1.0, 0.6, 0.2))
	# cuff
	var cuff := Rect2(p + Vector2(-r * 0.7, r * 0.55), Vector2(r * 1.4, r * 0.7))
	draw_rect(cuff, Color("ffffff"), true)
	draw_rect(cuff, Color("23214f"), false, 4.0)
	# palm + thumb
	draw_circle(p + Vector2(side * r * 0.85, r * 0.15), r * 0.38, Color("23214f"))
	draw_circle(p + Vector2(side * r * 0.85, r * 0.15), r * 0.3, GLOVE)
	draw_circle(p, r + 5.0, Color("23214f"))
	draw_circle(p, r, GLOVE)
	draw_circle(p + Vector2(-r * 0.25, -r * 0.3), r * 0.35, Color(1, 1, 1, 0.55))
	# stripes
	for i in 3:
		var x := (i - 1) * r * 0.38
		draw_line(p + Vector2(x, -r * 0.2), p + Vector2(x, r * 0.5), Color("e8a800"), 4.0, true)


func _draw_lives() -> void:
	if lives_total < 0:
		return
	var n := lives_total
	var x0 := 960.0 - (n - 1) * 24.0
	for i in n:
		var c := Vector2(x0 + i * 48.0, 128.0)
		var alive := i < lives_left
		draw_circle(c, 19.0, Color("23214f"))
		draw_circle(c, 15.0, Color.WHITE if alive else Color(1, 1, 1, 0.25))
		if alive:
			draw_circle(c, 6.0, Color("23214f"))
