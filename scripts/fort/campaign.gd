extends "res://scripts/modern/modern_time_lab.gd"

signal segment_finished
signal stage_started(index: int)
signal note_collected(id: String)

const NOTES := preload("res://data/collectible_notes.json")
const NOTE_CRATE := preload("res://scenes/props/crate_note.tscn")
var collected_notes := {}
var collectible: ReadableNote

const Level := preload("res://scripts/fort/campaign_level.gd")
const RampartSlip := preload("res://scripts/fort/rampart_slip.gd")
const Score := preload("res://scripts/fort/story_music.gd")
var _present_sun_tint := Color("#fff3db")

@export var levels: Array[PackedScene]

@export_group("过去 · 黄昏日照")
@export var past_sun_rotation_degrees := Vector3(-16.0, -65.0, 0.0)
@export var past_sun_color := Color("#ffb47c")
@export var past_sun_energy := 1.65

const THEME_START_LEVEL := 36
@onready var _score: Score = get_node("/root/CampaignScore")
@onready var present_player: CharacterBody3D = $Player
@onready var past_player: CharacterBody3D = $PastPlayer
@onready var sunlight: DirectionalLight3D = $KeyLight
var _present_sun_rotation := Vector3(-46, -34, 0)
var _present_sun_energy := 1.24
@onready var _world_environment: WorldEnvironment = $Environment
@onready var _present_environment: Environment = _world_environment.environment.duplicate()
@onready var _past_environment: Environment = _present_environment.duplicate()

var in_past := false
var _present_interactions: Array[Dictionary] = []
var _rewind_origin := Vector3.ZERO
var _exit_guide_anchor: Node3D
var _present_spawn := Vector3.ZERO
var _first_stage := 0
var _last_stage := -1
var _leaving_with_dialogue := false


func _ready() -> void:
	if not get_parent().has_method("_resume_puzzle"):
		get_node("/root/GameSfx").add_ambience(self)
	_score.set_past(false)
	_set_actor(past_player, false)
	hud.era_requested.connect(_switch_era)
	super._ready()


func configure_segment(first: int, last: int, jump_menu: MenuButton = null) -> void:
	_first_stage = first
	_last_stage = last
	$HUD.show_debug_header = false
	$HUD.location_heading = "永昌堡 · 主线"
	$HUD.return_caption = "主菜单"
	$HUD.debug_jump_menu = jump_menu
	if jump_menu:
		var popup := jump_menu.get_popup()
		popup.about_to_popup.connect(_pause_for_jump_menu)
		popup.popup_hide.connect(_resume_after_jump_menu)


func _pause_for_jump_menu() -> void:
	if mode == Mode.WALK:
		_freeze_player()


func _resume_after_jump_menu() -> void:
	if mode == Mode.WALK:
		player.set_physics_process(true)


func _initial_stage() -> int:
	return _first_stage


func _allows_stage_jump() -> bool:
	return _last_stage < 0


func _is_final_stage() -> bool:
	return _last_stage < 0 and super._is_final_stage()


func _show_completion() -> void:
	var level := room as Level
	hud.set_checklist(level.task_progress(true))
	if _last_stage < 0:
		hud.show_result(level.title, _is_final_stage(), level.departure_prompt)
		return
	hud.show_departure()
	if not level.departure_monologue_ref.is_empty():
		if player.play_monologue(level.departure_monologue_ref, level.past_speaker if in_past else level.future_speaker):
			_departure_landmark = level.get_node_or_null(level.departure_landmark) as Node3D
			if _departure_landmark:
				var direction := _departure_landmark.global_position - player.global_position
				player.pose_staged_step(false, 0.0, direction.dot(camera.global_basis.x) < 0.0)
			_leaving_with_dialogue = true
			return
	_advance()


func _process(delta: float) -> void:
	super._process(delta)
	hud.place_exit_guide(camera, _exit_guide_anchor if mode == Mode.WALK else null)
	if _leaving_with_dialogue and not player.is_playing_monologue():
		_leaving_with_dialogue = false
		_advance()


func _advance() -> void:
	if _last_stage >= 0 and stage_index == _last_stage:
		segment_finished.emit()
	elif stage_index + 1 < _stage_count():
		get_node("/root/LevelTransition").play(load_stage.bind(stage_index + 1))
	else:
		super._advance()


func _return_to_whitebox() -> void:
	if _last_stage >= 0:
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	else:
		_score.leave_for_whitebox()
		super._return_to_whitebox()


func _stage_count() -> int:
	return levels.size()


func _stage_labels() -> Array:
	return level_titles(levels)


static func level_titles(scenes: Array) -> Array[String]:
	var labels: Array[String] = []
	for scene in scenes:
		var title := "未命名关卡"
		if scene:
			var state: SceneState = scene.get_state()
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
	hud.set_stair_guide("", "")
	_leaving_with_dialogue = false
	player.close_readable_note()
	player.close_monologue()
	in_past = false
	_set_actor(past_player, false)
	_set_actor(present_player, true)
	player = present_player
	_pose_query.exclude = [player.get_rid()]
	_present_interactions.clear()


