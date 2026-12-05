extends VBoxContainer

var listening := ""
var pad := false
var active: Button
var message := Label.new()
var bindings: Node
var buttons: Array[Button] = []

func _ready() -> void:
	bindings = get_node("/root/ControlBindings")
	add_theme_constant_override("separation", 8)
	add_child(message)
	message.text = "选择键盘或手柄栏中的按键进行修改"
	var header := HBoxContainer.new()
	add_child(header)
	for title in ["操作", "键盘", "Xbox 手柄"]:
		var label := Label.new()
		label.text = title
		if title == "操作":
			label.size_flags_horizontal = SIZE_EXPAND_FILL
		else:
			label.custom_minimum_size.x = 105
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		header.add_child(label)
	for action: String in bindings.ACTIONS:
		var row := HBoxContainer.new()
		add_child(row)
		var label := Label.new()
		label.text = bindings.ACTIONS[action]
		label.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(label)
		for controller in [false, true]:
			var button := Button.new()
			button.custom_minimum_size = Vector2(105, 38)
			button.set_meta("action", action)
			button.set_meta("pad", controller)
			button.pressed.connect(_listen.bind(button))
			row.add_child(button)
			buttons.append(button)
	var reset := Button.new()
	reset.text = "恢复默认按键"
	add_child(reset)
	reset.pressed.connect(func(): message.text = "已恢复默认按键" if bindings.reset() else "保存失败，请重试")
	bindings.changed.connect(_refresh)
	_refresh()
	visibility_changed.connect(func(): listening = ""; _refresh())

func _refresh() -> void:
	for button in buttons:
		button.text = bindings.caption(button.get_meta("action"), button.get_meta("pad"))

func _listen(button: Button) -> void:
	_refresh()
	active = button
	listening = button.get_meta("action")
	pad = button.get_meta("pad")
	button.text = "等待输入"
	message.text = "按下新键或拨动摇杆，Esc / B 取消" if pad else "按下新键，Esc / B 取消"

func _input(event: InputEvent) -> void:
	if listening.is_empty() or not is_visible_in_tree():
		return
	get_viewport().set_input_as_handled()
	if event.is_action_pressed("ui_cancel"):
		message.text = "已取消"
		listening = ""
		_refresh()
		active.grab_focus()
		return
	if event is InputEventJoypadMotion:
		if not pad or absf(event.axis_value) < 0.75:
			return
	elif not event.is_pressed() or event.is_echo() or not (event is InputEventJoypadButton if pad else event is InputEventKey):
		return
	var error: String = bindings.bind_event(listening, event)
	if not error.is_empty():
		message.text = error + "，请换一个键或取消"
		return
	message.text = "已保存"
	listening = ""
	_refresh()
	active.grab_focus()
