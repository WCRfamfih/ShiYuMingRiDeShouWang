@tool
extends "res://scripts/modern/modern_module.gd"

@export_group("巡检机器人与卷帘门")
@export var robot: Node3D
@export var pressure_pad: Node3D
@export var sensor: MeshInstance3D
@export var shutter: StaticBody3D
@export var shutter_slats: Array[Node3D]
@export var active_material: Material
@export var idle_material: Material
@export var shutter_travel := 2.39
@export_range(0.0, 1.0, 0.005) var dock_limit := 0.09

var _parking_position: Vector3
var _dock_position: Vector3
var _shutter_y := 0.0
var _slat_heights := PackedFloat32Array()
var _time := 1.0


func _mechanism_parts() -> Array[Node]:
	var parts: Array[Node] = [robot, pressure_pad, sensor, shutter]
	parts.append_array(shutter_slats)
	return parts


func _prepare() -> void:
	_parking_position = robot.position
	_dock_position = robot.get_parent_node_3d().to_local(pressure_pad.global_position)
	_dock_position.y = _parking_position.y
	_shutter_y = shutter.position.y
	for slat in shutter_slats:
		_slat_heights.append(slat.position.y)


func _set_robot(value: float) -> void:
	_time = value
	robot.position = _dock_position.lerp(_parking_position, value)
	var opened := can_finish()
	sensor.material_override = active_material if opened else idle_material
	shutter.position.y = _shutter_y + shutter_travel if opened else _shutter_y
	for index in shutter_slats.size():
		var slat := shutter_slats[index]
		var open_y := minf(_slat_heights[index] + shutter_travel, _shutter_y + 1.26 + index * 0.003)
		slat.position.y = open_y if opened else _slat_heights[index]


func _robot_readout(value: float) -> String:
	if value <= dock_limit:
		return "感应板持续受压 · 卷帘门开启"
	if value >= 0.90:
		return "返回车位 · 卷帘门关闭"
	return "机器人正在巡检 · 感应板空置"


func can_finish() -> bool:
	return _time <= dock_limit
