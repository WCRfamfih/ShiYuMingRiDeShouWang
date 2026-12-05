extends StaticBody3D

@export var upstream_surface: MeshInstance3D
@export var ramp_top: Marker3D
@export var ramp_foot: Marker3D
@onready var surface: MeshInstance3D = $积水
@onready var barrier: CollisionShape3D = $碰撞


func _physics_process(_delta: float) -> void:
	var water_y := upstream_surface.to_global(upstream_surface.mesh.get_aabb().get_center()).y
	surface.global_position.y = water_y
	var top := ramp_top.global_position
	var foot := ramp_foot.global_position
	var depth := water_y - foot.y
	# Below ankle depth the lower walkway can be used. Above it, the bank
	# meets the flood along the slope, so its impassable edge moves with it.
	barrier.disabled = depth <= 0.08
	var along_ramp := clampf(inverse_lerp(top.y, foot.y, water_y - 0.08), 0.0, 1.0)
	var shoreline := top.lerp(foot, along_ramp)
	var length_x := (barrier.shape as BoxShape3D).size.x
	barrier.position.x = to_local(shoreline).x + length_x * 0.5