func _after_stage_load() -> void:
	get_node("/root/EraBanner").clear()
	_score.enter_puzzle(stage_index + 1 >= THEME_START_LEVEL)
	var level := room as Level
	_place_collectible()
	_exit_guide_anchor = level.exit_point.get_node_or_null("地标/HudAnchor") if level.exit_point else null
	if not _exit_guide_anchor:
		_exit_guide_anchor = level.exit_point
	_set_atmosphere(level.setting)
	_present_spawn = _spawn
	_present_interactions.assign(interactions)
	if level.past_start:
		past_player.restore_timeline_pose(level.past_start.global_position, "down", false)
	for item in level.era_modules:
		item.changed.connect(set_status)
		item.monologue_requested.connect(_play_monologue)
		item.replay_requested.connect(_open_era_history)
	_refresh_era()
	level.begin_opening.call_deferred()
	stage_started.emit(stage_index)


func _place_collectible() -> void:
	collectible = null
	for anchor in get_tree().get_nodes_in_group("collectible_note_anchor"):
		if not room.is_ancestor_of(anchor):
			continue
		for id: String in NOTES.data:
			var entry: Dictionary = NOTES.data[id]
			if entry.level != stage_index + 1:
				continue
			collectible = NOTE_CRATE.instantiate()
			collectible.note_title = entry.title
			collectible.note_body = entry.body
			collectible.set_meta("collection_id", id)
			anchor.add_child(collectible)
			if collected_notes.has(id):
				_stow_collectible()
			return

func _stow_collectible() -> void:
	collectible.remove_from_group(ReadableNote.GROUP)
	collectible.paper.hide()

func _play_current_level_line(level_id: int, reference: String, fallback: String) -> void:
	if room and room.get_instance_id() == level_id and mode == Mode.WALK:
		_play_monologue(reference, fallback)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("switch_era") and _dual() and mode == Mode.WALK and not _player_in_story():
		get_viewport().set_input_as_handled()
		_switch_era()


func _at_exit() -> bool:
	return player == present_player and not in_past and super._at_exit() and (room as Level).exit_point.is_visible_in_tree()


func _refresh_prompt() -> void:
	if _at_exit():
		var book := (room as Level).missing_book()
		if book:
			_clear_interaction_highlight()
			hud.set_nearby("林知微需要先取到%s，才能离开。" % book.object_name)
			return
	super._refresh_prompt()
	if stage_index == 3:
		_update_stair_guide()


func _update_stair_guide() -> void:
	var stair = (room as Level).stairs[0]
	var socket: String = stair.socket_names[stair.weak_socket]
	if not stair.observed:
		if in_past:
			hud.set_stair_guide("先查清哪边松了，再动木撑。", "回现代看倒塌经过")
		else:
			hud.set_stair_guide("靠近倒梯，回放到踏板刚歪的那一刻，记下松脱处。", "")
	elif in_past and not stair.is_preserved():
		hud.set_stair_guide("走到木梯底部的%s支点，装上木撑。" % socket, "")
	elif in_past:
		hud.set_stair_guide("木撑已经就位，回现代看看梯子。", "回现代查看木梯")
	elif not stair.is_preserved():
		hud.set_stair_guide("%s榫口先松了。回到过去加固它。" % socket, "切到过去加固")
	else:
		hud.set_stair_guide("木梯修好了。沿梯上二层，从巡查道离开。", "")


func _dual() -> bool:
	return room is Level and (room as Level).past_start != null


func _switch_era() -> void:
	if not _dual() or mode != Mode.WALK or _player_in_story():
		return
	_set_actor(player, false)
	get_node("/root/GameSfx").play(preload("res://assets/audio/sfx/切换时代.ogg"), -10.0)
	in_past = not in_past
	player = past_player if in_past else present_player
	_set_actor(player, true)
	_pose_query.exclude = [player.get_rid()]
	_spawn = (room as Level).past_start.global_position if in_past else _present_spawn
	set_status("")
	_refresh_era()
	if not in_past:
		_show_stair_result()
	_refresh_prompt()


func _show_stair_result() -> void:
	var restored := ""
	for stair in (room as Level).stairs:
		if stair.support < 0:
			continue
		if not stair.is_preserved():
			set_status("%s仍然倒塌。回过去把木撑换到%s支点。" % [stair.title, stair.socket_names[stair.weak_socket]])
			return
		restored = stair.title
	if not restored.is_empty():
		set_status("%s完好，可以通行。" % restored)


