@tool
extends Node3D

const ControlPoint := preload("res://scripts/modern/modern_control_point.gd")
const TimelineObject := preload("res://scripts/fort/timeline_object.gd")

@export var title := "新模块"
@export_multiline var description := ""
@export_range(3.0, 50.0, 0.1) var camera_size := 13.0
@export var spawn_point: Marker3D
@export var camera_focus: Marker3D
@export var exit_point: Marker3D
@export var passage_checks: Array[Node]

var lab: Node3D


func activate(host: Node3D) -> void:
	lab = host
	var spawn := spawn_point.global_position if spawn_point else global_position
	var focus := camera_focus.global_position if camera_focus else global_position
	lab.set_stage(spawn, focus, camera_size, description)
	if _has_missing_parts():
		lab.set_status("模块缺少机关节点。请在 Godot 检查模块属性。")
		return
	_prepare()
	for item in find_children("*", "Node3D", true, false):
		if item is TimelineObject:
			item.register(lab)
	for point in find_children("*", "Marker3D", true, false):
		if point is ControlPoint:
			point.bind(lab, self)
	if exit_point:
		lab.set_exit(exit_point.global_position, can_finish)


func _prepare() -> void:
	pass


func _mechanism_parts() -> Array[Node]:
	return []


func _has_missing_parts() -> bool:
	return _mechanism_parts().has(null)


func can_finish() -> bool:
	for check in passage_checks:
		if check == null or not check.has_method("is_satisfied") or not check.is_satisfied():
			return false
	return true


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if not (spawn_point and camera_focus and exit_point):
		warnings.append("请在模块属性中指定起点、镜头焦点和出口。")
	if _has_missing_parts():
		warnings.append("请在模块属性中补齐机关节点引用。")
	return warnings
