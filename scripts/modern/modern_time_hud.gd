extends CanvasLayer

signal stage_requested(index: int)
signal reset_requested
signal return_requested
signal timeline_changed(value: float)
signal continued
signal canceled
signal code_submitted(value: String)
signal next_requested
signal era_requested

const MINT := Color("#b4ecdf")
const MUTED := Color("#a4bbc0")
const PAPER := Color("#eef4ee")

@export var location_heading := "现代线测试"
@export var stage_noun := "模块"

var stage_buttons: Array[Button] = []
var timeline_slider: HSlider
var timeline_confirm: Button
var timeline_cancel: Button
var code_input: LineEdit
var message_confirm: Button

var _title: Label
var _goal: Label
var _status: Label
var _nearby: Label
var _jump_row: HBoxContainer
var _stage_picker: OptionButton
var _era_button: Button
var _controls: Label
var _timeline_title: Label
var _timeline_help: Label
var _timeline_value: Label
var _field: PanelContainer
var _header: PanelContainer
var _timeline: PanelContainer
var _message: PanelContainer
var _message_title: Label
var _message_copy: Label
var _shade: ColorRect
var _result: PanelContainer
var _result_copy: Label
var _next: Button


func _ready() -> void:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_header(root)
	_build_field(root)
	_build_timeline(root)
	_build_result(root)
	_build_message(root)


func populate_stages(labels: Array) -> void:
	if labels.size() > 6:
		_stage_picker = OptionButton.new()
		_stage_picker.custom_minimum_size.x = 250.0
		for index in labels.size():
			_stage_picker.add_item("%02d  %s" % [index + 1, labels[index]])
		_stage_picker.item_selected.connect(func(index: int) -> void: stage_requested.emit(index))
		_jump_row.add_child(_stage_picker)
		return
	for index in labels.size():
		var control := _button(str(index + 1).pad_zeros(2) + "  " + str(labels[index]))
		control.custom_minimum_size.y = 34.0
		control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		control.pressed.connect(func() -> void: stage_requested.emit(index))
		_jump_row.add_child(control)
		stage_buttons.append(control)


func set_stage(index: int, cleared: Array[bool], title: String, goal: String) -> void:
	_title.text = "%02d / %02d   %s" % [index + 1, cleared.size(), title]
	_goal.text = goal
	if _stage_picker:
		_stage_picker.select(index)
	for i in stage_buttons.size():
		var control := stage_buttons[i]
		control.disabled = i == index
		control.modulate = MINT if i == index or cleared[i] else Color.WHITE


func set_era(dual: bool, past: bool, rewind: bool) -> void:
	_era_button.visible = dual
	_era_button.text = "过去 · 切回现代 [Tab]" if past else "现代 · 切到过去 [Tab]"
	_controls.text = "WASD / 方向键  移动" + ("    R  回溯位置" if rewind else "")


func set_status(value: String) -> void:
	_status.text = value
	_status.visible = not value.is_empty()
	_field.offset_top = -94.0 if _status.visible else -64.0


func set_nearby(value: String) -> void:
	_nearby.text = value


func walk() -> void:
	_header.show()
	_field.show()
	_timeline.hide()
	_message.hide()
	_result.hide()
	_shade.hide()
	var focus := get_viewport().gui_get_focus_owner()
	if focus:
		focus.release_focus()


func show_timeline(title: String, help: String, last: float, step: float, value: float, accept: String) -> void:
	_header.hide()
	_field.hide()
	_timeline.show()
	_timeline_title.text = title
	_timeline_help.text = help
	_timeline_help.modulate = MUTED
	timeline_confirm.text = accept
	timeline_confirm.disabled = false
	timeline_slider.set_block_signals(true)
	timeline_slider.max_value = last
	timeline_slider.step = step
	timeline_slider.value = value
	timeline_slider.set_block_signals(false)
	timeline_slider.grab_focus()


func set_timeline_value(value: String) -> void:
	_timeline_value.text = value


