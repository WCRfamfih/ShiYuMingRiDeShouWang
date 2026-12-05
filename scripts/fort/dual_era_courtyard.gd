extends Node3D

const SideDoor := preload("res://scripts/fort/era_side_door.gd")
const TimberStair := preload("res://scripts/fort/era_timber_stair.gd")
const EraModule := preload("res://scripts/fort/dual_era_module.gd")
const ReadableNote := preload("res://scripts/readable_note.gd")
const FollowCamera := preload("res://scripts/fort/follow_camera.gd")
const WHITEBOX := "res://scenes/whitebox.tscn"
const COURSES := [
	["后院旧梯", "res://scenes/fort/dual_era/playtest.tscn"],
	["账房封存", "res://scenes/fort/dual_era/archive.tscn"],
	["河埠栈渡", "res://scenes/fort/dual_era/ferry.tscn"],
]

@export var past_set: Node3D
@export var future_set: Node3D
@export var exit_point: Marker3D
## 可选。指定需要在现代保留完好的楼梯。
@export var exit_stair: TimberStair
@export var goal_module: EraModule
@export var course_title := "后院旧梯"
@export var finish_text := "已到达二层   ·   木梯留到了现代"
@export var reset_below := -8.0
@export var past_speaker := "守望者"
@export var future_speaker := "调查者"

@onready var past_player = $PastPlayer
@onready var future_player = $FuturePlayer
@onready var camera: FollowCamera = $Camera
@onready var sun: DirectionalLight3D = $Sun
@onready var environment: Environment = $Environment.environment
@onready var hud: CanvasLayer = $HUD
@onready var switch_button: Button = hud.get_node("%SwitchEra")
@onready var objective: Label = hud.get_node("%Objective")
@onready var era_title: Label = hud.get_node("%EraTitle")
@onready var prompt: Label = hud.get_node("%Prompt")
@onready var message: Label = hud.get_node("%Message")
@onready var replay_panel: Control = hud.get_node("%Replay")
@onready var walk_panel: Control = hud.get_node("%WalkPanel")
@onready var slider: HSlider = hud.get_node("%HistorySlider")
@onready var record_button: Button = hud.get_node("%Record")
@onready var past_spawn: Vector3 = past_player.global_position
@onready var future_spawn: Vector3 = future_player.global_position

var in_past := false
var complete := false
var doors: Array[SideDoor] = []
var stairs: Array[TimberStair] = []
var modules: Array[EraModule] = []
var replay: Node3D
var nearby: Dictionary = {}
var message_remaining := 0.0


func _ready() -> void:
	for item in find_children("*", "Node3D", true, false):
		if item is SideDoor:
			doors.append(item)
		elif item is TimberStair:
			stairs.append(item)
		elif item is EraModule:
			modules.append(item)
			item.changed.connect(_on_mechanism_changed)
			item.monologue_requested.connect(_play_monologue)
			item.replay_requested.connect(_open_replay)
	_setup_level_navigation()
	hud.get_node("%Heading").text = "永昌堡   /   " + course_title
	hud.get_node("%Done").text = finish_text
	switch_button.pressed.connect(_switch_era)
	hud.get_node("%Restart").pressed.connect(func() -> void: get_tree().reload_current_scene())
	hud.get_node("%Back").pressed.connect(_return_to_whitebox)
	hud.get_node("%FinishBack").pressed.connect(_return_to_whitebox)
	hud.get_node("%CloseReplay").pressed.connect(_close_replay)
	record_button.pressed.connect(_confirm_history)
	slider.value_changed.connect(_scrub_history)
	_refresh_era()
	camera.global_position = _camera_target()


func _setup_level_navigation() -> void:
	var picker: OptionButton = hud.get_node("%CoursePicker")
	picker.add_item("选关")
	picker.set_item_disabled(0, true)
	var current_index := -1
	for index in COURSES.size():
		picker.add_item(COURSES[index][0])
		if COURSES[index][1] == scene_file_path:
			current_index = index
	picker.select(current_index + 1)
	picker.item_selected.connect(func(index: int) -> void: _go_to_course(index - 1))
	var next: Button = hud.get_node("%FinishNext")
	next.visible = current_index >= 0 and current_index + 1 < COURSES.size()
	if next.visible:
		next.text = "下一关 · " + COURSES[current_index + 1][0]
		next.pressed.connect(_go_to_course.bind(current_index + 1))


func _go_to_course(index: int) -> void:
	get_tree().change_scene_to_file(COURSES[index][1])


func _process(delta: float) -> void:
	var weight := 1.0 - exp(-6.5 * delta)
	var speaking: bool = _player().is_playing_monologue()
	if not replay and not complete and not speaking and not _player().is_reading_note():
		camera.follow(_camera_target(), delta)
	else:
		camera.frame_subject(_camera_target(), weight)
	var target_size := 7.6 if replay else (9.7 if speaking else 11.4)
	camera.size = lerpf(camera.size, target_size, weight)
	walk_panel.visible = not replay and not complete and not speaking
	if message_remaining > 0.0:
		message_remaining -= delta
		if message_remaining <= 0.0:
			message.text = ""