# The camera sits about 26 m from the player. Start the colour wash behind
# that plane, keeping the path, evidence and both characters clear of the haze.
func _set_atmosphere(setting: Level.Setting) -> void:
	var quay := setting == Level.Setting.QUAY
	var courtyard := setting == Level.Setting.COURTYARD
	# Near the water the sky provides a broad fill. The enclosed alleys take
	# a narrower rake of sun, leaving blue-violet shade under the timber eaves.
	match setting:
		Level.Setting.QUAY:
			_present_sun_rotation = Vector3(-39, -17, 0)
			_present_sun_tint = Color("#e0efe9")
			_present_sun_energy = 1.11
			_present_environment.ambient_light_color = Color("#aac9d5")
			_present_environment.ambient_light_energy = 0.83
		Level.Setting.COURTYARD:
			_present_sun_rotation = Vector3(-37, -57, 0)
			_present_sun_tint = Color("#ffdfb1")
			_present_sun_energy = 1.27
			_present_environment.ambient_light_color = Color("#b2bdd3")
			_present_environment.ambient_light_energy = 0.70
		_:
			_present_sun_rotation = Vector3(-46, -34, 0)
			_present_sun_tint = Color("#fff0d5")
			_present_sun_energy = 1.20
			_present_environment.ambient_light_color = Color("#b9c4cc")
			_present_environment.ambient_light_energy = 0.75
	_past_environment.ambient_light_color = Color("#afb7cc") if courtyard else Color("#b7c3d0")
	_past_environment.ambient_light_energy = 0.61 if courtyard else 0.67
	_present_environment.fog_light_color = Color("#99babd") if quay else Color("#b6bab3")
	_past_environment.fog_light_color = Color("#cda99b") if quay else Color("#d7b7a0")
	for air: Environment in [_present_environment, _past_environment]:
		air.fog_enabled = true
		air.fog_mode = Environment.FOG_MODE_DEPTH
		air.fog_depth_begin = 25.5 if quay else 27.0
		air.fog_depth_end = 44.0 if quay else 55.0
		air.fog_density = 0.39 if quay else 0.26
		air.fog_sky_affect = 0.0


func _refresh_era() -> void:
	if _dual():
		get_node("/root/EraBanner").enter(in_past)
	_score.set_past(in_past)
	(room as Level).set_era(in_past)
	sunlight.rotation_degrees = past_sun_rotation_degrees if in_past else _present_sun_rotation
	sunlight.light_color = past_sun_color if in_past else _present_sun_tint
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
	hud.set_checklist(level.task_progress(false))
	interactions.clear()
	if in_past:
		for door in level.doors:
			if not door.opened:
				add_action("打开旧侧门", door.approach.global_position, _open_door.bind(door), 1.18, [door.hinge])
		for stair in level.stairs:
			for index in stair.sockets.size():
				var operation := "检查"
				if stair.observed:
					operation = "拆下" if index == stair.support else "加固"
				var label := operation + stair.socket_names[index] + "支点"
				add_action(label, stair.sockets[index].global_position, _support_stair.bind(stair, index), 1.18, stair.support_highlight(index))
	else:
		interactions.assign(_present_interactions)
		for stair in level.stairs:
			if not stair.is_preserved():
				add_action("回放" + stair.title, stair.observation.global_position, _open_era_history.bind(stair), 1.2, [stair])
	for item in level.era_modules:
		for action in item.interactions(in_past):
			add_action(action.label, action.get("center", action.marker.global_position), action.action,
				action.get("radius", 1.2), action.targets)
			if action.has("radius"):
				interactions.back().horizontal_radius = true


func _interact() -> void:
	super._interact()
	if mode == Mode.WALK:
		_refresh_actions()


func _open_door(door: Node3D) -> void:
	if door.evidence_note and not door.identified:
		set_status("先回现代读修缮便笺，确认侧门的位置。")
		return
	door.open_door()
	set_status("侧门已经打开。切回现代，让林知微从侧门前往出口。" if door.persist_opening else "侧门已经打开。")


func _support_stair(stair: Node3D, index: int) -> void:
	if not stair.observed:
		set_status("先到现代看木斜梯的倒塌经过。")
		return
	stair.support = -1 if stair.support == index else index
	stair.set_past(true)
	if stair.support < 0:
		set_status("已拆下木撑。")
	elif stair.is_preserved():
		set_status("已加固%s支点。切回现代查看结果。" % stair.socket_names[index])
	else:
		set_status("木撑装在%s。回放中先松脱的是%s榫口。" % [stair.socket_names[index], stair.socket_names[stair.weak_socket]])


func _note_opened(note: Node3D) -> void:
	if note == collectible:
		var id: String = note.get_meta("collection_id")
		collected_notes[id] = true
		_stow_collectible()
		note_collected.emit(id)
		return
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
		func(_time: float) -> String: return track.history_caption(), "找出变化发生的那一刻。",
		0.0, 0.0, track.replay_value, track.focus.global_position, [track])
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
	level.register_rewind(_rewind_origin, player.global_position)
	hud.set_checklist(level.task_progress(false))


func _respawn() -> void:
	if room is RampartSlip and not room.rewound:
		load_stage(stage_index)
		return
	player.restore_timeline_pose(_spawn, "down", false)
	for item in (room as Level).era_modules:
		item.player_returned_to_start(in_past)
	if _rewind_allowed():
		history = PlayerTimeline.new()
		history.record(player)
	_refresh_actions()
	set_status("已回到本时代的起点。")
