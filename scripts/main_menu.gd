extends Control

const ActionHints := preload("res://scripts/fort/action_hints.gd")
const Save := preload("res://scripts/fort/campaign_save.gd")
const Campaign := preload("res://scripts/fort/story_campaign.gd")
const CAMPAIGN_SCENE := "res://scenes/fort/story_campaign.tscn"
const PAPER_WHITE := Color("#fff3df")
const FOCUS_GOLD := Color("#ffe4a8")

const MUTED := Color("#ecd4bd")

@onready var pages: VBoxContainer = $Navigation/MenuCenter/Pages

var _saves: Array[Dictionary] = []
var _page := ""
var _launching := false


var drawer := preload("res://scripts/fort/menu_drawer.gd").new()
var category: Button
var _intro := true
var _wallpaper_time := 0.0
@onready var _camera: Camera3D = $"Fort/取景镜头"
@onready var _camera_origin := _camera.position - _camera.basis.x * 4.5


func _ready() -> void:
	get_node("/root/EraBanner").clear()
	get_node("/root/GameSfx").add_ambience(self)
	add_child(drawer)
	move_child(drawer, $Navigation.get_index())
	_update_intro_prompt()
	Input.joy_connection_changed.connect(func(_device: int, _connected: bool): _update_intro_prompt())
	$Navigation.theme = theme.duplicate()
	$Navigation.theme.set_color("font_color", "Label", PAPER_WHITE)
	get_node("/root/CampaignScore").enter_menu()
	_camera.position = _camera_origin
	if get_tree().has_meta("return_from_credits"):
		get_tree().remove_meta("return_from_credits")
		_intro = false
		$Intro.hide()
		$Navigation.show()
		$Navigation/Title.material.set_shader_parameter("spread", 1.25)
		_show_menu()
		_reveal_after_credits()
		return
	$Intro/Title.modulate.a = 0
	$Intro/Prompt.modulate.a = 0
	var fade := create_tween()
	fade.tween_property($Intro/Title,"modulate:a",1.0,0.85)
	fade.tween_property($Intro/Prompt,"modulate:a",1.0,0.35)


func _reveal_after_credits() -> void:
	var curtain := ColorRect.new()
	curtain.color = Color.BLACK
	add_child(curtain)
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	$Navigation.process_mode = Node.PROCESS_MODE_DISABLED
	var fade := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fade.tween_interval(0.12)
	fade.tween_property(curtain, "color:a", 0.0, 0.85)
	await fade.finished
	curtain.queue_free()
	$Navigation.process_mode = Node.PROCESS_MODE_INHERIT
	pages.get_node("Credits").grab_focus()


func _update_intro_prompt() -> void:
	# Dora forwards controller input even when Godot cannot enumerate the device.
	if OS.has_feature("dora") and Input.get_connected_joypads().is_empty():
		$Intro/Prompt.text = "点击或按 A 继续"
		return
	$Intro/Prompt.text = "按 A 继续" if not Input.get_connected_joypads().is_empty() else "点　击　任　意　处"


func _process(delta: float) -> void:
	if _intro:
		return
	_wallpaper_time += delta
	_camera.position = _camera_origin + _camera.basis.x * sin(_wallpaper_time * 0.12) * 0.42


func _input(event: InputEvent) -> void:
	if not _intro or not event.is_pressed() or event.is_echo():
		return
	if not (event is InputEventMouseButton or event is InputEventScreenTouch or event.is_action_pressed("ui_accept") or event.is_action_pressed("dialogue_interact")):
		return
	ActionHints.using_pad = event is InputEventJoypadButton
	_intro = false
	get_viewport().set_input_as_handled()
	$Navigation.show()
	_show_menu()
	$Navigation.position.x = -$Navigation.size.x
	var reveal := create_tween().set_parallel(true)
	reveal.tween_property($Intro,"modulate:a",0.0,0.55)
	reveal.tween_property($Navigation,"position:x",0.0,0.72).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	reveal.tween_property($Navigation/Title.material,"shader_parameter/spread",1.25,0.92).set_delay(0.22)
	reveal.chain().tween_callback($Intro.hide)