func _camera_target() -> Vector3:
	var player_position: Vector3 = _player().get_global_transform_interpolated().origin
	var target := Vector3(clampf(player_position.x * 0.44, -2.25, 2.35), 0.75,
		clampf(player_position.z * 0.36, -1.55, 1.42))
	if replay:
		target = replay.focus.global_position + Vector3(0.0, 0.0, 0.44)
	elif _player().is_playing_monologue():
		target = player_position + Vector3.UP * 1.18
	return target + camera.global_basis.z * 17.0


func _physics_process(_delta: float) -> void:
	var player = _player()
	if complete or replay or player.is_reading_note() or player.is_playing_monologue():
		return
	if player.global_position.y < reset_below:
		player.restore_timeline_pose(past_spawn if in_past else future_spawn, "down", false)
		nearby.clear()
		for module in modules:
			module.player_returned_to_start(in_past)
		_on_mechanism_changed("已回到本时代的起点。")
		return
	var ready_to_exit := (not exit_stair or exit_stair.is_preserved()) and (not goal_module or goal_module.can_finish())
	if not in_past and is_instance_valid(exit_point) and ready_to_exit:
		var difference: Vector3 = player.global_position - exit_point.global_position
		if absf(difference.y) < 0.3 and Vector2(difference.x, difference.z).length() < 0.75:
			_finish()
			return
	nearby = _nearby_interaction(player)
	prompt.text = "E  " + nearby.label if not nearby.is_empty() else "靠近纸条或机关"


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.is_pressed() or event.is_echo() or _player().is_reading_note() or _player().is_playing_monologue():
		return
	if event.physical_keycode == KEY_TAB and not replay and not complete:
		get_viewport().set_input_as_handled()
		_switch_era()
	elif event.is_action_pressed("ui_cancel") and replay:
		get_viewport().set_input_as_handled()
		_close_replay()


func _unhandled_key_input(event: InputEvent) -> void:
	if complete or replay or nearby.is_empty() or event.is_echo() or not event.is_action_pressed("dialogue_interact"):
		return
	get_viewport().set_input_as_handled()
	nearby.action.call()


func _nearby_interaction(player: CharacterBody3D) -> Dictionary:
	if not player.is_on_floor():
		return {}
	var note := ReadableNote.nearest(player)
	var best := {}
	if note:
		best = {"label": "阅读纸条", "action": _read_note.bind(note), "distance": note.distance_squared_from(player)}
	if in_past:
		for door in doors:
			if not door.opened:
				best = _prefer(best, player, door.approach, "检查旧侧门", _use_door.bind(door))
		for stair in stairs:
			for index in stair.sockets.size():
				var title := "检查" + stair.socket_names[index] + "支点"
				if stair.observed:
					title = ("拆下" if index == stair.support else "加固") + stair.socket_names[index] + "支点"
				best = _prefer(best, player, stair.sockets[index], title, _use_socket.bind(stair, index))
	else:
		for stair in stairs:
			if not stair.is_preserved():
				best = _prefer(best, player, stair.observation, "回放" + stair.title + "的历史", _open_replay.bind(stair))
	for module in modules:
		for action in module.interactions(in_past):
			if action.has("radius"):
				var offset := player.global_position - Vector3(action.center)
				var distance := Vector2(offset.x, offset.z).length_squared()
				if absf(offset.y) <= 0.85 and distance <= action.radius * action.radius and distance < best.get("distance", INF):
					best = {"label": action.label, "action": action.action, "distance": distance}
			else:
				best = _prefer(best, player, action.marker, action.label, action.action)
	return best


func _prefer(best: Dictionary, player: CharacterBody3D, point: Marker3D, title: String, action: Callable) -> Dictionary:
	var distance := player.global_position.distance_squared_to(point.global_position)
	if distance > 1.15 * 1.15 or distance >= best.get("distance", INF):
		return best
	var eye := Vector3.UP * 0.92
	var ray := PhysicsRayQueryParameters3D.create(player.global_position + eye, point.global_position + eye,
		player.collision_mask, [player.get_rid()])
	if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		return best
	return {"label": title, "action": action, "distance": distance}


func _read_note(note: Node3D) -> void:
	if not _player().open_readable_note(note):
		return
	if not in_past:
		for door in doors:
			if door.evidence_note == note:
				door.identified = true
		_update_objective()


func _use_door(door: SideDoor) -> void:
	if door.evidence_note and not door.identified:
		_show_message("先到现代读修缮记录，确认这扇门通往哪里。")
		return
	door.open_door()
	_show_message("侧门打开了。穿过夹院，去木梯两侧找支点。")
	_update_objective()


func _use_socket(stair: TimberStair, index: int) -> void:
	if not stair.observed:
		_show_message("两侧看起来都完整。到现代回放楼梯倒塌的过程。")
		return
	stair.support = -1 if stair.support == index else index
	stair.set_past(true)
	_show_message("已经拆下木撑。" if stair.support == -1 else "已在%s装上木撑。切回现代看看结果。" % stair.socket_names[index])
	_update_objective()


