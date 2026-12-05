@tool
extends MeshInstance3D

## The animation positions the top of the water. Bank gates and the outlet
## read that same elevation when the timeline plays, jumps or rewinds.
@export var banks: Node3D
@export var low_level: float
@export var sill_level: float

var _stone: Array[MeshInstance3D] = []
var _hinges: Array[Node3D] = []
var _river: MeshInstance3D
var _mouth: Node3D
var _shutter: Node3D
var _stream: Node3D
var _sheet: MeshInstance3D
var _impact: MeshInstance3D


func _ready() -> void:
	if not is_instance_valid(banks):
		return
	for stone: MeshInstance3D in banks.get_node("Stonework").get_children():
		if stone.mesh.get_script() == preload("res://scenes/fort/campaign/backgrounds/masonry_facing.gd"):
			_stone.append(stone)
	for hinge in banks.get_node("Gates").get_children():
		_hinges.append(hinge)
	_mouth = banks.get_node("Outfall")
	_shutter = _mouth.get_node("Shutter")
	_stream = _mouth.get_node("Stream")
	_sheet = _stream.get_node("Sheet")
	_impact = _stream.get_node("Impact")
	set_notify_transform(true)
	_bind_outer_river.call_deferred()


func _bind_outer_river() -> void:
	if not is_inside_tree():
		return
	var ancestor := banks.get_parent()
	while ancestor != null:
		_river = ancestor.get_node_or_null(^"Background/地貌/背景底面") as MeshInstance3D
		if _river:
			break
		ancestor = ancestor.get_parent()
	if _river:
		var foot: MeshInstance3D = banks.get_node("RiverFooting")
		var top := foot.position.y + foot.mesh.get_aabb().end.y
		var base := banks.to_local(_river_surface()).y - 0.65
		foot.visible = base < top
		if foot.visible:
			foot.scale.y = (top - base) / foot.mesh.get_aabb().size.y
			foot.position.y = (top + base) * 0.5
	_update_basin()


func _river_surface() -> Vector3:
	var box := _river.mesh.get_aabb()
	return _river.to_global(Vector3(box.get_center().x, box.end.y, box.get_center().z))


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and is_instance_valid(_mouth) and is_inside_tree():
		_update_basin()


func _update_basin() -> void:
	var box := mesh.get_aabb()
	var surface := to_global(box.get_center())
	var head := banks.to_local(surface).y
	# Both passage gates seat before the waves can reach the dry threshold.
	var clearance := 1.0 - smoothstep(low_level + 0.015, sill_level - 0.10, head)
	for hinge in _hinges:
		hinge.rotation.y = clearance * float(hinge.get_meta(&"open_angle"))

	var axis := global_basis.x.normalized()
	var half_size := Vector2(box.size.x * global_basis.x.length(), box.size.z * global_basis.z.length()) * 0.5
	# Limit the wet film to the inner face. The receiving river has its own datum.
	var footprint := Vector4(surface.x, surface.z, half_size.x - 0.06, half_size.y - 0.06)
	var datum := Vector4(axis.x, axis.z, surface.y, minf(0.049, half_size.y * 0.013))
	for stone in _stone:
		stone.set_instance_shader_parameter(&"water_footprint", footprint)
		stone.set_instance_shader_parameter(&"water_datum", datum)

	var depth := head - _mouth.position.y
	var discharge := smoothstep(0.035, 0.70, depth)
	var lift := 0.52 * discharge
	_shutter.position.y = lift if _river else 0.0
	if not _river:
		_stream.hide()
		return
	var drop := -_mouth.to_local(_river_surface()).y
	var aperture := maxf(0.0, lift - 0.04)
	_stream.visible = aperture > 0.008 and drop > 0.03
	if not _stream.visible:
		return
	var throw_distance := (0.51 + 0.76 * discharge) * sqrt(2.0 * drop / 9.81)
	var width := 0.91 * sqrt(discharge)
	_sheet.set_instance_shader_parameter(&"jet", Vector4(width, drop, throw_distance, aperture))
	_sheet.custom_aabb = AABB(Vector3(-0.65, -drop - 0.18, -0.21), Vector3(1.3, drop + 0.87, 1.1 + throw_distance))
	_impact.position = Vector3(0.0, -drop + 0.009, 0.625 + throw_distance)
	_impact.scale = Vector3(width * 0.74, 0.23 + 0.31 * discharge, 0.44 + 0.51 * discharge)
