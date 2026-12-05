extends Node3D

const PlayerTimeline := preload("res://scripts/player_timeline.gd")
const HUD := preload("res://scripts/modern/modern_time_hud.gd")
const Module := preload("res://scripts/modern/modern_module.gd")
const ReadableNote := preload("res://scripts/readable_note.gd")
const InteractionHighlight := preload("res://scripts/fort/interaction_highlight.gd")
const FollowCamera := preload("res://scripts/fort/follow_camera.gd")
const WHITEBOX := "res://scenes/whitebox.tscn"
const CAMERA_OFFSET := Vector3(15.0, 15.0, 15.0)
const CAMERA_FOCUS_HEIGHT := Vector3(0.0, 0.9, 0.0)
const CAMERA_FOLLOW_RESPONSE := 8.0

enum Mode { WALK, OBJECT, REWIND, NOTE, CODE, COMPLETE, STAGING }

@export_range(0.0, 40.0, 0.1, "suffix:m") var follow_camera_size := 0.0
@export var highlight_interactions := false

@onready var player: CharacterBody3D = $Player
@onready var player_shape: CollisionShape3D = $Player/CollisionShape3D
@onready var camera: FollowCamera = $Camera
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
var _overview_position := Vector3.ZERO
var _overview_size := 0.0
var _goal := ""
var _exit := Vector3.ZERO
var _departure_landmark: Node3D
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
var _interaction_highlight: InteractionHighlight


func _ready() -> void:
	if follow_camera_size > 0.0:
		hud.add_camera_hint()
	if highlight_interactions:
		_interaction_highlight = InteractionHighlight.new()
	for child in rooms.get_children():
		if child is Module:
			_modules.append(child)
	cleared.resize(_stage_count())
	cleared.fill(false)
	rooms.hide()
	rooms.process_mode = Node.PROCESS_MODE_DISABLED
	if _allows_stage_jump():
		hud.populate_stages(_stage_labels())
	hud.stage_requested.connect(load_stage)
	hud.reset_requested.connect(func() -> void: load_stage(stage_index))
	hud.return_requested.connect(_return_to_whitebox)
	hud.continued.connect(continue_timeline)
	hud.canceled.connect(_cancel)
	hud.interact_requested.connect(_interact)
	hud.rewind_requested.connect(_request_rewind)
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
		load_stage(_initial_stage())


func _initial_stage() -> int:
	return 0


func _allows_stage_jump() -> bool:
	return true


func _is_final_stage() -> bool:
	return stage_index == _stage_count() - 1


func _process(delta: float) -> void:
	if room == null:
		return
	var following := follow_camera_size > 0.0
	var actor := player.get_global_transform_interpolated().origin + CAMERA_FOCUS_HEIGHT
	var target := actor + CAMERA_OFFSET if following else _overview_position
	var target_size := follow_camera_size if following else _overview_size
	if mode == Mode.OBJECT and active_object >= 0:
		var interaction := interactions[active_object]
		var preview: Variant = interaction.preview
		if preview is Vector3:
			if interaction.inspection_size > 0.0:
				var span := camera.global_basis.inverse() * (Vector3(preview) - actor)
				var view := get_viewport().get_visible_rect().size
				target = actor.lerp(preview, 0.62) + CAMERA_OFFSET - camera.global_basis.y * (0.18 + camera.v_offset)
				target_size = maxf(interaction.inspection_size,
					maxf(absf(span.y) + 2.5, (absf(span.x) + 3.1) * view.y / view.x))
			elif following:
				target = preview + CAMERA_OFFSET
	elif mode == Mode.COMPLETE and is_instance_valid(_departure_landmark):
		var landmark := _departure_landmark.global_position + Vector3.UP
		var span := camera.global_basis.inverse() * (landmark - actor)
		var view := get_viewport().get_visible_rect().size
		target = actor.lerp(landmark, 0.5) + CAMERA_OFFSET
		target_size = maxf(5.4, maxf(absf(span.y) + 3.0, (absf(span.x) + 4.0) * view.y / view.x))
	var response := CAMERA_FOLLOW_RESPONSE * (1.75 if mode == Mode.REWIND else 1.0)
	var weight := 1.0 - exp(-response * delta)
	if following and mode == Mode.WALK and not _player_in_story():
		camera.follow(target, delta)
	else:
		camera.frame_subject(target, weight)
	camera.size = lerpf(camera.size, target_size, weight)
	var anchor := player.get_global_transform_interpolated().origin + Vector3.UP * 1.60
	if mode == Mode.OBJECT:
		var track := interactions[active_object]
		anchor = track.preview if track.preview is Vector3 else Vector3(track.position) + Vector3.UP
	if mode in [Mode.REWIND, Mode.OBJECT]:
		var projected := camera.unproject_position(anchor)
		var beside := camera.unproject_position(anchor + camera.global_basis.x * 0.91)
		hud.place_time_caption(projected, not camera.is_position_behind(anchor), maxf(36.0, beside.x - projected.x + 12.0))
	else:
		hud.place_contextual_field(camera.unproject_position(anchor), mode == Mode.WALK and not _player_in_story())


