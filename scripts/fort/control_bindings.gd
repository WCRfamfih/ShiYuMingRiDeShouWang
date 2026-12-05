extends Node

signal changed

const PATH := "user://controls.cfg"
const ACTIONS := {
	"move_up": "向上移动", "move_down": "向下移动", "move_left": "向左移动", "move_right": "向右移动",
	"dialogue_interact": "互动 / 对话", "rewind": "回溯位置", "switch_era": "切换时代",
	"look_up": "视野向上", "look_down": "视野向下", "look_left": "视野向左", "look_right": "视野向右",
}
const BUTTON_NAMES := ["A", "B", "X", "Y", "视图", "指南", "菜单", "LS", "RS", "LB", "RB", "↑", "↓", "←", "→"]
const AXIS_NAMES := [["左杆←", "左杆→"], ["左杆↑", "左杆↓"], ["右杆←", "右杆→"], ["右杆↑", "右杆↓"], ["", "LT"], ["", "RT"]]
var defaults := {}
var config := ConfigFile.new()

func _ready() -> void:
	config.load(PATH)
	for action: String in ACTIONS:
		defaults[action] = InputMap.action_get_events(action)
		for slot in ["keyboard","pad"]:
			var saved: Variant = config.get_value(slot, action, "")
			if saved is String and saved != "":
				var input: InputEvent
				var parts: PackedStringArray = saved.split("/")
				if parts.size() != 2 or not parts[1].is_valid_int():
					continue
				var value := parts[1].to_int()
				match parts[0]:
					"key":
						input = InputEventKey.new()
						input.physical_keycode = value
					"button":
						input = InputEventJoypadButton.new()
						input.button_index = value
					"axis":
						if value == 0 or absi(value) > AXIS_NAMES.size():
							continue
						input = InputEventJoypadMotion.new()
						input.axis = absi(value) - 1
						input.axis_value = signi(value)
					_: continue
				if (input is InputEventKey) == (slot == "keyboard"):
					_replace(action, input)

func _replace(action: String, input: InputEvent) -> void:
	Input.action_release(action)
	for old in InputMap.action_get_events(action):
		if (old is InputEventKey) == (input is InputEventKey):
			InputMap.action_erase_event(action, old)
	input.device = -1
	InputMap.action_add_event(action, input)

func bind_event(action: String, event: InputEvent) -> String:
	var input: InputEvent
	var value: String
	if event is InputEventKey:
		input = InputEventKey.new()
		input.physical_keycode = event.physical_keycode
		value = "key/%d" % event.physical_keycode
	elif event is InputEventJoypadButton:
		input = InputEventJoypadButton.new()
		input.button_index = event.button_index
		value = "button/%d" % event.button_index
	elif event is InputEventJoypadMotion:
		if not (action.begins_with("move_") or action.begins_with("look_")):
			return "请按下手柄按钮"
		input = InputEventJoypadMotion.new()
		input.axis = event.axis
		input.axis_value = signf(event.axis_value)
		value = "axis/%d" % ((event.axis + 1) * int(input.axis_value))
	else:
		return "请重新输入"
	if event.is_action_pressed("ui_accept") and action != "dialogue_interact":
		return "此键用于确认"
	if event is InputEventJoypadButton and event.button_index in [JOY_BUTTON_START, JOY_BUTTON_BACK, JOY_BUTTON_GUIDE]:
		return "此键用于系统菜单"
	for other: String in ACTIONS:
		if other != action and InputMap.event_is_action(event, other, true):
			return "此键已用于「%s」" % ACTIONS[other]
	var slot := "keyboard" if input is InputEventKey else "pad"
	var old: Variant = config.get_value(slot, action, "")
	config.set_value(slot, action, value)
	if config.save(PATH) != OK:
		config.set_value(slot, action, old)
		return "保存失败，请重试"
	_replace(action, input)
	changed.emit()
	return ""

func reset() -> bool:
	var empty := ConfigFile.new()
	if empty.save(PATH) != OK:
		return false
	config = empty
	for action: String in ACTIONS:
		Input.action_release(action)
		InputMap.action_erase_events(action)
		for event in defaults[action]:
			InputMap.action_add_event(action, event)
	changed.emit()
	return true

func caption(action: String, pad: bool) -> String:
	for event in InputMap.action_get_events(action):
		if not pad and event is InputEventKey:
			if DisplayServer.get_name() == "headless" or OS.has_feature("dora"):
				return OS.get_keycode_string(event.physical_keycode)
			return OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(event.physical_keycode))
		if pad and event is InputEventJoypadButton:
			var idx: int = event.button_index
			return BUTTON_NAMES[idx] if idx < BUTTON_NAMES.size() else "按钮 %d" % idx
		if pad and event is InputEventJoypadMotion:
			return AXIS_NAMES[event.axis][int(event.axis_value > 0)]
	return "—"
