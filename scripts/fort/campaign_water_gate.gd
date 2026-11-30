extends StaticBody3D

@export var water: Node3D
@onready var float_deck: Node3D = water.get_node_or_null("连续历史/浮台") if water else null


func _physics_process(_delta: float) -> void:
	if not float_deck:
		return
	var flooded := float_deck.position.y > -1.6
	if visible != flooded:
		visible = flooded
		$碰撞.set_deferred("disabled", not flooded)
