@tool
extends Marker3D

const TimelineObject := preload("res://scripts/fort/timeline_object.gd")

@export var title := "操作点"
@export_range(0.25, 8.0, 0.05) var reach := 1.65
@export_multiline var hint := ""
@export_range(0.0, 1.0, 0.01) var initial_time := 0.0
@export_group("物体动画")
@export var animation_player: AnimationPlayer
@export var animation_name: StringName
@export_group("历史物件")
@export var history_object: TimelineObject
@export var highlight_target: Node3D
## 远端观察点可指定此处实际受影响的物件，供时间线镜头取景。
@export var observation: Node3D
@export_group("模块回调")
@export var apply_method: StringName
@export var readout_method: StringName
@export var action_method: StringName


func bind(lab: Node3D, module: Node3D) -> void:
	if history_object:
		history_object.bind(lab, global_position, reach, highlight_target, observation)
	elif animation_player and animation_player.has_animation(animation_name):
		lab.add_timeline(title, global_position, initial_time, _seek_animation, _read_animation_time, hint, reach)
	elif not action_method.is_empty() and module.has_method(action_method):
		lab.add_action(title, global_position, Callable(module, action_method), reach)
	elif not apply_method.is_empty() and module.has_method(apply_method):
		var readout := _read_animation_time
		if not readout_method.is_empty() and module.has_method(readout_method):
			readout = Callable(module, readout_method)
		lab.add_timeline(title, global_position, initial_time, Callable(module, apply_method), readout, hint, reach)


func _seek_animation(value: float) -> void:
	animation_player.play(animation_name)
	animation_player.pause()
	animation_player.seek(value * animation_player.get_animation(animation_name).length, true)


func _read_animation_time(value: float) -> String:
	if animation_player and animation_player.has_animation(animation_name):
		return "%.2f 秒" % (value * animation_player.get_animation(animation_name).length)
	return "%.0f%%" % (value * 100.0)
