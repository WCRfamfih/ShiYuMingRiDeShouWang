extends RefCounted

const INK := Color("#29191b")
const PANEL := Color("#451e20f4")
const EDGE := Color("#a65c52")
const PAPER := Color("#fff6eb")
const MUTED := Color("#e8cec1")
const ACCENT := Color("#ffb8a4")
const WARNING := Color("#ffd6c2")
const SHADOW := Color("#221517")
const VEIL := Color("#190e1194")

static var _theme: Theme


static func shared() -> Theme:
	if _theme == null:
		_theme = _build()
	return _theme


static func panel(fill: Color, edge: Color, horizontal: int, vertical: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(1)
	box.set_corner_radius_all(5)
	box.content_margin_left = horizontal
	box.content_margin_right = horizontal
	box.content_margin_top = vertical
	box.content_margin_bottom = vertical
	return box


static func _build() -> Theme:
	var theme := Theme.new()
	theme.set_color(&"font_color", &"Label", PAPER)
	theme.set_color(&"default_color", &"RichTextLabel", PAPER)
	theme.set_stylebox(&"panel", &"PanelContainer", panel(PANEL, EDGE, 14, 8))

	var normal := panel(Color("#612d2c"), Color("#9b544b"), 12, 5)
	var hover := panel(Color("#853a34"), ACCENT, 12, 5)
	var pressed := panel(Color("#9a4037"), ACCENT, 12, 5)
	var disabled := panel(Color("#412a2a"), Color("#654747"), 12, 5)
	var focus := panel(Color.TRANSPARENT, ACCENT, 12, 5)
	focus.set_border_width_all(2)
	for type in [&"Button", &"MenuButton", &"OptionButton"]:
		theme.set_stylebox(&"normal", type, normal)
		theme.set_stylebox(&"hover", type, hover)
		theme.set_stylebox(&"pressed", type, pressed)
		theme.set_stylebox(&"hover_pressed", type, pressed)
		theme.set_stylebox(&"disabled", type, disabled)
		theme.set_stylebox(&"focus", type, focus)
		theme.set_color(&"font_color", type, PAPER)
		theme.set_color(&"font_hover_color", type, PAPER)
		theme.set_color(&"font_focus_color", type, PAPER)
		theme.set_color(&"font_pressed_color", type, PAPER)
		theme.set_color(&"font_hover_pressed_color", type, PAPER)
		theme.set_color(&"font_disabled_color", type, Color("#c7a9a3"))

	theme.set_type_variation(&"SealButton", &"Button")
	theme.set_stylebox(&"normal", &"SealButton", panel(Color("#953c32"), EDGE, 12, 5))
	theme.set_stylebox(&"hover", &"SealButton", panel(Color("#ac473a"), ACCENT, 12, 5))
	var seal_pressed := panel(Color("#79312e"), ACCENT, 12, 5)
	theme.set_stylebox(&"pressed", &"SealButton", seal_pressed)
	theme.set_stylebox(&"hover_pressed", &"SealButton", seal_pressed)

	theme.set_stylebox(&"panel", &"PopupMenu", panel(INK, EDGE, 7, 6))
	theme.set_stylebox(&"hover", &"PopupMenu", panel(Color("#843c36"), EDGE, 4, 3))
	theme.set_color(&"font_color", &"PopupMenu", PAPER)
	theme.set_color(&"font_hover_color", &"PopupMenu", PAPER)

	theme.set_stylebox(&"normal", &"LineEdit", panel(INK, EDGE, 10, 5))
	theme.set_stylebox(&"focus", &"LineEdit", focus)
	theme.set_color(&"font_color", &"LineEdit", PAPER)
	theme.set_color(&"font_placeholder_color", &"LineEdit", MUTED)
	theme.set_color(&"caret_color", &"LineEdit", ACCENT)
	theme.set_color(&"font_selected_color", &"LineEdit", PAPER)
	theme.set_color(&"selection_color", &"LineEdit", Color("#963e36"))

	theme.set_stylebox(&"slider", &"HSlider", panel(Color("#341c1d"), EDGE, 0, 3))
	theme.set_stylebox(&"grabber_area", &"HSlider", panel(Color("#c75d50"), Color("#c75d50"), 0, 3))
	theme.set_stylebox(&"grabber_area_highlight", &"HSlider", panel(ACCENT, ACCENT, 0, 3))
	theme.set_icon(&"grabber", &"HSlider", _slider_knob(ACCENT))
	theme.set_icon(&"grabber_highlight", &"HSlider", _slider_knob(PAPER))
	return theme


static func _slider_knob(fill: Color) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.68, 0.72, 0.90, 0.99])
	gradient.colors = PackedColorArray([fill, fill, Color("#913e35"), Color("#913e35"), Color("#913e3500")])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 15
	texture.height = 15
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture
