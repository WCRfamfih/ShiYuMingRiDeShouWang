extends CanvasLayer

signal stage_requested(index: int)
signal reset_requested
signal return_requested
signal timeline_changed(value: float)
signal continued
signal canceled
signal code_submitted(value: String)
signal next_requested
signal interact_requested
signal rewind_requested
signal era_requested

const FortHUD := preload("res://scripts/fort/hud_theme.gd")
const ActionHints := preload("res://scripts/fort/action_hints.gd")
const ExitGuide := preload("res://scripts/fort/exit_guide.gd")
const TimeDial := preload("res://scripts/fort/time_dial.gd")
const MINT := Color("#b4ecdf")
const MUTED := Color("#a4bbc0")
const PAPER := Color("#eef4ee")
const FEEDBACK_SECONDS := 4.5
const OBJECTIVE_INSET := 30.0
const OBJECTIVE_MAX_WIDTH := 340.0
const OBJECTIVE_VERTICAL_ANCHOR := 0.39

@export var location_heading := "现代线测试"
@export var stage_noun := "模块"
@export var return_caption := "返回白盒"
@export var contextual_field := false
@export var fort_style := false
@export var side_objective := false

var debug_jump_menu: MenuButton
var stage_buttons: Array[Button] = []
var timeline_value := 0.0
var timeline_limit := 1.0
var _step := 0.001
var _cursor := 0.0
const Tape := preload("res://scripts/fort/tape_loop.gd")
var object_tape := Tape.new()
var self_tape := Tape.new()
var active_tape: Tape
var _hold_time := 0.0
var _exit_guide: ExitGuide
var _dial: TimeDial
var _time_text: Label
var _walk_hints: ActionHints
var _time_hints: ActionHints
var _move_hint: Button
var _interact_hint: Button
var _switch_guide: Button
var _era_hint: Button
var _rewind_hint: Button
var _caption_fade: Tween
var _caption_lift := 0.0
var timeline_confirm: Button
var timeline_cancel: Button
var code_input: LineEdit
var message_confirm: Button

var _accent := MINT
var _muted := MUTED
var _paper := PAPER
var _warning := Color("#ffcb8d")

var _checklist: Label
var _objective: VBoxContainer
var _stage_counter: Label
var _title: Label
var _goal: Label
var _status: Label
var _nearby: Label
var _jump_row: HBoxContainer
var _stage_picker: OptionButton
var _timeline_title: Label
var _timeline_help: Label
var _timeline_value: Label
var _field: PanelContainer
var _feedback_timer: Timer
var _header: PanelContainer
var show_debug_header := true
var _timeline: Control
var _message: PanelContainer
var _message_title: Label
var _message_copy: Label
var _shade: ColorRect
var _result: PanelContainer
var _result_copy: Label
var _next: Button


func _ready() -> void:
	object_tape.clips = Tape.OBJECT
	self_tape.clips = Tape.SELF
	add_child(object_tape)
	add_child(self_tape)
	var root := Control.new()
	if fort_style:
		root.theme = FortHUD.shared()
		_accent = FortHUD.ACCENT
		_muted = FortHUD.MUTED
		_paper = FortHUD.PAPER
		_warning = FortHUD.WARNING
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if side_objective:
		_exit_guide = ExitGuide.new()
		_exit_guide.name = "ExitGuide"
		_exit_guide.hide()
		root.add_child(_exit_guide)
	_build_header(root)
	_build_field(root)
	_build_timeline(root)
	_build_result(root)
	_build_message(root)


func populate_stages(labels: Array) -> void:
	_jump_row.visible = not labels.is_empty()
	if labels.size() > 6:
		_stage_picker = OptionButton.new()
		if fort_style:
			_stage_picker.get_popup().theme = FortHUD.shared()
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
	var progress := "%02d / %02d" % [index + 1, cleared.size()]
	if _stage_counter:
		_stage_counter.text = progress
		_title.text = title
	else:
		_title.text = progress + "   " + title
	_goal.text = goal
	_goal.visible = not goal.is_empty()
	if _stage_picker:
		_stage_picker.select(index)
	for i in stage_buttons.size():
		var control := stage_buttons[i]
		control.disabled = i == index
		control.modulate = _accent if i == index or cleared[i] else Color.WHITE


func set_stair_guide(goal: String, switch_caption: String) -> void:
	if not goal.is_empty():
		_goal.text = goal
	_switch_guide.text = switch_caption
	_switch_guide.visible = not switch_caption.is_empty()


func set_era(dual: bool, past: bool, rewind: bool) -> void:
	_era_hint.visible = dual
	_era_hint.text = "切回现代" if past else "切到过去"
	_rewind_hint.visible = rewind


func set_status(value: String) -> void:
	_status.text = value
	_status.visible = not value.is_empty()
	if _status.visible:
		var font := _status.get_theme_font("font")
		var font_size := _status.get_theme_font_size("font_size")
		var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		_status.custom_minimum_size.x = minf(310.0, ceilf(width))
		_feedback_timer.start()
	else:
		_feedback_timer.stop()


func add_camera_hint() -> void:
	_walk_hints.add_action("鼠标", "右摇杆", "微调视野", Callable(), ["look_up", "look_left", "look_down", "look_right"])


func set_nearby(value: String) -> void:
	_move_hint.show()
	_interact_hint.hide()
	_nearby.text = value
	_nearby.visible = not value.is_empty()


func set_interaction(caption: String) -> void:
	_move_hint.hide()
	_nearby.hide()
	_interact_hint.text = caption
	_interact_hint.show()


func _input(event: InputEvent) -> void:
	if not _timeline or not _timeline.visible:
		return
	if event.is_action_pressed("dialogue_interact") or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		if not timeline_confirm.disabled:
			continued.emit()
	elif event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		canceled.emit()
	elif event is InputEventKey or event is InputEventJoypadButton:
		var direction := int(event.is_action_pressed("move_right") or event.is_action_pressed("ui_right")) - int(event.is_action_pressed("move_left") or event.is_action_pressed("ui_left"))
		if direction:
			seek_time(timeline_value + direction * maxf(_step, timeline_limit * 0.01))
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not _timeline.visible:
		return
	var axis := Input.get_axis("move_left", "move_right")
	var dpad := Input.get_axis("ui_left", "ui_right")
	if absf(dpad) > absf(axis):
		axis = dpad
	if is_zero_approx(axis):
		_hold_time = 0.0
		return
	_hold_time += delta
	if _hold_time > 0.14:
		seek_time(_cursor + axis * timeline_limit * delta * 0.30)


func seek_time(value: float) -> void:
	var next_cursor := clampf(value, 0.0, timeline_limit)
	if active_tape and next_cursor != _cursor:
		active_tape.drive(next_cursor - _cursor)
	_cursor = next_cursor
	_publish_time()


func _publish_time() -> void:
	var next := clampf(snappedf(_cursor, _step), 0.0, timeline_limit)
	if not is_equal_approx(next, timeline_value):
		timeline_value = next
		timeline_changed.emit(next)


func place_exit_guide(camera: Camera3D, anchor: Node3D) -> void:
	if not _exit_guide:
		return
	if not is_instance_valid(anchor) or not anchor.is_visible_in_tree() or not _walk_hints.visible:
		_exit_guide.hide()
		return
	_exit_guide.place(camera, anchor, _header, _objective, _walk_hints)


func place_contextual_field(anchor: Vector2, active: bool) -> void:
	_walk_hints.visible = active
	_field.visible = active and (_interact_hint.visible or _switch_guide.visible or _nearby.visible or _status.visible)
	if _field.visible:
		_place_caption(_field, anchor)


func place_time_caption(anchor: Vector2, in_front: bool, clearance: float) -> void:
	_timeline_value.visible = in_front and not _timeline_value.text.is_empty()
	if _timeline_value.visible:
		_place_caption(_timeline_value, anchor + Vector2.DOWN * _caption_lift, clearance)


func _place_caption(item: Control, anchor: Vector2, clearance := 36.0) -> void:
	var view := get_viewport().get_visible_rect().size
	item.reset_size()
	var left := anchor.x + clearance
	if left + item.size.x > view.x - 18.0:
		left = anchor.x - item.size.x - clearance
	item.position = Vector2(clampf(left, 12.0, maxf(12.0, view.x - item.size.x - 12.0)),
		clampf(anchor.y - item.size.y - 32.0, 14.0, maxf(14.0, view.y - item.size.y - 110.0)))


func walk() -> void:
	if active_tape:
		active_tape.brake()
		active_tape = null
	_header.visible = show_debug_header
	if _objective:
		_objective.show()
	_walk_hints.show()
	_field.hide()
	_timeline.hide()
	_message.hide()
	_result.hide()
	_shade.hide()
	var focus := get_viewport().gui_get_focus_owner()
	if focus:
		focus.release_focus()


func show_timeline(title: String, help: String, last: float, step: float, value: float, accept: String, dismiss := "取消", personal := false) -> void:
	if active_tape:
		active_tape.brake()
	active_tape = self_tape if personal else object_tape
	_header.hide()
	if _objective:
		_objective.hide()
	_field.hide()
	_walk_hints.hide()
	_timeline.show()
	_timeline_value.text = ""
	_timeline_value.hide()
	_timeline_title.text = title
	_timeline_help.text = help
	_timeline_help.add_theme_color_override("font_color", _muted)
	timeline_cancel.text = dismiss
	timeline_confirm.text = accept
	timeline_confirm.disabled = false
	timeline_confirm.show()
	_step = step
	timeline_limit = last
	_cursor = value
	timeline_value = value
	_hold_time = 0.0
	var focus := get_viewport().gui_get_focus_owner()
	if focus:
		focus.release_focus()


func display_time(caption: String, seconds: float) -> void:
	var progress := timeline_value / timeline_limit if timeline_limit > 0.0 else 0.0
	_dial.display(progress, seconds if seconds >= 0 else progress * 60.0)
	_time_text.text = "%02d:%02d" % [floori(seconds / 60.0), floori(seconds) % 60] if seconds >= 0 else ""
	if caption != _timeline_value.text:
		_timeline_value.text = caption
		if _caption_fade:
			_caption_fade.kill()
		_timeline_value.modulate.a = 0.55
		_caption_lift = 7.0
		_caption_fade = create_tween().set_parallel(true)
		_caption_fade.tween_property(self, "_caption_lift", 0.0, 0.26).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_caption_fade.tween_property(_timeline_value, "modulate:a", 1.0, 0.18)


func set_timeline_help(value: String) -> void:
	_timeline_help.text = value
	_timeline_help.add_theme_color_override("font_color", _warning)


func show_message(title: String, body: String, wants_code: bool) -> void:
	if _objective:
		_objective.hide()
	_field.hide()
	_walk_hints.hide()
	_message_title.text = title
	_message_copy.text = body
	_message_copy.add_theme_color_override("font_color", _paper)
	code_input.text = ""
	code_input.visible = wants_code
	message_confirm.text = "检索" if wants_code else "继续"
	_shade.show()
	_message.show()
	if wants_code:
		code_input.grab_focus()
	else:
		message_confirm.grab_focus()


func set_message_error(text: String) -> void:
	_message_copy.text = text
	_message_copy.add_theme_color_override("font_color", _warning)
	code_input.grab_focus()
	code_input.select_all()


func show_departure() -> void:
	if _exit_guide:
		_exit_guide.hide()
	_header.hide()
	if _objective:
		_objective.hide()
	_field.hide()
	_walk_hints.hide()


func show_result(title: String, final_stage: bool, destination := "") -> void:
	show_departure()
	_header.visible = show_debug_header
	_result.show()
	_result_copy.text = "已完成  ·  " + title
	_next.text = return_caption if final_stage else (destination if not destination.is_empty() else "下一" + stage_noun)
	_next.grab_focus()


func _build_header(root: Control) -> void:
	_header = _wide_panel(root, Control.PRESET_TOP_WIDE, 16.0, 66.0 if side_objective else 135.0)
	_header.visible = show_debug_header
	var rows := _stack(_header, 6)
	var navigation := HBoxContainer.new()
	navigation.add_theme_constant_override("separation", 7)
	rows.add_child(navigation)
	var name := _label("时间守望   /   " + location_heading, 19, _accent)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	navigation.add_child(name)
	if side_objective:
		_stage_counter = _label("", 15, _muted)
		_stage_counter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		navigation.add_child(_stage_counter)
	if debug_jump_menu:
		_style_button(debug_jump_menu, 8)
		if fort_style:
			debug_jump_menu.get_popup().theme = FortHUD.shared()
		navigation.add_child(debug_jump_menu)
	var reset := _button("重置本" + stage_noun)
	reset.pressed.connect(func() -> void: reset_requested.emit())
	if side_objective:
		reset.focus_mode = Control.FOCUS_NONE
	navigation.add_child(reset)
	var back := _button(return_caption)
	back.pressed.connect(func() -> void: return_requested.emit())
	if side_objective:
		back.focus_mode = Control.FOCUS_NONE
	navigation.add_child(back)
	_jump_row = HBoxContainer.new()
	_jump_row.add_theme_constant_override("separation", 7)
	rows.add_child(_jump_row)
	_jump_row.hide()
	if side_objective:
		_build_side_objective(root)
		return
	var intro := HBoxContainer.new()
	intro.add_theme_constant_override("separation", 16)
	rows.add_child(intro)
	_title = _label("", 18, _paper)
	_title.custom_minimum_size.x = 188.0
	intro.add_child(_title)
	_goal = _label("", 15, _muted)
	_goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_goal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	intro.add_child(_goal)


func _build_side_objective(root: Control) -> void:
	_objective = VBoxContainer.new()
	_objective.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_objective.add_theme_constant_override("separation", 5)
	root.add_child(_objective)
	_objective.set_anchor_and_offset(SIDE_BOTTOM, OBJECTIVE_VERTICAL_ANCHOR, 0.0)
	_objective.set_anchor_and_offset(SIDE_TOP, OBJECTIVE_VERTICAL_ANCHOR, 0.0)
	_objective.offset_left = OBJECTIVE_INSET

	_title = _label("", 21, _accent)
	_goal = _label("", 16, _paper)
	_checklist = _label("", 15, _paper)
	for line in [_title, _goal, _checklist]:
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.add_theme_color_override("font_outline_color", FortHUD.SHADOW)
		line.add_theme_constant_override("outline_size", 3)
		line.add_theme_constant_override("line_spacing", 4)
		_objective.add_child(line)
	root.resized.connect(_resize_objective.bind(root))
	_resize_objective(root)


func set_checklist(value: String) -> void:
	if _checklist:
		_checklist.text = value


func _resize_objective(root: Control) -> void:
	var width := clampf(root.size.x * 0.45 - OBJECTIVE_INSET, 1.0, OBJECTIVE_MAX_WIDTH)
	_objective.offset_right = OBJECTIVE_INSET + width


func _build_field(root: Control) -> void:
	_walk_hints = ActionHints.new()
	root.add_child(_walk_hints)
	_move_hint = _walk_hints.add_action("WASD", "左摇杆", "移动", Callable(), ["move_up", "move_left", "move_down", "move_right"])
	_rewind_hint = _walk_hints.add_action("R", "X", "回溯位置", func() -> void: rewind_requested.emit(), ["rewind"])
	_era_hint = _walk_hints.add_action("Tab", "Y", "", func() -> void: era_requested.emit(), ["switch_era"])
	_era_hint.hide()
	_field = PanelContainer.new()
	_field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_field.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	root.add_child(_field)
	var rows := _stack(_field, 3)
	var local_actions := ActionHints.new()
	rows.add_child(local_actions)
	_interact_hint = local_actions.add_action("E", "A", "", func() -> void: interact_requested.emit(), ["dialogue_interact"])
	_interact_hint.hide()
	_switch_guide = local_actions.add_action("Tab", "Y", "", func() -> void: era_requested.emit(), ["switch_era"])
	_switch_guide.hide()
	_nearby = _floating_label(rows, 16, FortHUD.PAPER)
	_status = _floating_label(rows, 16, FortHUD.PAPER)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.hide()
	_nearby.hide()
	_field.hide()
	_feedback_timer = Timer.new()
	_feedback_timer.wait_time = FEEDBACK_SECONDS
	_feedback_timer.one_shot = true
	_feedback_timer.timeout.connect(set_status.bind(""))
	add_child(_feedback_timer)


