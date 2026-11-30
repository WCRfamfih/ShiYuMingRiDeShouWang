extends Node3D

const PlayerTimeline := preload("res://scripts/player_timeline.gd")
const HUD := preload("res://scripts/modern/modern_time_hud.gd")
const Module := preload("res://scripts/modern/modern_module.gd")
const ReadableNote := preload("res://scripts/readable_note.gd")
const WHITEBOX := "res://scenes/whitebox.tscn"
const CAMERA_OFFSET := Vector3(15.0, 15.0, 15.0)
const CAMERA_FOCUS_HEIGHT := Vector3(0.0, 0.9, 0.0)
const CAMERA_FOLLOW_RESPONSE := 8.0

enum Mode { WALK, OBJECT, REWIND, NOTE, CODE, COMPLETE }

@export_range(0.0, 40.0, 0.1, "suffix:m") var follow_camera_size := 0.0

@onready var player: CharacterBody3D = $Player
@onready var player_shape: CollisionShape3D = $Player/CollisionShape3D
@onready var camera: Camera3D = $Camera
@onready var hud: HUD = $HUD
@onready var rooms: Node3D = $Rooms

var mode := Mode.WALK
var stage_index := 0
var cleared: Array[bool] = []
var history := PlayerTimeline.new()
var room: Module
var interactions: Array[Dictionary] = []
var active_object := -1
var selected_sample := 0

var _spawn := Vector3.ZERO
var _goal := ""
var _exit := Vector3.ZERO
var _has_exit := false
var _exit_required: Callable
var _code_expected := ""
var _code_prompt := ""
var _code_success: Callable
var _object_before := 0.0
var _resume_pending := false
var _pose_query := PhysicsShapeQueryParameters3D.new()
var _trail: MeshInstance3D
var _trail_mesh := ImmediateMesh.new()
var _modules: Array[Module] = []


func _ready() -> void:
	for child in rooms.get_children():
		if child is Module:
			_modules.append(child)
	cleared.resize(_stage_count())
	cleared.fill(false)
	rooms.hide()
	rooms.process_mode = Node.PROCESS_MODE_DISABLED
	hud.populate_stages(_stage_labels())
	hud.stage_requested.connect(load_stage)
	hud.reset_requested.connect(func() -> void: load_stage(stage_index))
	hud.return_requested.connect(_return_to_whitebox)
	hud.continued.connect(continue_timeline)
	hud.canceled.connect(_cancel)
	hud.timeline_changed.connect(_change_time)
	hud.code_submitted.connect(_submit_code)
	hud.next_requested.connect(_advance)
	_pose_query.shape = player_shape.shape
	_pose_query.exclude = [player.get_rid()]
	_pose_query.collision_mask = player.collision_mask
	_trail = MeshInstance3D.new()
	_trail.name = "RewindTrail"
	_trail.mesh = _trail_mesh
	var trail_material := StandardMaterial3D.new()
	trail_material.albedo_color = Color("#7de9dc")
	trail_material.roughness = 0.5
	trail_material.emission_enabled = true
	trail_material.emission = trail_material.albedo_color
	trail_material.emission_energy_multiplier = 0.55
	_trail.material_override = trail_material
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_trail)
	if _stage_count() == 0:
		mode = Mode.COMPLETE
		player.set_physics_process(false)
		hud.set_status("请在 Rooms 下添加关卡模块。")
	else:
		load_stage(0)


func _process(delta: float) -> void:
	if follow_camera_size <= 0.0 or room == null:
		return
	var target := player.global_position + CAMERA_FOCUS_HEIGHT + CAMERA_OFFSET
	if mode == Mode.OBJECT and active_object >= 0:
		var preview: Variant = interactions[active_object].preview
		if preview is Vector3:
			target = preview + CAMERA_OFFSET
	var response := CAMERA_FOLLOW_RESPONSE * (1.75 if mode == Mode.REWIND else 1.0)
	camera.global_position = camera.global_position.lerp(target, 1.0 - exp(-response * delta))


func load_stage(index: int) -> void:
	if index < 0 or index >= _stage_count():
		return
	var next := _make_stage(index)
	if next == null:
		push_error("无法实例化关卡模块 %d" % (index + 1))
		return
	_before_stage_load()
	player.close_readable_note()
	player.set_physics_process(false)
	if room:
		remove_child(room)
		room.queue_free()
	stage_index = index
	interactions.clear()
	_has_exit = false
	_exit_required = Callable()
	_goal = ""
	_code_success = Callable()
	_resume_pending = false
	active_object = -1
	selected_sample = 0
	history = PlayerTimeline.new()
	room = next
	add_child(room, true)
	hud.set_status("")
	room.activate(self)
	player.restore_timeline_pose(_spawn, "down", false)
	_after_stage_load()
	history.record(player)
	hud.set_stage(index, cleared, room.title, _goal)
	_resume_walk()


func _stage_count() -> int:
	return _modules.size()


func _stage_labels() -> Array:
	return _modules.map(func(item: Module) -> String: return item.title)


