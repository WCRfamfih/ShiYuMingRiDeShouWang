extends CharacterBody3D

@export var ground_speed: float = 4.2
@export var billboard_tint := Color.WHITE
@export var accepts_movement := true

@onready var rig: RigbySkeleton2D = $CharacterCanvas/Scout
@onready var billboard: Sprite3D = $Billboard

var facing: String = "down"
var animation: String = ""
var movement_locked := false


func _ready() -> void:
	billboard.modulate = billboard_tint


func _physics_process(delta: float) -> void:
	var direction := Vector2.ZERO
	if accepts_movement and not movement_locked:
		direction = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	velocity.x = direction.x * ground_speed
	velocity.z = direction.y * ground_speed
	velocity += get_gravity() * delta
	move_and_slide()

	if absf(direction.y) >= absf(direction.x) and not is_zero_approx(direction.y):
		facing = "up" if direction.y < 0.0 else "down"
		billboard.flip_h = false
	elif not is_zero_approx(direction.x):
		facing = "side"
		billboard.flip_h = direction.x < 0.0

	var moving := Vector2(get_real_velocity().x, get_real_velocity().z).length() > 0.1
	_play_movement_animation(moving)


func restore_timeline_pose(at: Vector3, direction: String, flipped: bool) -> void:
	global_position = at
	velocity = Vector3.ZERO
	facing = direction
	billboard.flip_h = flipped
	_play_movement_animation(false)
	reset_physics_interpolation()


func _play_movement_animation(moving: bool) -> void:
	var next_animation := "walk_" + facing if moving else "idle_" + facing
	if next_animation == "idle_down":
		next_animation = "idle"
	if animation != next_animation and rig.play(next_animation, true, 0.12):
		animation = next_animation
