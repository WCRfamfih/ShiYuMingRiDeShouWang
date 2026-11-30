@tool
extends "res://scripts/modern/modern_module.gd"

@export_group("货梯")
@export var lift: Node3D
@export var braces: Array[Node3D]
@export var beacon: MeshInstance3D
@export var aligned_material: Material
@export var lower_material: Material
@export var travel_height := 2.86
@export_range(0.0, 1.0, 0.005) var alignment_limit := 0.015

var _lower_y := 0.0
var _time := 1.0


func _mechanism_parts() -> Array[Node]:
	var parts: Array[Node] = [lift, beacon]
	parts.append_array(braces)
	return parts


func _prepare() -> void:
	_lower_y = lift.position.y


func _set_lift(value: float) -> void:
	_time = value
	var fraction := smoothstep(alignment_limit, 1.0, value)
	lift.position.y = _lower_y + travel_height * (1.0 - fraction)
	beacon.material_override = aligned_material if can_finish() else lower_material
	for index in braces.size():
		var arm := braces[index]
		var side := -1.0 if index % 2 == 0 else 1.0
		var foot := Vector3(arm.position.x, _lower_y - 0.42, lift.position.z + side * 1.05)
		var head := Vector3(arm.position.x, lift.position.y - 0.34, lift.position.z - side * 1.05)
		var extent := head - foot
		arm.position = (foot + head) * 0.5
		arm.quaternion = Quaternion(Vector3.UP, extent.normalized())
		arm.scale = Vector3(1, extent.length(), 1)


func _lift_readout(value: float) -> String:
	if value <= alignment_limit:
		return "展廊高度 · 通道已接通"
	if value > 0.93:
		return "检修层高度 · 展廊断开"
	return "货梯移动中的位置 · 尚未接通"


func can_finish() -> bool:
	return _time <= alignment_limit