func _open_replay(track: Node3D) -> void:
	replay = track
	nearby.clear()
	_player().movement_locked = true
	walk_panel.hide()
	replay_panel.show()
	switch_button.disabled = true
	hud.get_node("%HistoryTitle").text = track.title + "  /  历史回放"
	record_button.text = track.replay_button()
	var time: float = track.replay_value()
	slider.set_value_no_signal(time)
	_scrub_history(time)
	slider.grab_focus()


func _scrub_history(value: float) -> void:
	if not replay:
		return
	replay.seek(value)
	hud.get_node("%HistoryText").text = replay.history_caption()
	record_button.disabled = not replay.can_record()


func _confirm_history() -> void:
	if not replay or not replay.can_record():
		return
	var monologue_ref: String = replay.failure_monologue_ref() if replay is TimberStair else ""
	var feedback: String = replay.commit_history()
	_end_history()
	if monologue_ref.is_empty():
		_on_mechanism_changed(feedback)
	else:
		_play_monologue(monologue_ref, feedback)


func _close_replay() -> void:
	if not replay:
		return
	replay.cancel_history()
	_end_history()


func _end_history() -> void:
	replay = null
	_player().movement_locked = false
	replay_panel.hide()
	walk_panel.show()
	switch_button.disabled = false
	slider.release_focus()


func _switch_era() -> void:
	if replay or complete or _player().is_reading_note() or _player().is_playing_monologue():
		return
	get_node("/root/GameSfx").play(preload("res://assets/audio/sfx/切换时代.ogg"), -10.0)
	in_past = not in_past
	nearby.clear()
	message.text = ""
	_refresh_era()


func _refresh_era() -> void:
	get_node("/root/EraBanner").enter(in_past)
	_set_present(past_set, in_past)
	_set_present(future_set, not in_past)
	_set_present(past_player, in_past)
	_set_present(future_player, not in_past)
	for door in doors:
		door.set_past(in_past)
	for stair in stairs:
		stair.set_past(in_past)
	for module in modules:
		module.set_past(in_past)
	var color := Color("#ffdbab") if in_past else Color("#b9e5ed")
	era_title.modulate = color
	sun.light_color = Color("#ffdaad") if in_past else Color("#fff5e0")
	environment.ambient_light_color = Color("#e3c9b1") if in_past else Color("#a5c5d9")
	switch_button.text = "切换到现代 · Tab" if in_past else "切换到过去 · Tab"
	era_title.text = "过去  /  守望者" if in_past else "现代  /  调查者"
	_update_objective()


func _update_objective() -> void:
	if goal_module:
		objective.text = goal_module.objective_text(in_past)
		return
	var door: SideDoor = doors[0] if not doors.is_empty() else null
	var stair: TimberStair = exit_stair
	if in_past:
		if door and not door.opened:
			objective.text = "按修缮便笺找到旧侧门，进入夹院。" if door.identified else "切回现代，找一找旧侧门的线索。"
		elif stair and stair.support >= 0:
			objective.text = "木撑已装好。切回现代看看楼梯保住了没有。"
		elif stair and stair.observed:
			objective.text = "加固" + stair.socket_names[stair.weak_socket] + "支点，再回现代验证。"
		else:
			objective.text = "夹院通了。到现代查清木梯为什么倒塌。"
	elif stair and stair.is_preserved():
		objective.text = "木梯保存下来了。沿梯上二层，走到终点。"
	elif stair and stair.observed:
		objective.text = "楼梯尚未保存。到过去调整木撑，再回来看。"
	elif door and not door.identified:
		objective.text = "读木箱上的修缮便笺，找到旧侧门的线索。"
	else:
		objective.text = "从临街缺口绕到庭院，回放木楼梯的历史。"


func _set_present(node: Node3D, active: bool) -> void:
	if not node:
		return
	node.visible = active
	node.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	if node is CharacterBody3D:
		node.velocity = Vector3.ZERO
		node.get_node("CharacterCanvas").render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED


func _player() -> CharacterBody3D:
	return past_player if in_past else future_player


func _show_message(value: String) -> void:
	message.text = value
	message_remaining = 5.5


func _on_mechanism_changed(value: String) -> void:
	nearby.clear()
	_show_message(value)
	_update_objective()


func _play_monologue(reference: String, fallback: String) -> void:
	nearby.clear()
	_update_objective()
	if _player().play_monologue(reference, past_speaker if in_past else future_speaker, fallback):
		message.text = ""
		walk_panel.hide()


func _finish() -> void:
	complete = true
	_player().movement_locked = true
	objective.text = "本关已完成。"
	nearby.clear()
	walk_panel.hide()
	switch_button.disabled = true
	hud.get_node("%FinishPanel").show()


func _return_to_whitebox() -> void:
	get_tree().change_scene_to_file(WHITEBOX)
