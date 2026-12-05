extends Node3D

signal changed(message: String)
signal monologue_requested(reference: String, fallback: String)
signal replay_requested(track: Node3D)


func set_past(_past: bool) -> void:
	pass


func interactions(_past: bool) -> Array[Dictionary]:
	return []


func objective_text(_past: bool) -> String:
	return ""


func can_finish() -> bool:
	return true


func player_returned_to_start(_past: bool) -> void:
	pass


func action_at(marker: Marker3D, label: String, action: Callable, targets: Array[Node3D] = []) -> Dictionary:
	return {"marker": marker, "label": label, "action": action, "targets": targets}
