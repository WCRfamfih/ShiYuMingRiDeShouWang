extends Resource

@export var animation: StringName
@export_file("*.json") var dialogue_path: String
@export_node_path("Node3D") var player_anchor: NodePath
@export_node_path("Node3D") var npc_anchor: NodePath
@export var line_animations: Dictionary[String, StringName]
@export var caption_offset := Vector2.ZERO
