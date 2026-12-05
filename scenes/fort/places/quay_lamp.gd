@tool
extends Node3D

@export_range(0.0, 1.0) var illumination := 0.0:
	set(value):
		illumination = value
		if is_node_ready():
			_update_panels()


func _ready() -> void:
	_update_panels()


func set_illumination(amount: float) -> void:
	illumination = amount


func _update_panels() -> void:
	var panels: MeshInstance3D = $"Silk lantern panels"
	panels.set_instance_shader_parameter("lamp_glow", illumination)
