extends "res://scripts/modern/modern_time_lab.gd"

const Level := preload("res://scripts/fort/campaign_level.gd")
const PRESENT_TINT := Color("#fff3db")

@export var levels: Array[PackedScene]

@export_group("过去 · 黄昏日照")
@export var past_sun_rotation_degrees := Vector3(-16.0, -65.0, 0.0)
@export var past_sun_color := Color("#ffb47c")
@export var past_sun_energy := 1.65

@onready var present_player: CharacterBody3D = $Player
@onready var past_player: CharacterBody3D = $PastPlayer
@onready var sunlight: DirectionalLight3D = $KeyLight
@onready var _present_sun_rotation := sunlight.rotation_degrees
@onready var _present_sun_energy := sunlight.light_energy
@onready var _world_environment: WorldEnvironment = $Environment
@onready var _present_environment := _world_environment.environment
@onready var _past_environment: Environment = _present_environment.duplicate()

var in_past := false
var _present_interactions: Array[Dictionary] = []
var _rewind_origin := Vector3.ZERO
var _present_spawn := Vector3.ZERO


func _ready() -> void:
	_past_environment.ambient_light_color = Color("#ddcad0")
	_past_environment.ambient_light_energy = 0.60
	_set_actor(past_player, false)
	hud.era_requested.connect(_switch_era)
	super._ready()


func _stage_count() -> int:
	return levels.size()


func _stage_labels() -> Array:
	var labels: Array[String] = []
	for scene in levels:
		var title := "未命名关卡"
		if scene:
			var state := scene.get_state()
			for property in state.get_node_property_count(0):
				if state.get_node_property_name(0, property) == &"title":
					title = str(state.get_node_property_value(0, property))
					break
		labels.append(title)
	return labels


func _make_stage(index: int) -> Module:
	var scene := levels[index]
	if not scene:
		return null
	var instance := scene.instantiate()
	if instance is Level:
		return instance
	instance.free()
	return null


func _before_stage_load() -> void:
	player.close_readable_note()
	player.close_monologue()
	in_past = false
	_set_actor(past_player, false)
	_set_actor(present_player, true)
	player = present_player
	_pose_query.exclude = [player.get_rid()]
	_present_interactions.clear()


func _after_stage_load() -> void:
	var level := room as Level
	_present_spawn = _spawn
	_present_interactions.assign(interactions)
	if level.past_start:
		past_player.restore_timeline_pose(level.past_start.global_position, "down", false)
	for item in level.era_modules:
		item.changed.connect(set_status)
		item.monologue_requested.connect(_play_monologue)
		item.replay_requested.connect(_open_era_history)
	_refresh_era()
	if not level.opening_monologue_ref.is_empty():
		_play_current_level_line.call_deferred(level.get_instance_id(), level.opening_monologue_ref, "")


func _play_current_level_line(level_id: int, reference: String, fallback: String) -> void:
	if room and room.get_instance_id() == level_id and mode == Mode.WALK:
		_play_monologue(reference, fallback)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.physical_keycode == KEY_TAB and event.is_pressed() and not event.is_echo() and _dual():
		get_viewport().set_input_as_handled()
		_switch_era()


func _dual() -> bool:
	return room is Level and (room as Level).past_start != null


func _switch_era() -> void:
	if not _dual() or mode != Mode.WALK or _player_in_story():
		return
	_set_actor(player, false)
	in_past = not in_past
	player = past_player if in_past else present_player
	_set_actor(player, true)
	_pose_query.exclude = [player.get_rid()]
	_spawn = (room as Level).past_start.global_position if in_past else _present_spawn
	set_status("")
	_refresh_era()
	_refresh_prompt()


func _refresh_era() -> void:
	(room as Level).set_era(in_past)
	sunlight.rotation_degrees = past_sun_rotation_degrees if in_past else _present_sun_rotation
	sunlight.light_color = past_sun_color if in_past else PRESENT_TINT
	sunlight.light_energy = past_sun_energy if in_past else _present_sun_energy
	_world_environment.environment = _past_environment if in_past else _present_environment
	hud.set_era(_dual(), in_past, _rewind_allowed())
	_refresh_actions()


