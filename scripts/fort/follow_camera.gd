extends Camera3D

# A critically damped spring eases into motion and settles without bouncing.
const FOLLOW_RATE := 7.0
const MOUSE_DEAD_ZONE := 0.18
const LOOK_FRACTION := 0.10

var _velocity := Vector3.ZERO
var _mouse_look := Vector2.ZERO
var _allow_look := false


func _ready() -> void:
	get_window().mouse_exited.connect(_clear_mouse)
	get_window().focus_exited.connect(_clear_mouse)


func _clear_mouse() -> void:
	_mouse_look = Vector2.ZERO


func _input(event: InputEvent) -> void:
	if not _allow_look or not event is InputEventMouseMotion or event.relative.is_zero_approx():
		return
	var rect := get_viewport().get_visible_rect()
	var direction: Vector2 = (event.position - rect.get_center()) / (rect.size * 0.5)
	var strength := inverse_lerp(MOUSE_DEAD_ZONE, 1.0, direction.length())
	_mouse_look = direction.normalized() * smoothstep(0.0, 1.0, strength)


func reset_follow() -> void:
	_velocity = Vector3.ZERO
	_clear_mouse()
	_allow_look = false


func follow(target: Vector3, delta: float) -> void:
	_allow_look = true
	var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if not stick.is_zero_approx():
		_clear_mouse()
	var look := stick if not stick.is_zero_approx() else _mouse_look
	target += (global_basis.x * look.x - global_basis.y * look.y) * size * LOOK_FRACTION
	var error := global_position - target
	var slope := _velocity + FOLLOW_RATE * error
	var decay := exp(-FOLLOW_RATE * delta)
	global_position = target + (error + slope * delta) * decay
	_velocity = (_velocity - FOLLOW_RATE * slope * delta) * decay


func frame_subject(target: Vector3, weight: float) -> void:
	reset_follow()
	global_position = global_position.lerp(target, weight)