func load_stage(index: int) -> void:
	if index < 0 or index >= _stage_count():
		return
	var next := _make_stage(index)
	if next == null:
		push_error("无法实例化关卡模块 %d" % (index + 1))
		return
	_clear_interaction_highlight()
	_departure_landmark = null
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
	_overview_position = camera.global_position
	_overview_size = camera.size
	camera.reset_follow()
	camera.reset_physics_interpolation()


func add_timeline(label_text: String, at: Vector3, initial: float, apply: Callable, readout: Callable,
		hint: String, reach: float = 1.65, duration: float = 0.0, current: Callable = Callable(),
		preview: Variant = null, targets: Array = [], edit_targets: Array = [], inspection_size := 0.0) -> void:
	interactions.append({
		"label": label_text, "position": at, "reach": reach, "value": initial, "hint": hint,
		"apply": apply, "readout": readout, "duration": duration, "current": current,
		"preview": preview, "inspection_size": inspection_size, "targets": targets,
		"edit_targets": targets if edit_targets.is_empty() else edit_targets,
	})
	apply.call(initial)


func add_action(label_text: String, at: Vector3, action: Callable, reach: float = 1.65,
		targets: Array = []) -> void:
	interactions.append({"label": label_text, "position": at, "reach": reach, "action": action, "targets": targets})


func set_exit(at: Vector3, required: Callable = Callable()) -> void:
	_exit = at
	_exit_required = required
	_has_exit = true


func set_objective(words: String) -> void:
	_goal = words
	hud.set_stage(stage_index, cleared, room.title, words)


func set_status(message: String) -> void:
	hud.set_status(message)


func show_note(title: String, body: String) -> void:
	mode = Mode.NOTE
	_clear_interaction_highlight()
	_freeze_player()
	hud.show_message(title, body, false)


func ask_code(title: String, prompt: String, correct: String, on_success: Callable) -> void:
	mode = Mode.CODE
	_clear_interaction_highlight()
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
		if mode != Mode.OBJECT:
			_clear_interaction_highlight()
		return
	if _rewind_allowed():
		history.record(player)
	if player.global_position.y < _spawn.y - 13.0:
		_respawn()
		return
	if _at_exit() and (not _exit_required.is_valid() or _exit_required.call()):
		mode = Mode.COMPLETE
		_clear_interaction_highlight()
		cleared[stage_index] = true
		_freeze_player()
		hud.set_stage(stage_index, cleared, room.title, _goal)
		_show_completion()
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
	elif event.is_action_pressed("rewind") and mode in [Mode.WALK, Mode.OBJECT]:
		_request_rewind()
	elif key == KEY_ESCAPE and mode in [Mode.OBJECT, Mode.REWIND, Mode.NOTE, Mode.CODE]:
		_cancel()
	else:
		return
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventJoypadButton or not event.is_pressed() or _player_in_story():
		return
	if mode == Mode.WALK and event.is_action_pressed("dialogue_interact"):
		_interact()
	elif mode in [Mode.WALK, Mode.OBJECT] and event.is_action_pressed("rewind"):
		_request_rewind()
	elif mode in [Mode.OBJECT, Mode.CODE, Mode.NOTE, Mode.REWIND] and event.is_action_pressed("ui_cancel"):
		_cancel()
	else:
		return
	get_viewport().set_input_as_handled()


