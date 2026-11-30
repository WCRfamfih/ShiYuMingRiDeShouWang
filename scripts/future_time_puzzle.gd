extends Node3D

const PlayerTimeline := preload("res://scripts/player_timeline.gd")
const WHITEBOX := "res://scenes/whitebox.tscn"
const CONSOLE_REACH := 1.65
const BRIDGE_ALIGNED_THROUGH := 0.30

enum Mode { WALK, OBJECT, REWIND, COMPLETE }

@onready var player: CharacterBody3D = $Player
@onready var console: Node3D = $LowerDeck/Console
@onready var bridge_motion: AnimationPlayer = $BridgeMotion
@onready var exit: Area3D = $Exit
@onready var player_shape: CollisionShape3D = $Player/CollisionShape3D
@onready var hint: Label = %Hint
@onready var tools: PanelContainer = %TimelinePanel
@onready var timeline_title: Label = %TimelineTitle
@onready var timeline_help: Label = %TimelineHelp
@onready var slider: HSlider = %TimeSlider
@onready var time_readout: Label = %TimeReadout
@onready var resume: Button = %Resume
@onready var cancel: Button = %Cancel
@onready var result: PanelContainer = %Result

var history := PlayerTimeline.new()
var mode := Mode.WALK
var object_time := 0.0
var selected_sample := 0
var resume_requested := false
var resume_query := PhysicsShapeQueryParameters3D.new()


func _ready() -> void:
	resume_query.shape = player_shape.shape
	resume_query.exclude = [player.get_rid()]
	resume_query.collision_mask = player.collision_mask
	object_time = bridge_motion.get_animation("bridge").length
	bridge_motion.play("bridge")
	bridge_motion.pause()
	bridge_motion.seek(object_time, true)
	history.record(player)
	slider.value_changed.connect(_on_time_changed)
	resume.pressed.connect(_continue)
	cancel.pressed.connect(_cancel)
	%Reset.pressed.connect(_restart)
	%Retry.pressed.connect(_restart)
	%Back.pressed.connect(_return_to_whitebox)
	%FinishBack.pressed.connect(_return_to_whitebox)


func _physics_process(_delta: float) -> void:
	if mode == Mode.REWIND and resume_requested:
		resume_requested = false
		if _selected_pose_is_clear():
			history.discard_after(selected_sample)
			_close_panel()
		else:
			timeline_help.text = "该位置被物体占用。请选择附近可停留的位置。"
	if mode != Mode.WALK or player.is_reading_note():
		return
	history.record(player)
	if exit.overlaps_body(player) and player.is_on_floor():
		mode = Mode.COMPLETE
		player.set_physics_process(false)
		player.restore_timeline_pose(player.global_position, player.facing, player.billboard.flip_h)
		hint.text = "已抵达检修站出口"
		result.show()
		%Retry.grab_focus()
		return
	_update_hint()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or mode == Mode.COMPLETE:
		return
	var key := (event as InputEventKey).physical_keycode
	if key == KEY_R and mode != Mode.REWIND and history.last_sample() > 0:
		_open_rewind()
	elif event.is_action_pressed("dialogue_interact") and mode == Mode.WALK and _at_console():
		_open_object_timeline()
	elif key == KEY_ESCAPE and mode != Mode.WALK:
		_cancel()
	else:
		return
	get_viewport().set_input_as_handled()


func _at_console() -> bool:
	return player.is_on_floor() and player.global_position.distance_to(console.global_position) < CONSOLE_REACH


func _update_hint() -> void:
	if _at_console():
		hint.text = "E  操作检修台     R  回溯位置"
	elif player.global_position.y < -1.9:
		hint.text = "走近检修台操作升降桥"
	elif object_time <= BRIDGE_ALIGNED_THROUGH:
		hint.text = "升降桥已接通，沿上层通道前往出口"
	else:
		hint.text = "通道断开，先到下层检修台"


func _open_object_timeline() -> void:
	mode = Mode.OBJECT
	timeline_title.text = "升降桥 · 物体时间线"
	timeline_help.text = "往左拖动，将桥降回与上层通道对齐的状态。"
	_configure_slider(bridge_motion.get_animation("bridge").length, 0.01, object_time)
	resume.text = "完成调整"
	cancel.hide()
	_show_panel()
	_update_object_readout()


func _open_rewind() -> void:
	mode = Mode.REWIND
	selected_sample = history.last_sample()
	timeline_title.text = "玩家 · 位置回溯"
	_configure_slider(selected_sample, 1.0, selected_sample)
	resume.text = "从这里继续"
	cancel.show()
	_show_panel()
	_preview_position(selected_sample)


func _configure_slider(last: float, step: float, value: float) -> void:
	slider.set_block_signals(true)
	slider.max_value = last
	slider.step = step
	slider.value = value
	slider.set_block_signals(false)


func _show_panel() -> void:
	player.set_physics_process(false)
	player.restore_timeline_pose(player.global_position, player.facing, player.billboard.flip_h)
	hint.hide()
	tools.show()
	slider.grab_focus()


func _on_time_changed(value: float) -> void:
	if mode == Mode.OBJECT:
		object_time = value
		bridge_motion.seek(value, true)
		_update_object_readout()
	elif mode == Mode.REWIND:
		_preview_position(roundi(value))


func _update_object_readout() -> void:
	time_readout.text = "过去                         %.2f 秒                         未来" % object_time


func _preview_position(index: int) -> void:
	selected_sample = index
	history.show_sample(player, index)
	var elapsed := float(index) / history.sample_rate
	var duration := float(history.last_sample()) / history.sample_rate
	time_readout.text = "开始                %.1f / %.1f 秒                现在" % [elapsed, duration]
	timeline_help.text = "拖到想回去的位置再继续行动。升降桥会保留当前状态。"


func _continue() -> void:
	if mode == Mode.REWIND:
		resume_requested = true
	elif mode == Mode.OBJECT:
		_close_panel()


func _cancel() -> void:
	if mode == Mode.REWIND:
		history.show_sample(player, history.last_sample())
	_close_panel()


func _close_panel() -> void:
	mode = Mode.WALK
	resume_requested = false
	tools.hide()
	hint.show()
	player.set_physics_process(true)
	_update_hint()


func _selected_pose_is_clear() -> bool:
	# Keep floor contacts out of the overlap check.
	resume_query.transform = player_shape.global_transform.translated(Vector3.UP * 0.025)
	return get_world_3d().direct_space_state.intersect_shape(resume_query, 1).is_empty()


func _restart() -> void:
	get_tree().reload_current_scene()


func _return_to_whitebox() -> void:
	get_tree().change_scene_to_file(WHITEBOX)
