class_name HoverButton
extends Button
## A big button that is "pressed" by holding the hand cursor over it for `dwell_time` seconds
## (classic Kinect style). A ring fills up while hovering. Mouse clicks also work.

## Emitted together with `pressed`, after the hover completes.
signal hover_activated

@export var dwell_time := 1.0
@export var base_color := UIStyle.ORANGE
@export var icon_text := ""  # optional big emoji/glyph shown above the text
@export var font_size := 56

var hover_progress := 0.0
## Extra pixels around the button that still count as "over" once hovering started.
const HOVER_MARGIN := 30.0
static var _all: Array[HoverButton] = []
var _cooldown := 0.0
var _hovering := false
var _pulse := 0.0


func _ready() -> void:
	focus_mode = Control.FOCUS_NONE
	add_theme_font_override("font", UIStyle.bold_font())
	add_theme_font_size_override("font_size", font_size)
	_apply_styles()
	pivot_offset = size * 0.5
	resized.connect(func() -> void: pivot_offset = size * 0.5)
	pressed.connect(_on_pressed)


func _apply_styles() -> void:
	add_theme_stylebox_override("normal", UIStyle.panel(base_color, 40, 8, Color.WHITE))
	add_theme_stylebox_override("hover", UIStyle.panel(base_color.lightened(0.15), 40, 10, UIStyle.YELLOW))
	add_theme_stylebox_override("pressed", UIStyle.panel(base_color.darkened(0.1), 40, 10, UIStyle.YELLOW))
	add_theme_stylebox_override("disabled", UIStyle.panel(base_color.darkened(0.5), 40, 6, Color(1, 1, 1, 0.4)))
	add_theme_color_override("font_color", Color.WHITE)
	add_theme_color_override("font_hover_color", Color.WHITE)
	add_theme_color_override("font_pressed_color", Color.WHITE)
	add_theme_color_override("font_outline_color", UIStyle.INK)
	add_theme_constant_override("outline_size", 12)


func _enter_tree() -> void:
	_all.append(self)


func _exit_tree() -> void:
	_all.erase(self)


func set_color(c: Color) -> void:
	base_color = c
	_apply_styles()


func _process(dt: float) -> void:
	_cooldown = maxf(0.0, _cooldown - dt)
	var overlay := get_node_or_null("/root/Overlay")
	var over := false
	if overlay != null and overlay.cursor_active and is_visible_in_tree() and not disabled:
		# Hysteresis: once hovering, a small wobble past the edge does not reset the dwell.
		var cp: Vector2 = overlay.cursor_position
		over = get_global_rect().has_point(cp)
		if not over and _hovering and get_global_rect().grow(HOVER_MARGIN).has_point(cp):
			over = true
			for other: HoverButton in _all:
				if other != self and other.is_visible_in_tree() and not other.disabled \
						and other.get_global_rect().has_point(cp):
					over = false
					break
		# Buttons under a modal dialog must not react.
		if over and overlay.modal_open and not overlay.is_ancestor_of(self):
			over = false
	if over and _cooldown <= 0.0:
		if not _hovering:
			_hovering = true
			Audio.play_sfx("hover")
		hover_progress += dt / dwell_time
		overlay.report_hover(minf(hover_progress, 1.0))
		if hover_progress >= 1.0:
			hover_progress = 0.0
			_cooldown = 1.0
			emit_signal("pressed")
	else:
		_hovering = false
		# Decay slowly enough that a brief tracking dropout keeps most of the progress.
		hover_progress = maxf(0.0, hover_progress - dt * 1.5)
	var target := 1.08 if _hovering else 1.0
	_pulse += dt
	scale = scale.lerp(Vector2.ONE * target, clampf(dt * 12.0, 0.0, 1.0))
	queue_redraw()


func _on_pressed() -> void:
	Audio.play_sfx("click")
	hover_activated.emit()
	var tw := create_tween()
	scale = Vector2.ONE * 1.18
	tw.tween_property(self, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _draw() -> void:
	if hover_progress <= 0.0:
		return
	# Progress ring around the button's centre, on top of the face.
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5 - 18.0
	r = minf(r, 70.0)
	var ring_c := Vector2(size.x - r - 24.0, size.y * 0.5) if size.x > size.y * 1.6 else c
	draw_arc(ring_c, r, 0, TAU, 64, Color(0, 0, 0, 0.25), 16.0, true)
	draw_arc(ring_c, r, -PI / 2, -PI / 2 + TAU * hover_progress, 64, UIStyle.YELLOW, 16.0, true)