func _floating_label(parent: Control, font_size: int, color: Color) -> Label:
	var label := _label("", font_size, color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_outline_color", FortHUD.SHADOW)
	label.add_theme_constant_override("outline_size", 3)
	parent.add_child(label)
	return label


func _build_timeline(root: Control) -> void:
	_timeline = Control.new()
	_timeline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_timeline)
	_timeline.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var clock := VBoxContainer.new()
	clock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timeline.add_child(clock)
	clock.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	clock.offset_top = -24
	clock.offset_bottom = -24
	clock.grow_horizontal = Control.GROW_DIRECTION_BOTH
	clock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	clock.add_theme_constant_override("separation", 2)

	_dial = TimeDial.new()
	_dial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dial.custom_minimum_size = Vector2(74, 74)
	_dial.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	clock.add_child(_dial)
	_timeline_title = _floating_label(clock, 18, FortHUD.ACCENT)
	_timeline_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_time_text = _floating_label(clock, 16, FortHUD.PAPER)
	_time_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timeline_value = _floating_label(_timeline, 18, FortHUD.PAPER)
	_timeline_value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_timeline_value.custom_minimum_size.x = 234
	_time_hints = ActionHints.new()
	_timeline.add_child(_time_hints)
	_timeline_help = _floating_label(_time_hints, 15, FortHUD.MUTED)
	_timeline_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_timeline_help.custom_minimum_size.x = 258
	_timeline_help.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_time_hints.add_action("A / D", "← / →", "拨动时间", Callable(), ["move_left", "move_right"])
	timeline_confirm = _time_hints.add_action("E", "A", "确认", func() -> void: continued.emit(), ["dialogue_interact"])
	timeline_cancel = _time_hints.add_action("Esc", "B", "收起", func() -> void: canceled.emit())
	_timeline.hide()


func _build_result(root: Control) -> void:
	_result = _wide_panel(root, Control.PRESET_BOTTOM_WIDE, -90.0, -16.0)
	var row := HBoxContainer.new()
	_result.add_child(row)
	_result_copy = _label("", 21, _accent)
	_result_copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_result_copy)
	_next = _button("下一模块", 8, true)
	_next.pressed.connect(func() -> void: next_requested.emit())
	row.add_child(_next)
	_result.hide()


func _build_message(root: Control) -> void:
	_shade = ColorRect.new()
	_shade.color = FortHUD.VEIL if fort_style else Color(0.01, 0.03, 0.04, 0.54)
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
	_message_title = _label("", 22, _accent)
	rows.add_child(_message_title)
	_message_copy = _label("", 17, _paper)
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
	message_confirm = _button("继续", 8, true)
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
	if fort_style:
		return FortHUD.panel(FortHUD.PANEL, FortHUD.EDGE, 14, 8)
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


func _button(words: String, vertical_pad: int = 8, primary := false) -> Button:
	var control := Button.new()
	control.text = words
	if fort_style and primary:
		control.theme_type_variation = &"SealButton"
	_style_button(control, vertical_pad)
	return control


func _style_button(control: Button, vertical_pad: int) -> void:
	control.add_theme_font_size_override("font_size", 15)
	if fort_style:
		return
	control.add_theme_stylebox_override("normal", _style(Color("#233941"), Color("#46646a"), 12, vertical_pad))
	control.add_theme_stylebox_override("hover", _style(Color("#36545b"), Color("#87a9a6"), 12, vertical_pad))
	control.add_theme_stylebox_override("pressed", _style(Color("#314d50"), MINT, 12, vertical_pad))
	control.add_theme_stylebox_override("disabled", _style(Color("#284b49"), Color("#7caca0"), 12, vertical_pad))
	control.add_theme_color_override("font_disabled_color", MINT)


func _label(words: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = words
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label
