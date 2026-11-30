@tool
extends "res://scripts/modern/modern_module.gd"

@export_group("水闸与栈桥")
@export var water: Node3D
@export var pontoon: Node3D
@export var hinge: Node3D
@export var cutaway_sections: Array[MeshInstance3D]
@export var shutter: Node3D
@export var spill_blade: Node3D
@export var water_gauge: Node3D
@export var exit_light: MeshInstance3D
@export var ready_material: Material
@export var blocked_material: Material
@export var basin_floor := -2.98
@export var drained_level := -2.74
@export_range(0.0, 1.0, 0.01) var drained_limit := 0.20
@export_range(0.0, 1.0, 0.01) var deployed_limit := 0.86

var _full_level := 0.0
var _pontoon_y := 0.0
var _shutter_y := 0.0
var _blade_y := 0.0
var _folded_angle := 0.0
var _sluice := 1.0
var _fold := 0.0


func _mechanism_parts() -> Array[Node]:
	var parts: Array[Node] = [water, pontoon, hinge, shutter, spill_blade, water_gauge, exit_light]
	parts.append_array(cutaway_sections)
	return parts


func _prepare() -> void:
	_full_level = water.position.y
	_pontoon_y = pontoon.position.y
	_shutter_y = shutter.position.y
	_blade_y = spill_blade.position.y
	_folded_angle = hinge.rotation.z


func _set_water(value: float) -> void:
	_sluice = value
	var surface := lerpf(drained_level, _full_level, value)
	water.position.y = surface
	var depth := surface - basin_floor
	for section in cutaway_sections:
		section.scale.y = depth
		section.position.y = basin_floor + depth * 0.5
	pontoon.position.y = _pontoon_y - 2.33 * (1.0 - smoothstep(0.13, 0.83, value))
	spill_blade.position.y = _blade_y + 1.45 * (1.0 - value)
	water_gauge.position.y = maxf(basin_floor + 0.55, surface + 0.03)
	var clearance := 1.0 - smoothstep(drained_limit, 0.58, value)
	shutter.position.y = _shutter_y + 2.36 * clearance
	_refresh_status_light()


func _set_bridge(value: float) -> void:
	_fold = value
	hinge.rotation.z = lerpf(_folded_angle, 0.0, smoothstep(0.07, deployed_limit, value))
	_refresh_status_light()


func _refresh_status_light() -> void:
	exit_light.material_override = ready_material if can_finish() else blocked_material


func _water_label(value: float) -> String:
	if value <= drained_limit:
		return "低水位 · 出口闸门已打开"
	if value >= 0.83:
		return "高水位 · 浮桥对齐"
	return "浮桥正在下降" if value < 0.60 else "中水位 · 出口仍封闭"


func _bridge_label(value: float) -> String:
	if value >= deployed_limit:
		return "栈桥已放平"
	if value <= 0.07:
		return "栈桥已收起"
	return "栈桥半展开 · 还不能安全通过"


func can_finish() -> bool:
	return _sluice <= drained_limit and _fold >= deployed_limit
