@tool
extends "res://scripts/modern/modern_module.gd"

const SideDoor := preload("res://scripts/fort/era_side_door.gd")
const TimberStair := preload("res://scripts/fort/era_timber_stair.gd")
const EraModule := preload("res://scripts/fort/dual_era_module.gd")
const EvidenceCache := preload("res://scripts/fort/era_evidence_cache.gd")
const Landing := preload("res://scripts/fort/era_legacy_landing.gd")
const WaterCrossing := preload("res://scripts/fort/era_water_crossing.gd")
const InspectionMap := preload("res://scripts/fort/inspection_map.gd")
const InteractionSign := preload("res://assets/fort/brush/street_sign.tscn")

enum Setting { STREET, QUAY, COURTYARD }
@export var setting := Setting.STREET

@export var past_start: Marker3D
@export var past_set: Node3D
@export var future_set: Node3D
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

var task_objects: Array[TimelineObject] = []
var clue_title := ""
var doors: Array[SideDoor] = []
var stairs: Array[TimberStair] = []
var era_modules: Array[EraModule] = []
var rewound := false
var clue_read := false
var in_past := false


func _prepare() -> void:
	_site_art.bind(self)
	if required_clue:
		clue_title = required_clue.read_content().title
	for item in find_children("*", "Node3D", true, false):
		if item is TimelineObject:
			task_objects.append(item)
		elif item is SideDoor:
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
		exit_point.visible = not in_past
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


func task_progress(at_exit: bool) -> String:
	var rows := PackedStringArray()
	for door in doors:
		if door.evidence_note and door.evidence_note != required_clue:
			rows.append(_task("读修缮便笺，确认门的位置", door.identified))
		rows.append(_task("在过去打开旧侧门", door.opened))
	for stair in stairs:
		rows.append(_task("在现代记下松脱的榫口", stair.observed))
		rows.append(_task("在过去加固木梯支点", stair.is_preserved()))
	for obj in task_objects:
		if obj is InspectionMap:
			rows.append(_task("拓下雨前的路线字母", not obj.route_rubbing.is_empty()))
			rows.append(_task("拓下雨后的门牌号", not obj.door_rubbing.is_empty()))
			rows.append(_task("到小牌前交验拓片", obj.verified))
		elif not obj.task_caption.is_empty():
			var confirmed := obj.confirmed_phases.has(obj.task_phase)
			if obj.followup_caption.is_empty():
				confirmed = confirmed and obj.phase == obj.task_phase
			rows.append(_task(obj.task_caption, confirmed))
			if not obj.followup_caption.is_empty():
				rows.append(_task(obj.followup_caption, obj.confirmed_phases.has(obj.followup_phase) and obj.phase == obj.followup_phase))
	for item in era_modules:
		if item is WaterCrossing:
			rows.append(_task("在岸边定住低水位", item.chose_low))
			rows.append(_task("在石台上定住高水位", item.chose_high_at_relay))
		elif item is Landing and not item.starts_built:
			rows.append(_task("在过去砌好落脚台", item.built))
		elif item is EvidenceCache:
			rows.append(_task("在过去拿起" + item.object_name, item.carrying or item.selected >= 0 or item.retrieved))
			rows.append(_task("把账册存进能保存它的柜格", item.selected == item.safe_slot or item.retrieved))
			rows.append(_task("在现代取回" + item.object_name, item.retrieved))
	if required_clue:
		rows.append(_task("阅读《%s》" % clue_title, clue_read))
	if requires_rewind:
		rows.append(_task("回溯到先前的落脚处", rewound))
	rows.append(_task("林知微抵达出口", at_exit))
	return "\n".join(rows)


func _task(caption: String, done: bool) -> String:
	return "%s (%d/1)" % [caption, int(done)]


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
