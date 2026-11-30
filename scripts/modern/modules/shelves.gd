@tool
extends "res://scripts/modern/modern_module.gd"

@export_group("档案架")
@export var west_shelf: Node3D
@export var east_shelf: Node3D
@export var west_travel := 2.60
@export var east_travel := 2.41

var _west_x := 0.0
var _east_x := 0.0


func _mechanism_parts() -> Array[Node]:
	return [west_shelf, east_shelf]


func _prepare() -> void:
	_west_x = west_shelf.position.x
	_east_x = east_shelf.position.x


func _east_offset(value: float) -> float:
	return east_travel * (smoothstep(0.27, 0.44, value) - smoothstep(0.56, 0.74, value))


func _apply_shelf_time(value: float) -> void:
	west_shelf.position.x = _west_x + west_travel * smoothstep(0.08, 0.28, value)
	east_shelf.position.x = _east_x + _east_offset(value)


func _shelf_readout(value: float) -> String:
	if _east_offset(value) >= 1.35:
		return "中途对位    右侧借阅通道已对齐"
	if value <= 0.15:
		return "初始停靠    左侧检修通道开放"
	if value >= 0.74:
		return "末端停靠    右侧借阅通道关闭"
	return "档案架移位中    观察右门前的开口"