func set_timeline_help(value: String) -> void:
	_timeline_help.text = value
	_timeline_help.modulate = Color("#ffcb8d")


func show_message(title: String, body: String, wants_code: bool) -> void:
	_message_title.text = title
	_message_copy.text = body
	_message_copy.modulate = PAPER
	code_input.text = ""
	code_input.visible = wants_code
	message_confirm.text = "检索" if wants_code else "继续"
	_field.hide()
	_shade.show()
	_message.show()
	if wants_code:
		code_input.grab_focus()
	else:
		message_confirm.grab_focus()


func set_message_error(text: String) -> void:
	_message_copy.text = text
	_message_copy.modulate = Color("#ffcb8d")
	code_input.grab_focus()
	code_input.select_all()


func show_result(title: String, final_stage: bool) -> void:
	_field.hide()
	_result.show()
	_result_copy.text = "已完成  ·  " + title
	_next.text = "返回白盒" if final_stage else "下一" + stage_noun
	_next.grab_focus()


func _build_header(root: Control) -> void:
	_header = _wide_panel(root, Control.PRESET_TOP_WIDE, 16.0, 135.0)
	var rows := _stack(_header, 6)
	var navigation := HBoxContainer.new()
	navigation.add_theme_constant_override("separation", 7)
	rows.add_child(navigation)
	var name := _label("时间守望   /   " + location_heading, 19, MINT)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	navigation.add_child(name)
	_era_button = _button("")
	_era_button.hide()
	_era_button.pressed.connect(func() -> void: era_requested.emit())
	navigation.add_child(_era_button)
	var reset := _button("重置本" + stage_noun)
	reset.pressed.connect(func() -> void: reset_requested.emit())
	navigation.add_child(reset)
	var back := _button("返回白盒")
	back.pressed.connect(func() -> void: return_requested.emit())
	navigation.add_child(back)
	_jump_row = HBoxContainer.new()
	_jump_row.add_theme_constant_override("separation", 7)
	rows.add_child(_jump_row)
	var intro := HBoxContainer.new()
	intro.add_theme_constant_override("separation", 16)
	rows.add_child(intro)
	_title = _label("", 18, PAPER)
	_title.custom_minimum_size.x = 188.0
	intro.add_child(_title)
	_goal = _label("", 15, MUTED)
	_goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_goal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	intro.add_child(_goal)


func _build_field(root: Control) -> void:
	_field = _wide_panel(root, Control.PRESET_BOTTOM_WIDE, -64.0, -16.0)
	var rows := _stack(_field, 5)
	var line := HBoxContainer.new()
	rows.add_child(line)
	_nearby = _label("", 18, MINT)
	_nearby.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(_nearby)
	_controls = _label("WASD / 方向键  按画面方向移动     R  回溯位置", 15, MUTED)
	line.add_child(_controls)
	_status = _label("", 15, PAPER)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_status)


func _build_timeline(root: Control) -> void:
	_timeline = _wide_panel(root, Control.PRESET_BOTTOM_WIDE, -88.0, -12.0)
	_timeline.add_theme_stylebox_override("panel", _style(Color("#101c23f2"), Color("#465f61"), 10, 4))
	root.resized.connect(_resize_timeline.bind(root))
	_resize_timeline(root)
	var rows := _stack(_timeline, 2)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 10)
	rows.add_child(heading)
	_timeline_title = _label("", 16, MINT)
	heading.add_child(_timeline_title)
	_timeline_help = _label("", 14, MUTED)
	_timeline_help.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_timeline_help.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	heading.add_child(_timeline_help)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 7)
	rows.add_child(line)
	timeline_slider = HSlider.new()
	timeline_slider.custom_minimum_size.y = 24.0
	timeline_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	timeline_slider.value_changed.connect(func(value: float) -> void: timeline_changed.emit(value))
	line.add_child(timeline_slider)
	timeline_cancel = _button("取消", 3)
	timeline_cancel.pressed.connect(func() -> void: canceled.emit())
	line.add_child(timeline_cancel)
	timeline_confirm = _button("确认", 3)
	timeline_confirm.pressed.connect(func() -> void: continued.emit())
	line.add_child(timeline_confirm)
	_timeline_value = _label("", 14, PAPER)
	_timeline_value.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	rows.add_child(_timeline_value)
	_timeline.hide()


