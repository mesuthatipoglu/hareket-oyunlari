class_name UIStyle
## Shared palette and widget styles: bright, rounded, high-contrast for TV viewing distance.

const BG_DARK := Color("1d1b4b")
const BG_MID := Color("2c2a6e")
const WHITE := Color("ffffff")
const INK := Color("23214f")
const YELLOW := Color("ffc93c")
const ORANGE := Color("ff8a3d")
const PINK := Color("ff5d8f")
const GREEN := Color("3ddc84")
const BLUE := Color("3fa9f5")
const PURPLE := Color("9b5de5")
const RED := Color("ff4d4d")

const GAME_COLORS: Array[Color] = [ORANGE, BLUE, PINK, GREEN, PURPLE, YELLOW, RED]

static var _font: Font


static func font() -> Font:
	if _font == null:
		_font = load("res://assets/fonts/Baloo2.ttf")
	return _font


static var _bold: FontVariation


static func bold_font() -> Font:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.base_font = font()
		_bold.variation_opentype = {"wght": 800}
	return _bold


static func panel(color: Color, radius := 36, border := 0, border_color := Color.WHITE) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.corner_detail = 12
	if border > 0:
		sb.set_border_width_all(border)
		sb.border_color = border_color
	sb.shadow_color = Color(0, 0, 0, 0.25)
	sb.shadow_size = 12
	sb.shadow_offset = Vector2(0, 8)
	sb.anti_aliasing = true
	return sb


## Label with an outline so it reads over any game background.
static func label(text: String, size := 64, color := WHITE, outline := 14) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", bold_font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", outline)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l