func _show_menu() -> void:
	_begin_page("menu")
	_saves = Save.list_runs()
	var latest := _latest_unfinished()
	var resume := _button(pages, "继续游戏", _start_campaign.bind(latest), not latest.is_empty())
	resume.add_to_group("important_ui")
	resume.name = "ContinueGame"
	resume.disabled = latest.is_empty()
	resume.visible = not latest.is_empty()
	if not latest.is_empty():
		resume.tooltip_text = latest.title
	var start := _button(pages, "新游戏", _new_game, latest.is_empty())
	start.add_to_group("important_ui")
	start.name = "NewGame"
	var load_save := _button(pages, "从存档开始", _show_saves)
	load_save.name = "LoadGame"
	load_save.disabled = _saves.is_empty()
	_button(pages, "设置", _show_settings).name = "Settings"
	_button(pages, "开发者名单", _show_credits).name = "Credits"
	_button(pages, "退出游戏", func() -> void: get_tree().quit()).name = "ExitGame"
	if resume.disabled:
		start.grab_focus()
	else:
		resume.grab_focus()


func _latest_unfinished() -> Dictionary:
	for save in _saves:
		if not save.finished:
			return save
	return {}


func _new_game() -> void:
	_start_campaign(Save.new_run())


func _start_campaign(checkpoint: Dictionary) -> void:
	if checkpoint.is_empty() or _launching:
		return
	_launching = true
	get_node("/root/LevelTransition").play(_enter_campaign.bind(checkpoint))


func _enter_campaign(checkpoint: Dictionary) -> void:
	if ResourceLoader.load_threaded_request(CAMPAIGN_SCENE, "PackedScene") != OK:
		_launching = false
		push_error("无法开始加载主线场景")
		return
	while ResourceLoader.load_threaded_get_status(CAMPAIGN_SCENE) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
	var scene := ResourceLoader.load_threaded_get(CAMPAIGN_SCENE) as PackedScene
	if scene == null:
		_launching = false
		push_error("无法加载主线场景")
		return
	var run := scene.instantiate() as Campaign
	run.configure_save(checkpoint)
	if get_tree().change_scene_to_node(run) != OK:
		_launching = false
		run.free()
		push_error("无法进入主线")


func _show_saves() -> void:
	_begin_page("saves", "从存档开始")
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = minf(389.0, float(_saves.size()) * 78.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pages.add_child(scroll)
	scroll.follow_focus = true
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)
	for save in _saves:
		var date := Time.get_datetime_string_from_unix_time(int(save.updated) + Time.get_time_zone_from_system().bias * 60)
		var detail := date.replace("T", " ").left(16)
		if save.finished:
			detail += "　已通关"
		var slot := _button(list, save.title + "\n" + detail, _start_campaign.bind(save))
		slot.add_theme_font_size_override("font_size", 16)
		slot.custom_minimum_size.y = 68.0
		slot.add_to_group("important_ui")
		slot.alignment = HORIZONTAL_ALIGNMENT_LEFT
		slot.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_button(pages, "返回", _show_menu).grab_focus()


func _show_settings() -> void:
	_begin_page("settings", "设置")
	var video := _button(pages, "画面", _settings_page.bind(true))
	video.name = "Video"
	video.grab_focus()
	_button(pages, "音频", _settings_page.bind(false)).name = "Audio"
	_button(pages, "操控", _controls_page).name = "Controls"
	_button(pages, "返回", _show_menu)


func _controls_page() -> void:
	_page = "controls"
	category = pages.get_node("Controls")
	drawer.controls()


func _settings_page(graphics: bool) -> void:
	_page = "video" if graphics else "audio"
	category = pages.get_node("Video" if graphics else "Audio")
	drawer.settings(graphics)


func _show_credits() -> void:
	if _launching:
		return
	_launching = true
	get_node("/root/LevelTransition").play(func(): get_tree().change_scene_to_file("res://scenes/fort/credits.tscn"))


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if _page != "menu":
		if drawer.visible:
			drawer.hide()
			_page = "settings"
			category.grab_focus()
		else:
			_show_menu()
		get_viewport().set_input_as_handled()


func _begin_page(page: String, heading := "") -> void:
	drawer.hide()
	_page = page
	for child in pages.get_children():
		pages.remove_child(child)
		child.queue_free()
	if not heading.is_empty():
		_label(pages, heading, 29, PAPER_WHITE)


func _button(parent: Control, caption: String, action: Callable, primary := false) -> Button:
	return preload("res://scripts/fort/sidebar_button.gd").add(parent, caption, action, 23 if _page == "menu" else 20)


func _style(fill: Color, edge: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	return style


func _label(parent: Control, caption: String, size: int, color := PAPER_WHITE) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", size)
	parent.add_child(label)
	return label
