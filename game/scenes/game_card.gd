class_name GameCard
extends HoverButton
## Menu card for one game: big icon, title, level badge.

var info: GameInfo


func _ready() -> void:
	font_size = 50
	dwell_time = 1.3
	text = ""
	super._ready()
	clip_contents = false
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 6)
	add_child(vb)
	if info.icon != null:
		var tr := TextureRect.new()
		tr.texture = info.icon
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(0, 190)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(tr)
	var t := UIStyle.label(info.title, 50)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(t)
	var lv := UIStyle.label("Bölüm %d" % Config.unlocked_level(info.id), 30, Color(1, 1, 1, 0.9), 8)
	lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(lv)
