class_name MenuBackground
extends Control
## Animated, cheerful background: deep gradient sky, soft drifting bubbles and stars.

var _bubbles: Array = []
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 26:
		_bubbles.append({
			"p": Vector2(rng.randf(), rng.randf()),
			"r": rng.randf_range(20, 110),
			"s": rng.randf_range(0.01, 0.04),
			"c": UIStyle.GAME_COLORS[i % UIStyle.GAME_COLORS.size()],
			"ph": rng.randf() * TAU,
		})


func _process(dt: float) -> void:
	_t += dt
	queue_redraw()


func _draw() -> void:
	var s := size
	# Vertical gradient via stacked rects (cheap, smooth enough at 1080p).
	var top := Color("2b1d6b")
	var bottom := Color("0f3d6e")
	var steps := 48
	for i in steps:
		var y0 := s.y * i / steps
		draw_rect(Rect2(0, y0, s.x, s.y / steps + 1), top.lerp(bottom, float(i) / steps))
	for b in _bubbles:
		var p: Vector2 = b["p"]
		var y := fposmod(p.y - _t * float(b["s"]), 1.2) - 0.1
		var x := p.x + sin(_t * 0.5 + float(b["ph"])) * 0.02
		var c: Color = b["c"]
		var r: float = b["r"]
		draw_circle(Vector2(x * s.x, y * s.y), r, Color(c, 0.13))
		draw_circle(Vector2(x * s.x - r * 0.3, y * s.y - r * 0.3), r * 0.25, Color(1, 1, 1, 0.10))
