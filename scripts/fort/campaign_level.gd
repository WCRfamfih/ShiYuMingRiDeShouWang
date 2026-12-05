@tool
extends "res://scripts/modern/modern_module.gd"

const SideDoor := preload("res://scripts/fort/era_side_door.gd")
const TimberStair := preload("res://scripts/fort/era_timber_stair.gd")
const EraModule := preload("res://scripts/fort/dual_era_module.gd")
const EvidenceCache := preload("res://scripts/fort/era_evidence_cache.gd")
const WaterCrossing := preload("res://scripts/fort/era_water_crossing.gd")
const InspectionMap := preload("res://scripts/fort/inspection_map.gd")
const InteractionSign := preload("res://assets/fort/brush/street_sign.tscn")

enum Setting { STREET, QUAY, COURTYARD }
@export var setting := Setting.STREET

@export var past_start: Marker3D
@export var past_set: Node3D
@export var future_set: Node3D
@export var exit_in_past := false
@export var allow_rewind := false
@export var requires_rewind := false
@export_range(0.0, 5.0, 0.05) var rewind_minimum_rise := 0.0
@export var required_clue: Node3D
## Optional monologue node from the screenplay editor. Played on entering this level.
@export var opening_monologue_ref := ""
@export var departure_prompt := ""
@export var departure_monologue_ref := ""
@export_node_path("Node3D") var departure_landmark: NodePath
@export var future_speaker := "调查者"
@export var past_speaker := "守望者"

var _site_art := preload("res://scripts/fort/site_era_art.gd").new()

var doors: Array[SideDoor] = []
var stairs: Array[TimberStair] = []
var era_modules: Array[EraModule] = []
var rewound := false
var clue_read := false
var in_past := false


func _prepare() -> void:
	_site_art.bind(self)
	for item in find_children("*", "Node3D", true, false):
		if item is SideDoor:
			doors.append(item)
		elif item is TimberStair:
			stairs.append(item)
		elif item is EraModule:
			era_modules.append(item)
	if not lab.highlight_interactions:
		return
	for marker in find_children("*", "Marker3D", true, false):
		_hide_marker_art(marker)
		if marker is ControlPoint and marker.history_object and not marker.highlight_target:
			marker.highlight_target = _add_sign(marker, "水位观察")
	for item in find_children("*", "Node3D", true, false):
		if item is InspectionMap and item.verification_marker and not item.verification_highlight:
			item.verification_highlight = _add_sign(item.verification_marker, "核对路线")
		elif item is EvidenceCache:
			for index in item.modern_inspection_points.size():
				var point: Marker3D = item.modern_inspection_points[index]
				var caption: String = item.slot_names[index] if index < item.slot_names.size() else "巡查记录"
				item.modern_inspection_highlights.append(_add_sign(point, caption) if point else null)
		elif item is WaterCrossing and item.relay_display is Marker3D:
			item.relay_highlight = _add_sign(item.relay_display, "水位观察")


func _hide_marker_art(marker: Marker3D) -> void:
	var had_ring := false
	for child in marker.get_children():
		if child is MeshInstance3D and child.mesh is TorusMesh:
			child.hide()
			had_ring = true
	if had_ring:
		for child in marker.get_children():
			if child is Label3D:
				child.hide()


func _add_sign(marker: Marker3D, caption: String) -> Node3D:
	var sign := InteractionSign.instantiate() as Node3D
	marker.add_child(sign)
	# Offset the sign from the walkable position where the player presses E.
	sign.position.z = -0.52
	sign.scale = Vector3(0.67, 0.72, 0.78)
	sign.global_rotation.y = deg_to_rad(35.0)
	var label: Label3D = sign.get_node("标牌")
	label.text = caption
	return sign


func set_era(past: bool) -> void:
	in_past = past
	_site_art.apply(past)
	_set_active(past_set, past)
	_set_active(future_set, not past)
	if exit_point:
		exit_point.visible = in_past == exit_in_past
	for door in doors:
		door.set_past(past)
	for stair in stairs:
		stair.set_past(past)
	for item in era_modules:
		item.set_past(past)


func begin_opening() -> void:
	if is_inside_tree() and lab.room == self and not opening_monologue_ref.is_empty():
		lab._play_monologue(opening_monologue_ref, "")


func register_rewind(origin: Vector3, destination: Vector3) -> void:
	var displacement := destination - origin
	if displacement.length() >= 0.75 and displacement.y >= rewind_minimum_rise:
		rewound = true
		lab.set_status("已回到先前的位置。")


func missing_book() -> EvidenceCache:
	for item in era_modules:
		if item is EvidenceCache and not item.can_finish():
			return item
	return null


func can_finish() -> bool:
	return missing_book() == null


func _set_active(container: Node3D, active: bool) -> void:
	if container:
		container.visible = active
		container.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
