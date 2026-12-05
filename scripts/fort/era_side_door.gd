extends Node3D

## 可选。留空时，过去的角色可以直接检查旧门。
@export var persist_opening := false
@export var evidence_note: Node3D
@export var approach: Marker3D
@export var hinge: Node3D
@export var past_blocker: CollisionShape3D
@export var past_faces: Node3D
@export var future_faces: Node3D

var identified := false
var opened := false


func set_past(past: bool) -> void:
	var show_door := past or (opened and persist_opening)
	past_faces.visible = show_door
	past_faces.process_mode = Node.PROCESS_MODE_INHERIT if show_door else Node.PROCESS_MODE_DISABLED
	future_faces.visible = not show_door
	future_faces.process_mode = Node.PROCESS_MODE_DISABLED if show_door else Node.PROCESS_MODE_INHERIT


func open_door() -> void:
	if opened:
		return
	opened = true
	get_node("/root/GameSfx").play(preload("res://assets/audio/sfx/开门.ogg"), -6.0)
	past_blocker.set_deferred("disabled", true)
	create_tween().tween_property(hinge, "rotation:y", PI * 0.5, 0.32).set_trans(Tween.TRANS_SINE)
