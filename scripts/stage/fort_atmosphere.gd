@tool
extends Node3D

@export var environment_node: WorldEnvironment
@export var key_light: DirectionalLight3D
@export var backdrop: MeshInstance3D
@export var present_details: Node3D
@export var past_details: Node3D
@export_range(0.0, 1.0, 0.01) var night := 0.0:
	set(value):
		night = value
		_apply_lighting()
@export var past := false:
	set(value):
		past = value
		_apply_era()

var _lanterns: Array[Node] = []


func _ready() -> void:
	for node in find_children("*", "Node3D", true, false):
		if node.has_method("set_illumination"):
			_lanterns.append(node)
	_apply_era()
	_apply_lighting()


func _apply_era() -> void:
	if is_instance_valid(present_details):
		present_details.visible = not past
	if is_instance_valid(past_details):
		past_details.visible = past


func _apply_lighting() -> void:
	if is_instance_valid(environment_node) and environment_node.environment:
		var environment := environment_node.environment
		environment.ambient_light_energy = lerpf(0.72, 0.50, night)
		environment.ambient_light_color = Color("#bac4d5").lerp(Color("#617895"), night)
	if is_instance_valid(key_light):
		key_light.light_color = Color("#ffd2aa").lerp(Color("#b3cef2"), night)
		key_light.light_energy = lerpf(1.27, 0.34, night)
	if is_instance_valid(backdrop) and backdrop.material_override is ShaderMaterial:
		backdrop.material_override.set_shader_parameter("night", night)
	for lantern in _lanterns:
		if is_instance_valid(lantern):
			lantern.set_illumination(night)