func _set_actor(actor: CharacterBody3D, active: bool) -> void:
	actor.visible = active
	actor.velocity = Vector3.ZERO
	actor.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	actor.set_physics_process(active)
	var viewport: SubViewport = actor.get_node("CharacterCanvas")
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED


func _refresh_actions() -> void:
	var level := room as Level
	interactions.clear()
	if in_past:
		for door in level.doors:
			if not door.opened:
				add_action("打开旧侧门", door.approach.global_position, _open_door.bind(door), 1.18)
		for stair in level.stairs:
			for index in stair.sockets.size():
				var label := ("拆下" if index == stair.support else "检查") + stair.socket_names[index] + "支点"
				add_action(label, stair.sockets[index].global_position, _support_stair.bind(stair, index), 1.18)
	else:
		interactions.assign(_present_interactions)
		for stair in level.stairs:
			if not stair.is_preserved():
				add_action("回放" + stair.title, stair.observation.global_position, _open_era_history.bind(stair), 1.2)
	for item in level.era_modules:
		for action in item.interactions(in_past):
			add_action(action.label, action.marker.global_position, action.action, 1.2)


func _interact() -> void:
	super._interact()
	if mode == Mode.WALK:
		_refresh_actions()


func _open_door(door: Node3D) -> void:
	if door.evidence_note and not door.identified:
		set_status("先回现代读修缮便笺，确认侧门的位置。")
		return
	door.open_door()
	set_status("侧门已经打开。")


func _support_stair(stair: Node3D, index: int) -> void:
	if not stair.observed:
		set_status("先到现代看木斜梯的倒塌经过。")
		return
	stair.support = -1 if stair.support == index else index
	stair.set_past(true)
	set_status("已拆下木撑。" if stair.support < 0 else "已装上木撑。回现代查看结果。")


func _note_opened(note: Node3D) -> void:
	var level := room as Level
	if note == level.required_clue:
		level.clue_read = true
		set_status("已获取指定线索。")
	if not in_past:
		for door in level.doors:
			if door.evidence_note == note:
				door.identified = true


func _open_era_history(track: Node3D) -> void:
	var label: String = track.title
	var value: float = track.replay_value()
	add_timeline(label, player.global_position, value, track.seek,
		func(_time: float) -> String: return track.history_caption(), "拖动查看变化，确认后保留。",
		0.0, 0.0, track.replay_value, track.focus.global_position)
	var index := interactions.size() - 1
	interactions[index].can_commit = track.can_record
	interactions[index].commit = _commit_era_history.bind(track)
	interactions[index].cancel = track.cancel_history
	interactions[index].confirm_text = track.replay_button()
	_open_object(index)


func _commit_era_history(track: Node3D) -> void:
	var reference: String = track.failure_monologue_ref() if track.has_method("failure_monologue_ref") else ""
	var feedback: String = track.commit_history()
	set_status(feedback)
	if not reference.is_empty():
		_play_current_level_line.call_deferred(room.get_instance_id(), reference, feedback)


func _play_monologue(reference: String, fallback: String) -> void:
	var level := room as Level
	if level:
		player.play_monologue(reference, level.past_speaker if in_past else level.future_speaker, fallback)


func _resume_walk() -> void:
	if room is Level:
		_refresh_actions()
	super._resume_walk()


func _rewind_allowed() -> bool:
	var level := room as Level
	return not in_past and level != null and (level.requires_rewind or level.allow_rewind)


func _open_rewind() -> void:
	_rewind_origin = player.global_position
	super._open_rewind()


func _rewind_committed() -> void:
	var level := room as Level
	var displacement := player.global_position - _rewind_origin
	if displacement.length() >= 0.75 and displacement.y >= level.rewind_minimum_rise:
		level.rewound = true
		set_status("已回到先前的位置。")


func _respawn() -> void:
	player.restore_timeline_pose(_spawn, "down", false)
	for item in (room as Level).era_modules:
		item.player_returned_to_start(in_past)
	if _rewind_allowed():
		history = PlayerTimeline.new()
		history.record(player)
	_refresh_actions()
	set_status("已回到本时代的起点。")
