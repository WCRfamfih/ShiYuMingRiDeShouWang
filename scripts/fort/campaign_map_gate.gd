extends Node3D

const InspectionMap := preload("res://scripts/fort/inspection_map.gd")

@export var inspection_map: InspectionMap

@onready var motion: AnimationPlayer = $Motion


func _ready() -> void:
	if not inspection_map:
		return
	if inspection_map.is_satisfied():
		motion.play(&"open")
		motion.seek(motion.current_animation_length, true)
		motion.pause()
	else:
		inspection_map.route_verified.connect(_open_gate, CONNECT_ONE_SHOT)


func _open_gate() -> void:
	get_node("/root/GameSfx").play(preload("res://assets/audio/sfx/开门.ogg"), -6.0)
	motion.play(&"open")
