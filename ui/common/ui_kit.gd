extends RefCounted
## Shared visual language for Nento Village's HUD, menus and map.

const INK := Color(0.045, 0.062, 0.075, 0.94)
const INK_SOFT := Color(0.07, 0.095, 0.11, 0.86)
const BORDER := Color(0.28, 0.35, 0.38, 0.72)
const BORDER_LIGHT := Color(0.46, 0.55, 0.58, 0.55)
const GOLD := Color(0.96, 0.78, 0.38)
const GOLD_SOFT := Color(0.86, 0.70, 0.42)
const GOLD_DIM := Color(0.72, 0.58, 0.30)
const PARCHMENT := Color(0.94, 0.89, 0.76)
const TEXT := Color(0.90, 0.92, 0.90)
const MUTED := Color(0.65, 0.71, 0.72)
const GREEN := Color(0.48, 0.82, 0.55)
const RED := Color(0.94, 0.40, 0.35)
const BLUE := Color(0.45, 0.76, 0.93)
const AMBER := Color(0.94, 0.66, 0.28)

static var _font_regular: SystemFont
static var _font_bold: SystemFont


static func font(bold: bool = false) -> Font:
	if bold:
		if _font_bold == null:
			_font_bold = SystemFont.new()
			_font_bold.font_names = PackedStringArray(["Segoe UI Semibold", "Segoe UI", "Roboto", "Noto Sans", "Droid Sans", "Arial", "sans-serif"])
		return _font_bold
	if _font_regular == null:
		_font_regular = SystemFont.new()
		_font_regular.font_names = PackedStringArray(["Segoe UI", "Roboto", "Noto Sans", "Droid Sans", "Arial", "sans-serif"])
	return _font_regular


static func style(bg: Color, border: Color, radius: int = 4, pad: int = 12, border_width: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad - 2
	sb.content_margin_bottom = pad - 2
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.20)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, 3)
	return sb


static func panel_style(accent: Color = GOLD, bg: Color = INK, radius: int = 4, pad: int = 12) -> StyleBoxFlat:
	return style(bg, Color(accent.r, accent.g, accent.b, 0.55), radius, pad)


static func label(text: String, size: int, color: Color = TEXT, bold: bool = false) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", font(bold))
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", color)
	return lbl


static func style_label(lbl: Label, size: int, color: Color, bold: bool = false) -> void:
	lbl.add_theme_font_override("font", font(bold))
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", color)


static func button(text: String, min_height: int = 40, accent: Color = GOLD) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.add_theme_font_override("font", font(true))
	btn.add_theme_font_size_override("font_size", 13)
	btn.add_theme_color_override("font_color", TEXT)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", PARCHMENT)
	btn.add_theme_color_override("font_disabled_color", Color(0.48, 0.52, 0.52))
	btn.custom_minimum_size = Vector2(0, min_height)
	btn.add_theme_stylebox_override("normal", style(Color(0.10, 0.13, 0.15, 0.95), Color(accent.r, accent.g, accent.b, 0.45), 3, 10))
	btn.add_theme_stylebox_override("hover", style(Color(0.16, 0.20, 0.21, 0.98), accent, 3, 10))
	btn.add_theme_stylebox_override("pressed", style(Color(0.20, 0.17, 0.10, 0.98), accent, 3, 10))
	btn.add_theme_stylebox_override("disabled", style(Color(0.07, 0.09, 0.10, 0.75), Color(0.2, 0.24, 0.25, 0.6), 3, 10))
	return btn


static func keycap(text: String, accent: Color = GOLD) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", style(Color(0.16, 0.18, 0.18, 0.95), Color(accent.r, accent.g, accent.b, 0.7), 3, 6, 2))
	var lbl := label(text, 11, accent, true)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pc.add_child(lbl)
	return pc


static func separator(color: Color = BORDER_LIGHT) -> ColorRect:
	var line := ColorRect.new()
	line.color = Color(color.r, color.g, color.b, 0.35)
	line.custom_minimum_size = Vector2(0, 1)
	return line
