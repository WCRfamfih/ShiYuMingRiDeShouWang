extends RefCounted

static func add(parent: Control, caption: String, action: Callable, font_size := 23) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(0, 55)
	button.add_theme_color_override("font_hover_pressed_color", Color("#ffe4a8"))
	button.add_theme_color_override("font_pressed_color", Color("#ffe4a8"))
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_color", Color("#fff3df"))
	button.add_theme_color_override("font_hover_color", Color("#ffe4a8"))
	button.add_theme_color_override("font_focus_color", Color("#ffe4a8"))
	button.add_theme_color_override("font_disabled_color", Color("#d1aba0"))
	var empty := StyleBoxEmpty.new()
	for state in ["normal","disabled"]:
		button.add_theme_stylebox_override(state,empty)
	for state in ["hover","pressed","focus"]:
		var strip := StyleBoxFlat.new()
		strip.bg_color = Color("#ffedbe13")
		strip.border_color = Color("#ffe4a8")
		strip.border_width_left = 2
		button.add_theme_stylebox_override(state,strip)
	button.pressed.connect(action)
	parent.add_child(button)
	return button