func continue_timeline() -> void:
	match mode:
		Mode.REWIND:
			_resume_pending = true
		Mode.OBJECT:
			var map = interactions[active_object].get("rubbing_map")
			if map:
				if not map.can_take_rubbing():
					return
				map.take_rubbing()
				if map.has_both_rubbings():
					_resume_walk()
					set_status("两张拓片齐了。去箭头下的小牌前交验。")
				else:
					_show_object_value()
			elif _confirm_object():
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
	if mode != Mode.WALK or _player_in_story():
		return
	var index := _nearest_interaction()
	var note := _nearest_note(index)
	if note and player.open_readable_note(note):
		_clear_interaction_highlight()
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
	if _interaction_highlight:
		_interaction_highlight.show_targets(interaction.edit_targets, true)
	_freeze_player()
	var step := 0.001 if interaction.duration > 0.0 else 0.01
	hud.show_timeline(interaction.label, interaction.hint, 1.0, step,
		interaction.value, interaction.get("confirm_text", "定住此刻"),
		"收起旧图" if interaction.has("rubbing_map") else "取消")
	_show_object_value()


func _nearest_interaction() -> int:
	if not player.is_on_floor():
		return -1
	var candidate := -1
	var closest := INF
	for index in interactions.size():
		var interaction := interactions[index]
		var offset := player.global_position - Vector3(interaction.position)
		if interaction.get("horizontal_radius", false):
			if absf(offset.y) > 0.85:
				continue
			offset.y = 0.0
		var distance := offset.length()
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
	var note := _nearest_note(index)
	if note:
		_show_interaction("收集纸条" if note.has_meta("collection_id") else "阅读纸条", [note])
	elif index >= 0:
		var interaction := interactions[index]
		var caption: String = interaction.prompt.call() if interaction.has("prompt") else interaction.label
		_show_interaction(caption, interaction.targets)
	else:
		_clear_interaction_highlight()
		hud.set_nearby("出口尚未就绪" if _at_exit() else "")


func _show_interaction(caption: String, targets: Array) -> void:
	if _interaction_highlight:
		_interaction_highlight.show_targets(targets)
	hud.set_interaction(caption)


func _clear_interaction_highlight() -> void:
	if _interaction_highlight:
		_interaction_highlight.clear()
		hud.set_nearby("")


func _request_rewind() -> void:
	if mode not in [Mode.WALK, Mode.OBJECT] or _player_in_story() or not _rewind_allowed() or history.last_sample() <= 0:
		return
	if mode == Mode.OBJECT and not _confirm_object():
		return
	_open_rewind()


func _open_rewind() -> void:
	mode = Mode.REWIND
	_clear_interaction_highlight()
	_freeze_player()
	_draw_rewind_trail()
	var latest := history.last_sample()
	hud.show_timeline("位置回溯", "选定先前的落脚处，物件保留此刻的状态。", latest, 1.0, latest, "从这里继续", "取消", true)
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
	var caption := "此刻" if selected_sample == history.last_sample() else "先前的落脚处"
	hud.display_time(caption, float(selected_sample) / history.sample_rate)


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
	if interaction.has("rubbing_map"):
		var map = interaction.rubbing_map
		hud.timeline_confirm.text = map.rubbing_caption()
		hud.timeline_confirm.disabled = not map.can_take_rubbing()
	else:
		hud.timeline_confirm.disabled = interaction.has("can_commit") and not interaction.can_commit.call()
	hud.timeline_confirm.visible = not hud.timeline_confirm.disabled
	hud.display_time(caption, interaction.value * interaction.duration if interaction.duration > 0 else -1.0)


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
		hud.set_message_error("没有与这个索引匹配的档案。" + "\n" + _code_prompt)
		return
	var callback := _code_success
	_resume_walk()
	callback.call()


func _normalize_code(value: String) -> String:
	return value.strip_edges().to_upper().replace(" ", "").replace("/", "").replace("-", "").replace("／", "")


func _show_completion() -> void:
	hud.show_result(room.title, _is_final_stage())


func _advance() -> void:
	if stage_index + 1 < _stage_count():
		load_stage(stage_index + 1)
	else:
		_return_to_whitebox()


func _return_to_whitebox() -> void:
	get_tree().change_scene_to_file(WHITEBOX)
