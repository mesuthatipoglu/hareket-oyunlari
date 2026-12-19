class_name SkeletonAvatar
extends Control
## Draws the tracked player as a friendly cartoon figure (mirror view), filling the control.
## Used on the calibration screen and as a "you are here" helper.

@export var body_color := UIStyle.ORANGE
@export var limb_color := UIStyle.YELLOW
@export var show_floor := true
## If true, the figure follows the player's lateral position; otherwise it stays centred.
@export var follow_position := true
var highlight_joints: Array[int] = []


func _process(_dt: float) -> void:
	queue_redraw()


func _map(b: BodyState, p: Vector3) -> Vector2:
	var h := maxf(b.height, 0.8)
	var px := size.y / (h * 1.25)
	var cx := b.center_x if follow_position else b.joints[KJ.SPINE_BASE].x
	return Vector2(size.x * 0.5 + (p.x - cx) * px, size.y * 0.95 - p.y * px)


func _draw() -> void:
	var b: BodyState = Kinect.body
	if show_floor:
		draw_line(Vector2(size.x * 0.1, size.y * 0.95), Vector2(size.x * 0.9, size.y * 0.95), Color(1, 1, 1, 0.35), 6, true)
	if not b.tracked:
		return
	var h := maxf(b.height, 0.8)
	var px := size.y / (h * 1.25)
	var w := 0.07 * h * px
	var limbs := [
		[KJ.HIP_L, KJ.KNEE_L, KJ.ANKLE_L], [KJ.HIP_R, KJ.KNEE_R, KJ.ANKLE_R],
		[KJ.SHOULDER_L, KJ.ELBOW_L, KJ.WRIST_L], [KJ.SHOULDER_R, KJ.ELBOW_R, KJ.WRIST_R],
	]
	for limb in limbs:
		var pts := PackedVector2Array()
		for j in limb:
			pts.append(_map(b, b.joints[j]))
		draw_polyline(pts, UIStyle.INK, w + 10, true)
		draw_polyline(pts, limb_color, w, true)
		for pt in pts:
			draw_circle(pt, w * 0.5, limb_color)
	# Torso as a rounded quad.
	var torso := PackedVector2Array([
		_map(b, b.joints[KJ.SHOULDER_L]), _map(b, b.joints[KJ.SHOULDER_R]),
		_map(b, b.joints[KJ.HIP_R]), _map(b, b.joints[KJ.HIP_L])])
	var outline := torso.duplicate()
	outline.append(torso[0])
	draw_polyline(outline, UIStyle.INK, w + 10, true)
	draw_colored_polygon(torso, body_color)
	draw_polyline(outline, body_color, w, true)
	# Hands and feet
	for j in [KJ.HAND_L, KJ.HAND_R]:
		var c := _map(b, b.joints[j])
		draw_circle(c, w * 0.85 + 5, UIStyle.INK)
		draw_circle(c, w * 0.85, Color.WHITE if j in highlight_joints else limb_color.lightened(0.3))
	for j in [KJ.FOOT_L, KJ.FOOT_R]:
		var c := _map(b, b.joints[j])
		draw_circle(c, w * 0.7 + 5, UIStyle.INK)
		draw_circle(c, w * 0.7, body_color.darkened(0.2))
	# Head with a smile
	var hc := _map(b, b.joints[KJ.HEAD])
	var hr := 0.075 * h * px
	draw_circle(hc, hr + 6, UIStyle.INK)
	draw_circle(hc, hr, Color("ffd9a8"))
	draw_circle(hc + Vector2(-hr * 0.35, -hr * 0.15), hr * 0.12, UIStyle.INK)
	draw_circle(hc + Vector2(hr * 0.35, -hr * 0.15), hr * 0.12, UIStyle.INK)
	draw_arc(hc + Vector2(0, hr * 0.1), hr * 0.45, 0.2, PI - 0.2, 16, UIStyle.INK, 5, true)