func _resize_timeline(root: Control) -> void:
	var margin := maxf(12.0, (root.size.x - 790.0) * 0.5)
	_timeline.offset_left = margin
	_timeline.offset_right = -margin


func _build_result(root: Control) -> void:
	_result = _wide_panel(root, Control.PRESET_BOTTOM_WIDE, -90.0, -16.0)
	var row := HBoxContainer.new()
	_result.add_child(row)
	_result_copy = _label("", 21, MINT)
	_result_copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_result_copy)
	_next = _button("下一模块")
	_next.pressed.connect(func() -> void: next_requested.emit())
	row.add_child(_next)
	_result.hide()


func _build_message(root: Control) -> void:
	_shade = ColorRect.new()
	_shade.color = Color(0.01, 0.03, 0.04, 0.54)
	root.add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.hide()
	var centered := CenterContainer.new()
	_shade.add_child(centered)
	centered.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_message = PanelContainer.new()
	_message.custom_minimum_size.x = 492.0
	_message.add_theme_stylebox_override("panel", _panel_style())
	centered.add_child(_message)
	var rows := _stack(_message, 12)
	_message_title = _label("", 22, MINT)
	rows.add_child(_message_title)
	_message_copy = _label("", 17, PAPER)
	_message_copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message_copy.custom_minimum_size.x = 440.0
	rows.add_child(_message_copy)
	code_input = LineEdit.new()
	code_input.placeholder_text = "输入档案索引"
	code_input.max_length = 32
	code_input.custom_minimum_size.y = 36.0
	code_input.text_submitted.connect(func(value: String) -> void: code_submitted.emit(value))
	rows.add_child(code_input)
	var line := HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_END
	line.add_theme_constant_override("separation", 8)
	rows.add_child(line)
	var cancel := _button("关闭")
	cancel.pressed.connect(func() -> void: canceled.emit())
	line.add_child(cancel)
	message_confirm = _button("继续")
	message_confirm.pressed.connect(func() -> void:
		if code_input.visible:
			code_submitted.emit(code_input.text)
		else:
			continued.emit()
	)
	line.add_child(message_confirm)


func _wide_panel(root: Control, preset: Control.LayoutPreset, top: float, bottom: float) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style())
	root.add_child(panel)
	panel.set_anchors_and_offsets_preset(preset)
	panel.offset_left = 16.0
	panel.offset_right = -16.0
	panel.offset_top = top
	panel.offset_bottom = bottom
	return panel


func _stack(parent: Control, gap: int) -> VBoxContainer:
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", gap)
	parent.add_child(rows)
	return rows


func _panel_style() -> StyleBoxFlat:
	return _style(Color("#101c23f2"), Color("#465f61"), 14)


func _style(color: Color, edge: Color, pad: int, vertical_pad: int = 8) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = pad
	style.content_margin_right = pad
	style.content_margin_top = vertical_pad
	style.content_margin_bottom = vertical_pad
	return style


func _button(words: String, vertical_pad: int = 8) -> Button:
	var control := Button.new()
	control.text = words
	control.add_theme_font_size_override("font_size", 15)
	control.add_theme_stylebox_override("normal", _style(Color("#233941"), Color("#46646a"), 12, vertical_pad))
	control.add_theme_stylebox_override("hover", _style(Color("#36545b"), Color("#87a9a6"), 12, vertical_pad))
	control.add_theme_stylebox_override("pressed", _style(Color("#314d50"), MINT, 12, vertical_pad))
	control.add_theme_stylebox_override("disabled", _style(Color("#284b49"), Color("#7caca0"), 12, vertical_pad))
	control.add_theme_color_override("font_disabled_color", MINT)
	return control


func _label(words: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = words
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label
