@tool
extends Node3D

@export var glowing_mesh: MeshInstance3D
@export var light: OmniLight3D
@export var glow_color := Color("#ff9c52")
@export_range(0.0, 4.0, 0.05) var intensity := 1.1
@export_range(0.0, 4.0, 0.05) var emission_strength := 1.15
@export_range(0.0, 1.0, 0.01) var initial_illumination := 1.0


func _ready() -> void:
	set_illumination(initial_illumination)


func set_illumination(amount: float) -> void:
	if is_instance_valid(glowing_mesh) and glowing_mesh.material_override is StandardMaterial3D:
		var material := glowing_mesh.material_override as StandardMaterial3D
		material.emission = glow_color
		material.emission_energy_multiplier = amount * emission_strength
	elif is_instance_valid(glowing_mesh) and glowing_mesh.material_override is ShaderMaterial:
		glowing_mesh.material_override.set_shader_parameter("illumination", amount)
	if is_instance_valid(light):
		light.light_energy = amount * intensity
