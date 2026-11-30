extends Node3D

const GROUP := &"readable_notes"
const ScreenplayNode := preload("res://scripts/dialogue/screenplay_node.gd")

## 粘贴文案编辑器中「可读纸条」节点的 Godot 绑定。
@export var blueprint_note_ref := ""
@export_range(0.5, 4.0, 0.05, "suffix:m") var read_distance := 1.65
@export_storage var note_title := ""
@export_storage var note_body := ""

@onready var paper: Node3D = $Paper
@onready var prompt: Label3D = $Paper/ReadPrompt


func read_content() -> Dictionary:
	var reference := blueprint_note_ref.strip_edges()
	if reference.is_empty():
		var body := note_body if not note_body.is_empty() else "这张纸条还没有绑定正文。"
		return {"title": note_title, "body": body}

	var result := ScreenplayNode.read(reference, "note")
	if result.has("error"):
		return _unavailable(result.error)
	var node: Dictionary = result.node
	if node.get("title") is String and node.get("body") is String:
		return {"title": node.title, "body": node.body}
	return _unavailable("纸条标题或正文格式无效")


func _unavailable(reason: String) -> Dictionary:
	push_warning("%s：%s (%s)" % [get_path(), reason, blueprint_note_ref])
	return {"title": "纸条", "body": "暂时无法读取这张纸条。"}


func distance_squared_from(player: CharacterBody3D) -> float:
	return paper.global_position.distance_squared_to(player.global_position + Vector3.UP * 0.65)


static func nearest(player: CharacterBody3D) -> Node3D:
	if not player.is_on_floor():
		return null
	var closest: Node3D
	var best_distance := INF
	var space := player.get_world_3d().direct_space_state
	for note in player.get_tree().get_nodes_in_group(GROUP):
		if not note.is_visible_in_tree() or not note.can_process() or note.get_world_3d() != player.get_world_3d():
			continue
		var distance: float = note.distance_squared_from(player)
		if distance >= best_distance or distance > note.read_distance * note.read_distance:
			continue
		var point := player.global_position + Vector3.UP * 1.25
		var target: Vector3 = note.paper.global_position + Vector3.UP * 0.065
		var ray := PhysicsRayQueryParameters3D.create(point, target, player.collision_mask, [player.get_rid()])
		if space.intersect_ray(ray).is_empty():
			closest = note
			best_distance = distance
	return closest
