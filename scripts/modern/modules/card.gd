@tool
extends "res://scripts/modern/modern_module.gd"

@export_group("档案借阅卡")
@export var card_ink: Label3D
@export var stains: Array[MeshInstance3D]
@export var catalogue_gate: Node3D
@export var volume := "407"
@export var page := "128"
@export var gate_travel := 2.27
@export_range(0.0, 1.0, 0.01) var dry_limit := 0.22

var _gate_y := 0.0
var _stain_material: StandardMaterial3D
var _wetness := 1.0
var _found := false


func _mechanism_parts() -> Array[Node]:
	var parts: Array[Node] = [card_ink, catalogue_gate]
	parts.append_array(stains)
	return parts


func _prepare() -> void:
	_gate_y = catalogue_gate.position.y
	card_ink.text = _index_text()
	if not stains.is_empty() and stains[0].material_override is StandardMaterial3D:
		_stain_material = stains[0].material_override.duplicate()
		for stain in stains:
			stain.material_override = _stain_material


func _apply_card_time(value: float) -> void:
	_wetness = value
	card_ink.visible = value <= dry_limit
	if _stain_material:
		var tint := _stain_material.albedo_color
		tint.a = lerpf(0.26, 0.72, value)
		_stain_material.albedo_color = tint
	var span := lerpf(0.45, 1.0, value)
	for stain in stains:
		stain.visible = value > dry_limit
		stain.scale.x = span
		stain.scale.z = 0.68 * span


func _card_readout(value: float) -> String:
	if value <= dry_limit:
		return "卡片干燥    " + _index_text()
	if value < 0.60:
		return "受潮初期    部分数字被水渍覆盖"
	return "水渍扩散    卷号和页码无法辨认"


func _index_text() -> String:
	return "卷 %s / 页 %s" % [volume, page]


func _use_catalogue_terminal() -> void:
	if _found:
		lab.show_note("档案已调出", _index_text() + " 对应本地旧城防记录，可从阅档出口取走数字副本。")
	elif _wetness > dry_limit:
		lab.show_note("地方志借阅终端", "检索需要完整的卷号与页码。受潮借阅卡在下层整理台。")
	else:
		lab.ask_code("地方志借阅终端", "输入借阅卡上的卷号和页码。", volume + page, _load_archive)


func _load_archive() -> void:
	_found = true
	catalogue_gate.position.y = _gate_y + gate_travel
	lab.set_status(_index_text() + " 已调出。从阅档出口取走数字副本。")


func can_finish() -> bool:
	return _found
