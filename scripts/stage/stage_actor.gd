extends Node3D

@export var left_leg: Node3D
@export var right_leg: Node3D
@export var left_arm: Node3D
@export var right_arm: Node3D
@export_range(0.0, 1.0, 0.01) var walk_amount := 0.0

var _stride := 0.0


func _process(delta: float) -> void:
	_stride += delta * 8.3
	var step := sin(_stride) * walk_amount * 0.38
	left_leg.rotation.x = step
	right_leg.rotation.x = -step
	left_arm.rotation.x = -0.13 - step * 0.78
	right_arm.rotation.x = -0.30 + step * 0.53
	left_arm.rotation.z = -0.09
	right_arm.rotation.z = 0.11
