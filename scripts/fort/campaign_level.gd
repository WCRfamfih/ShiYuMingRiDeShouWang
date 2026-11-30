@tool
extends "res://scripts/modern/modern_module.gd"

const SideDoor := preload("res://scripts/fort/era_side_door.gd")
const TimberStair := preload("res://scripts/fort/era_timber_stair.gd")
const EraModule := preload("res://scripts/fort/dual_era_module.gd")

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
@export var future_speaker := "调查者"
@export var past_speaker := "守望者"

var doors: Array[SideDoor] = []
var stairs: Array[TimberStair] = []
var era_modules: Array[EraModule] = []
var rewound := false
var clue_read := false
var in_past := false


func _prepare() -> void:
	for item in find_children("*", "Node3D", true, false):
		if item is SideDoor:
			doors.append(item)
		elif item is TimberStair:
			stairs.append(item)
		elif item is EraModule:
			era_modules.append(item)


func set_era(past: bool) -> void:
	in_past = past
	_set_active(past_set, past)
	_set_active(future_set, not past)
	for door in doors:
		door.set_past(past)
	for stair in stairs:
		stair.set_past(past)
	for item in era_modules:
		item.set_past(past)


func can_finish() -> bool:
	if in_past != exit_in_past or (requires_rewind and not rewound) or (required_clue and not clue_read):
		return false
	for door in doors:
		if not door.opened:
			return false
	for stair in stairs:
		if not stair.is_preserved():
			return false
	for item in era_modules:
		if not item.can_finish():
			return false
	return super.can_finish()


func _set_active(container: Node3D, active: bool) -> void:
	if container:
		container.visible = active
		container.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
