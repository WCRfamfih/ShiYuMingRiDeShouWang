extends StaticBody3D

@export var inspection_map: Node3D


func _physics_process(_delta: float) -> void:
	if inspection_map and inspection_map.is_satisfied():
		hide()
		$碰撞.set_deferred("disabled", true)
		set_physics_process(false)
