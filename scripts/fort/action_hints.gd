extends VBoxContainer

const FortHUD := preload("res://scripts/fort/hud_theme.gd")
static var using_pad := false
var _display_pad := false

func _ready() -> void:
	theme = FortHUD.shared()
	mouse_filter = MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_END
	add_theme_constant_override("separation", 4)
	if not get_parent() is Container:
		set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT)
	offset_right = -24
	offset_bottom = -18
	grow_horizontal = GROW_DIRECTION_BEGIN
	grow_vertical = GROW_DIRECTION_BEGIN
	minimum_size_changed.connect(_fit_corner)
	_fit_corner()
	visibility_changed.connect(_refresh_device)
	get_node("/root/ControlBindings").changed.connect(_refresh_device)
	_refresh_device()

func _fit_corner() -> void:
	if get_parent() is Container:
		return
	var content := get_combined_minimum_size()
	offset_right = -24
	offset_bottom = -18
	offset_left = offset_right - content.x
	offset_top = offset_bottom - content.y


func add_action(keys: String, pad: String, caption: String, action := Callable(), bindings := []) -> Button:
	var row := Button.new()
	row.text = caption
	row.focus_mode = FOCUS_NONE
	row.size_flags_horizontal = SIZE_SHRINK_END
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_font_size_override("font_size", 16)
	row.add_theme_color_override("font_outline_color", FortHUD.SHADOW)
	row.add_theme_constant_override("outline_size", 5)
	var clear := StyleBoxEmpty.new()
	clear.content_margin_left = 0
	clear.content_margin_right = 68
	clear.content_margin_top = 4
	clear.content_margin_bottom = 4
	for state in ["normal", "pressed", "hover", "disabled"]:
		row.add_theme_stylebox_override(state, clear)
	if action.is_valid():
		row.mouse_filter = MOUSE_FILTER_STOP
		row.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		row.pressed.connect(action)
	var key := Label.new()
	key.name = "Key"
	key.mouse_filter = MOUSE_FILTER_IGNORE
	key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	key.add_theme_font_size_override("font_size", 14)
	key.add_theme_color_override("font_color", FortHUD.PAPER)
	key.add_theme_stylebox_override("normal", FortHUD.panel(FortHUD.PANEL, FortHUD.EDGE, 5, 0))
	row.add_child(key)
	key.set_anchors_and_offsets_preset(PRESET_CENTER_RIGHT)
	key.offset_left = -58
	key.offset_right = 0
	key.offset_top = -11
	key.offset_bottom = 11
	row.set_meta("keys", keys)
	row.set_meta("pad", pad)
	row.set_meta("bindings", bindings)
	add_child(row)
	_update_key(row)
	return row

func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.35):
		using_pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		using_pad = false
	if _display_pad != using_pad:
		_refresh_device()

func _refresh_device() -> void:
	_display_pad = using_pad
	for row in get_children():
		if row.has_meta("keys"):
			_update_key(row)

func _update_key(row: Button) -> void:
	var controls := get_node("/root/ControlBindings")
	var slot := "pad" if using_pad else "keyboard"
	var text: String = row.get_meta("pad" if using_pad else "keys")
	var names := PackedStringArray()
	var customized := false
	for action: String in row.get_meta("bindings"):
		customized = customized or controls.config.has_section_key(slot, action)
		var caption: String = controls.caption(action, using_pad)
		if caption != "—":
			names.append(caption)
	if customized:
		text = " / ".join(names)
	var key: Label = row.get_node("Key")
	key.text = text
	var width := maxf(58, key.get_minimum_size().x + 6)
	key.offset_left = -width
	row.get_theme_stylebox("normal").content_margin_right = width + 10
