class_name CameraView
extends Control
## "What the camera sees": the newest preview image from the Kinect / webcam bridge, mirrored like
## the game. Webcams show the picture with the detected skeleton drawn on it; the Kinect shows its
## depth image with people coloured in. A status line under the image says whether the player is seen.

## Fixed source ("kinect", "cam0"...); empty = the best available one.
@export var source := ""
@export var caption := "Kameranın gördüğü"
@export var caption_size := 34
## Draw the cartoon figure when there is no picture (off where a figure is already shown nearby).
@export var fallback_avatar := true

var _tex_rect: TextureRect
var _caption: Label
var _status: Label
var _mat: ShaderMaterial
var _badge: Label
var _speed: Label
## Shown instead of the picture when there is no preview image but the body is tracked.
var _avatar: SkeletonAvatar
var _sb_seen := UIStyle.panel(Color(UIStyle.BG_DARK, 0.92), 28, 8, UIStyle.GREEN)
var _sb_unseen := UIStyle.panel(Color(UIStyle.BG_DARK, 0.92), 28, 8, Color(1, 1, 1, 0.5))


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tex_rect = TextureRect.new()
	_tex_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tex_rect.offset_left = 10
	_tex_rect.offset_top = 10
	_tex_rect.offset_right = -10
	_tex_rect.offset_bottom = -10
	_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tex_rect)
	_avatar = SkeletonAvatar.new()
	_avatar.show_floor = true
	_avatar.follow_position = true
	_avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_avatar)
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://core/ui/camera_view.gdshader")
	_caption = UIStyle.label(caption, caption_size, UIStyle.WHITE, 8)
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_caption.position = Vector2(22, 10)
	_caption.size = Vector2(size.x - 44, caption_size * 1.6)
	_caption.visible = caption != ""
	add_child(_caption)
	_status = UIStyle.label("", caption_size, UIStyle.WHITE, 8)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	_speed = UIStyle.label("", int(caption_size * 0.72), UIStyle.WHITE, 6)
	_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	add_child(_speed)
	_badge = UIStyle.label("", int(caption_size * 0.9), UIStyle.GREEN, 8)
	add_child(_badge)
	resized.connect(_layout)
	_layout()


func _layout() -> void:
	if _status == null:
		return
	_caption.size = Vector2(size.x - 44, caption_size * 1.6)
	_status.position = Vector2(20, size.y * 0.5 - caption_size * 1.6)
	_status.size = Vector2(size.x - 40, caption_size * 3.2)
	_speed.position = Vector2(22, 10 + caption_size * 1.35)
	_speed.size = Vector2(size.x - 44, caption_size * 1.1)
	_avatar.position = Vector2(size.x * 0.2, caption_size * 1.6)
	_avatar.size = Vector2(size.x * 0.6, size.y - caption_size * 3.2)
	_badge.position = Vector2(10, size.y - caption_size * 1.7)
	_badge.size = Vector2(size.x - 20, caption_size * 1.5)


func current_source() -> String:
	if source != "":
		return source
	var srcs: PackedStringArray = Kinect.preview_sources()
	return srcs[0] if not srcs.is_empty() else ""


func _process(_dt: float) -> void:
	var src := current_source()
	var tex: Texture2D = Kinect.preview_texture(src) if src != "" and Kinect.preview_sources().has(src) else null
	_tex_rect.texture = tex
	var coded := tex != null and Kinect.preview_kind(src) == "K"
	_tex_rect.material = _mat if coded else null
	# Coded Kinect pixels must not be blended (that would invent colours between codes).
	_tex_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if coded else CanvasItem.TEXTURE_FILTER_LINEAR
	_avatar.visible = fallback_avatar and tex == null and Kinect.body.tracked
	_status.visible = tex == null and not _avatar.visible
	if tex == null:
		_status.text = _no_image_reason()
	var seen: bool = Kinect.body.tracked
	var speed: String = Kinect.speed_text(src) if src != "" else ""
	_speed.text = speed if caption_size >= 30 else ""
	_speed.add_theme_color_override("font_color", UIStyle.YELLOW if "yavaş" in speed else Color(1, 1, 1, 0.85))
	_badge.text = "✓ Seni görüyorum" if seen else "Seni göremiyorum"
	_badge.add_theme_color_override("font_color", UIStyle.GREEN if seen else UIStyle.YELLOW)
	_badge.visible = not Kinect.active_sources.is_empty() or Kinect.is_simulated()
	queue_redraw()


func _no_image_reason() -> String:
	if Kinect.is_simulated():
		return "Simülatör açık\n(kamera görüntüsü yok)"
	if Kinect.active_sources.is_empty():
		return "Kamera görüntüsü gelmiyor.\nKamera bağlı mı? Ayarlar'dan seç."
	return "Kamera çalışıyor\n(görüntü bekleniyor...)"


func _draw() -> void:
	draw_style_box(_sb_seen if Kinect.body.tracked else _sb_unseen, Rect2(Vector2.ZERO, size))
