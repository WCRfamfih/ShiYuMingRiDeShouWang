extends "res://scripts/fort/dual_era_module.gd"

@export var build_point: Marker3D
@export var masonry: Node3D
@export var building_stones: Node3D
@export var build_label := "砌好石制落脚台"
@export var starts_built := false

var built := false


func _ready() -> void:
	built = starts_built
	building_stones.global_transform = build_point.global_transform


func set_past(past: bool) -> void:
	masonry.visible = built
	masonry.process_mode = Node.PROCESS_MODE_INHERIT if built else Node.PROCESS_MODE_DISABLED
	building_stones.visible = past and not built


func interactions(past: bool) -> Array[Dictionary]:
	if past and not built:
		return [action_at(build_point, build_label, _build, [building_stones])]
	return []


func _build() -> void:
	get_node("/root/GameSfx").play(preload("res://assets/audio/sfx/砌筑.ogg"), -9.0)
	built = true
	set_past(true)
	changed.emit("石台砌好了。回到现代时，它可以在两种水位下当作落脚点。")


func can_finish() -> bool:
	return built