func _make_stage(index: int) -> Module:
	var authored := _modules[index]
	var instance := authored.duplicate() as Module
	if instance:
		instance.transform = global_transform.affine_inverse() * authored.global_transform
	return instance


func _before_stage_load() -> void:
	pass


func _after_stage_load() -> void:
	pass


func set_stage(spawn: Vector3, focus: Vector3, camera_size: float, description: String) -> void:
	_spawn = spawn
	_goal = description
	var following := follow_camera_size > 0.0
	var center := spawn + CAMERA_FOCUS_HEIGHT if following else focus
	camera.global_position = center + CAMERA_OFFSET
	camera.look_at(center, Vector3.UP)
	camera.size = follow_camera_size if following else camera_size * 1.67
	camera.v_offset = 0.0 if following else 0.65
	camera.reset_physics_interpolation()


func add_timeline(label_text: String, at: Vector3, initial: float, apply: Callable, readout: Callable,
		hint: String, reach: float = 1.65, duration: float = 0.0, current: Callable = Callable(),
		preview: Variant = null) -> void:
	interactions.append({
		"label": label_text, "position": at, "reach": reach, "value": initial, "hint": hint,
		"apply": apply, "readout": readout, "duration": duration, "current": current,
		"preview": preview,
	})
	apply.call(initial)


func add_action(label_text: String, at: Vector3, action: Callable, reach: float = 1.65) -> void:
	interactions.append({"label": label_text, "position": at, "reach": reach, "action": action})


func set_exit(at: Vector3, required: Callable = Callable()) -> void:
	_exit = at
	_exit_required = required
	_has_exit = true


func set_status(message: String) -> void:
	hud.set_status(message)


func show_note(title: String, body: String) -> void:
	mode = Mode.NOTE
	_freeze_player()
	hud.show_message(title, body, false)


func ask_code(title: String, prompt: String, correct: String, on_success: Callable) -> void:
	mode = Mode.CODE
	_code_expected = _normalize_code(correct)
	_code_prompt = prompt
	_code_success = on_success
	_freeze_player()
	hud.show_message(title, prompt, true)


func _physics_process(_delta: float) -> void:
	if mode == Mode.REWIND and _resume_pending:
		_resume_pending = false
		_pose_query.transform = player_shape.global_transform.translated(Vector3.UP * 0.03)
		if get_world_3d().direct_space_state.intersect_shape(_pose_query, 1).is_empty():
			history.discard_after(selected_sample)
			_resume_walk()
			_rewind_committed()
		else:
			hud.set_timeline_help("这个位置被当前物体占用。请选择附近可停留的位置。")
	if mode != Mode.WALK or _player_in_story():
		return
	if _rewind_allowed():
		history.record(player)
	if player.global_position.y < _spawn.y - 13.0:
		_respawn()
		return
	if _at_exit() and (not _exit_required.is_valid() or _exit_required.call()):
		mode = Mode.COMPLETE
		cleared[stage_index] = true
		_freeze_player()
		hud.set_stage(stage_index, cleared, room.title, _goal)
		hud.show_result(room.title, stage_index == _stage_count() - 1)
		return
	_refresh_prompt()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.is_pressed() or event.is_echo():
		return
	if _player_in_story():
		return
	var key := (event as InputEventKey).physical_keycode
	if mode == Mode.WALK and event.is_action_pressed("dialogue_interact"):
		_interact()
	elif key == KEY_R and mode in [Mode.WALK, Mode.OBJECT] and _rewind_allowed() and history.last_sample() > 0:
		if mode == Mode.OBJECT and not _confirm_object():
			return
		_open_rewind()
	elif key == KEY_ESCAPE and mode in [Mode.OBJECT, Mode.REWIND, Mode.NOTE, Mode.CODE]:
		_cancel()
	else:
		return
	get_viewport().set_input_as_handled()


func continue_timeline() -> void:
	match mode:
		Mode.REWIND:
			_resume_pending = true
		Mode.OBJECT:
			if _confirm_object():
				_resume_walk()
		Mode.NOTE:
			_resume_walk()


func _rewind_allowed() -> bool:
	return true


func _player_in_story() -> bool:
	return player.is_reading_note() or player.is_playing_monologue()


func _rewind_committed() -> void:
	pass


func _confirm_object() -> bool:
	var track := interactions[active_object]
	if track.has("can_commit") and not track.can_commit.call():
		return false
	if track.has("commit"):
		track.commit.call()
	return true


func _note_opened(_note: Node3D) -> void:
	pass


func _respawn() -> void:
	call_deferred("load_stage", stage_index)


func _interact() -> void:
	var index := _nearest_interaction()
	var note := _nearest_note(index)
	if note and player.open_readable_note(note):
		_note_opened(note)
		hud.set_nearby("")
		return
	if index < 0:
		return
	var interaction := interactions[index]
	if interaction.has("action"):
		interaction.action.call()
	else:
		_open_object(index)


