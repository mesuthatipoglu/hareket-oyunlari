class_name SekilPoseCard
extends Control
## Small card showing the target pose as a thick cartoon figure. Limbs that already match glow green;
## the outer ring shows the time left, the green arc shows how long the pose has been held.

var pose := ""
var tint := UIStyle.PURPLE
var limbs: Dictionary = {}
var hold_frac := 0.0
var time_frac := 1.0
var lane := 0
var pulse := 0.0
var matched := false


func _process(dt: float) -> void:
	pulse += dt
	queue_redraw()


func _draw() -> void:
	if pose == "":
		return
	var r := Rect2(Vector2.ZERO, size)
	var bg := UIStyle.panel(Color(1, 1, 1, 0.94), 44, 10, tint)
	draw_style_box(bg, r)
	# the figure
	var segs := SekilPoses.segments(pose, 1.7, 0.0)
	var sc := (size.y - 90.0) / 2.15
	var origin := Vector2(size.x * 0.5, size.y - 55.0)
	var col := tint.darkened(0.15)
	var good := Color("2fd16b")
	var lm := limbs
	for i in segs.size():
		var s: Array = segs[i]
		var key := _limb_of(i)
		var c := col
		if matched or (lm.has(key) and int(lm[key]) == 1):
			c = good
		var a := origin + Vector2(s[0], -s[1]) * sc
		var b := origin + Vector2(s[2], -s[3]) * sc
		var w: float = float(s[4]) * 2.0 * sc * 0.82
		if a.distance_to(b) < 1.0:
			draw_circle(a, w * 0.5, c)
		else:
			draw_line(a, b, c, w, true)
			draw_circle(a, w * 0.5, c)
			draw_circle(b, w * 0.5, c)
	# floor line
	draw_line(Vector2(30, origin.y + 8), Vector2(size.x - 30, origin.y + 8), Color(0, 0, 0, 0.18), 6, true)
	# lane arrow
	if lane != 0:
		var dir := float(lane)
		var cx := size.x * 0.5 + dir * (size.x * 0.34)
		var cy := 70.0
		var pts := PackedVector2Array([Vector2(cx + dir * 34, cy), Vector2(cx - dir * 20, cy - 34), Vector2(cx - dir * 20, cy + 34)])
		draw_colored_polygon(pts, UIStyle.ORANGE)
	# rings: time left (white) + hold progress (green) around the card border
	var inner := Rect2(Vector2(10, size.y + 14), Vector2(size.x - 20, 14))
	draw_rect(inner, Color(0, 0, 0, 0.35), true)
	draw_rect(Rect2(inner.position, Vector2(inner.size.x * clampf(1.0 - time_frac, 0.0, 1.0), inner.size.y)), Color.WHITE, true)
	if hold_frac > 0.0:
		draw_rect(Rect2(inner.position + Vector2(0, 14), Vector2(inner.size.x * clampf(hold_frac, 0.0, 1.0), 12)), good, true)


## Which body part segment index i of SekilPoses.segments belongs to.
## Order: head, neck-torso, torso, shoulders, hips, then per side (L, R): upper arm, forearm, hand, thigh, shin.
func _limb_of(i: int) -> String:
	if i < 5:
		return "torso"
	var k := (i - 5) % 5
	var side_l := (i - 5) < 5
	if k <= 2:
		return "arm_l" if side_l else "arm_r"
	return "legs"
