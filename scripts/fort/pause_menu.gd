extends CanvasLayer

const FortHUD := preload("res://scripts/fort/hud_theme.gd")
const Save := preload("res://scripts/fort/campaign_save.gd")
const Sidebar := preload("res://scenes/fort/menu_sidebar.tscn")
const SidebarButton := preload("res://scripts/fort/sidebar_button.gd")
var drawer := preload("res://scripts/fort/menu_drawer.gd").new()
var content: VBoxContainer
var feedback: Label
var resume: Button
var previous_focus: Control
var categories := {}
var current_page := ""
var collection_reader: CanvasLayer


func _ready() -> void:
	add_to_group("audible_menu")
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	var shade := ColorRect.new()
	shade.theme = Theme.new()
	shade.theme.default_font = preload("res://assets/fort/menu_font.tres")
	shade.color = Color("#24171760")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sidebar := Sidebar.instantiate()
	shade.add_child(drawer)
	shade.add_child(sidebar)
	sidebar.get_node("Title").material.set_shader_parameter("spread", 1.25)
	var rows: VBoxContainer = sidebar.get_node("MenuCenter/Pages")
	resume = SidebarButton.add(rows, "继续游戏", _resume)
	for page: String in ["游戏","画面","音频","操控"]:
		categories[page] = SidebarButton.add(rows, page, _page.bind(page))
	content = drawer.rows
	hide()


func _button(rows: Container, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 44
	rows.add_child(button)
	button.pressed.connect(action)
	return button


func _unhandled_input(event: InputEvent) -> void:
	var start: bool = event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START and event.pressed
	if event.is_echo() or not (start or event.is_action_pressed("ui_cancel")):
		return
	if get_node("/root/LevelTransition").visible:
		return
	if collection_reader and collection_reader.visible:
		get_viewport().set_input_as_handled()
		collection_reader.close()
		return
	if visible:
		if start or not drawer.visible:
			_resume()
		elif current_page in ["读取", "收藏纸条"]:
			_page("游戏")
		else:
			drawer.hide()
			categories[current_page].grab_focus()
	elif not get_tree().paused:
		previous_focus = get_viewport().gui_get_focus_owner()
		get_tree().paused = true
		drawer.hide()
		show()
		resume.grab_focus()
	get_viewport().set_input_as_handled()


func _resume() -> void:
	hide()
	get_tree().paused = false
	if is_instance_valid(previous_focus) and previous_focus.is_visible_in_tree():
		previous_focus.grab_focus()


func _page(page: String) -> void:
	current_page = page
	if page == "操控":
		drawer.controls()
		return
	if page in ["画面", "音频"]:
		drawer.settings(page == "画面")
		return
	drawer.open(page)
	feedback = Label.new()
	match page:
		"游戏":
			_button(content, "收藏纸条　%d / 12" % get_parent().collected_notes.size(), _page.bind("收藏纸条"))
			_button(content,"重新开始本关卡",_restart).add_to_group("important_ui")
			_button(content,"读取存档",_page.bind("读取"))
			_button(content,"保存存档",_save.bind("stay")).add_to_group("important_ui")
			_button(content,"保存并返回主界面",_save.bind("menu")).add_to_group("important_ui")
			_button(content,"保存并返回桌面",_save.bind("desktop")).add_to_group("important_ui")
		"收藏纸条":
			var library: Dictionary = preload("res://data/collectible_notes.json").data
			for id: String in library:
				if get_parent().collected_notes.has(id):
					var entry: Dictionary = library[id]
					_button(content, entry.title, _reread.bind(entry))
			if content.get_child_count() == 0:
				feedback.text = "尚未收集到纸条"
			_button(content, "返回", _page.bind("游戏"))
		"读取":
			for state in Save.list_runs():
				var date := Time.get_datetime_string_from_unix_time(int(state.updated) + Time.get_time_zone_from_system().bias * 60)
				_button(content,state.title + "　" + date.replace("T"," "),_load_slot.bind(state)).add_to_group("important_ui")
			if content.get_child_count() == 0:
				feedback.text = "暂无存档"
			_button(content,"返回",_page.bind("游戏"))
	content.add_child(feedback)
	drawer.focus_first()


func _reread(entry: Dictionary) -> void:
	if not collection_reader:
		collection_reader = preload("res://scenes/ui/note_reader.tscn").instantiate()
		collection_reader.layer = layer + 1
		add_child(collection_reader)
	collection_reader.open(entry.title, entry.body)

func _restart() -> void:
	_resume()
	get_node("/root/LevelTransition").play(get_parent().restart_current)


func _load_slot(state: Dictionary) -> void:
	_resume()
	get_node("/root/LevelTransition").play(get_parent().restore_checkpoint.bind(state))


func _save(destination: String) -> void:
	var state: Dictionary = get_parent().pause_checkpoint()
	if Save.write(state) != OK:
		feedback.text = "保存失败，请检查磁盘空间后重试"
		return
	feedback.text = "已保存至关卡起点"
	if destination == "stay":
		return
	_resume()
	if destination == "menu":
		get_tree().change_scene_to_file(Save.MENU)
	else:
		get_tree().quit()