func _open_object(index: int) -> void:
	var interaction := interactions[index]
	active_object = index
	if interaction.current.is_valid():
		interaction.value = interaction.current.call()
	_object_before = interaction.value
	mode = Mode.OBJECT
	_freeze_player()
	var step := 0.001 if interaction.duration > 0.0 else 0.01
	hud.show_timeline(interaction.label + "  /  物体时间线", interaction.hint, 1.0, step,
		interaction.value, interaction.get("confirm_text", "保留当前状态"))
	_show_object_value()


func _nearest_interaction() -> int:
	if not player.is_on_floor():
		return -1
	var candidate := -1
	var closest := INF
	for index in interactions.size():
		var interaction := interactions[index]
		var distance := player.global_position.distance_to(interaction.position)
		if distance <= interaction.reach and distance < closest:
			closest = distance
			candidate = index
	return candidate


func _nearest_note(interaction_index: int) -> Node3D:
	var note := ReadableNote.nearest(player)
	if note and interaction_index >= 0:
		var distance := player.global_position.distance_squared_to(interactions[interaction_index].position)
		if distance <= note.distance_squared_from(player):
			return null
	return note


func _at_exit() -> bool:
	if not _has_exit or not player.is_on_floor():
		return false
	var offset := player.global_position - _exit
	return absf(offset.y) < 0.7 and Vector2(offset.x, offset.z).length() < 1.15


func _refresh_prompt() -> void:
	var index := _nearest_interaction()
	if _nearest_note(index):
		hud.set_nearby("E  阅读纸条")
	elif index >= 0:
		hud.set_nearby("E  " + interactions[index].label)
	elif _at_exit():
		hud.set_nearby("出口尚未就绪")
	else:
		hud.set_nearby("靠近操作点，按 E 交互")


func _open_rewind() -> void:
	mode = Mode.REWIND
	_freeze_player()
	_draw_rewind_trail()
	var latest := history.last_sample()
	hud.show_timeline("女主  /  个人位置回溯", "物体的状态会保留。拖动到要返回的位置。", latest, 1.0, latest, "从这里继续")
	_preview_sample(latest)


func _draw_rewind_trail() -> void:
	_trail_mesh.clear_surfaces()
	var last := history.last_sample()
	var interval := maxi(1, ceili(float(last) / 150.0))
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for index in range(0, last, interval):
		_trail_mesh.surface_add_vertex(history.positions[index] + Vector3.UP * 0.085)
	_trail_mesh.surface_add_vertex(history.positions[last] + Vector3.UP * 0.085)
	_trail_mesh.surface_end()
	_trail.show()


func _preview_sample(index: int) -> void:
	selected_sample = clampi(index, 0, history.last_sample())
	history.show_sample(player, selected_sample)
	hud.set_timeline_value("起点      %.1f / %.1f 秒      现在" % [
		float(selected_sample) / history.sample_rate, float(history.last_sample()) / history.sample_rate])


func _change_time(value: float) -> void:
	if mode == Mode.REWIND:
		_preview_sample(roundi(value))
	elif mode == Mode.OBJECT:
		var interaction := interactions[active_object]
		interaction.value = value
		interaction.apply.call(value)
		_show_object_value()


func _show_object_value() -> void:
	var interaction := interactions[active_object]
	var caption: String = interaction.readout.call(interaction.value)
	hud.timeline_confirm.disabled = interaction.has("can_commit") and not interaction.can_commit.call()
	if interaction.duration > 0.0:
		var seconds := roundi(interaction.value * interaction.duration)
		hud.set_timeline_value("历史  %02d:%02d     %s" % [floori(float(seconds) / 60.0), seconds % 60, caption])
		return
	hud.set_timeline_value("过去   %02d%%   未来        %s" % [roundi(interaction.value * 100.0), caption])


func _freeze_player() -> void:
	player.set_physics_process(false)
	player.restore_timeline_pose(player.global_position, player.facing, player.billboard.flip_h)


func _resume_walk() -> void:
	mode = Mode.WALK
	_resume_pending = false
	_trail.hide()
	hud.walk()
	player.set_physics_process(true)
	_refresh_prompt()


func _cancel() -> void:
	if mode == Mode.REWIND:
		history.show_sample(player, history.last_sample())
	elif mode == Mode.OBJECT:
		var interaction := interactions[active_object]
		if interaction.has("cancel"):
			interaction.cancel.call()
		else:
			_change_time(_object_before)
	if mode in [Mode.OBJECT, Mode.REWIND, Mode.NOTE, Mode.CODE]:
		_resume_walk()


func _submit_code(value: String) -> void:
	if mode != Mode.CODE:
		return
	if _normalize_code(value) != _code_expected:
		hud.set_message_error("没有与这个索引匹配的档案。\n" + _code_prompt)
		return
	var callback := _code_success
	_resume_walk()
	callback.call()


func _normalize_code(value: String) -> String:
	return value.strip_edges().to_upper().replace(" ", "").replace("/", "").replace("-", "").replace("／", "")


func _advance() -> void:
	if stage_index + 1 < _stage_count():
		load_stage(stage_index + 1)
	else:
		_return_to_whitebox()


func _return_to_whitebox() -> void:
	get_tree().change_scene_to_file(WHITEBOX)
