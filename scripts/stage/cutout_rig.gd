extends Skeleton2D

@onready var torso: Bone2D = $Torso
@onready var head: Bone2D = $Torso/Head
@onready var far_arm: Bone2D = $Torso/FarArm
@onready var near_arm: Bone2D = $Torso/NearArm
@onready var far_leg: Bone2D = $Torso/FarLeg
@onready var near_leg: Bone2D = $Torso/NearLeg

var _phase := 0.0
var _walking := 0.0
var _speaking := 0.0


func pose(delta: float, stride: float, head_pitch := 0.0, speaking := false, seated_reading := false) -> void:
	_phase += delta * lerpf(3.5, 11.0, _walking)
	_walking = move_toward(_walking, stride, delta * 7.0)
	_speaking = move_toward(_speaking, float(speaking), delta * 9.0)
	var cycle := sin(_phase)
	var swing := cycle * _walking
	var rest := torso.rest.origin
	torso.position = rest + Vector2(0.0, -absf(cycle) * _walking * 5.0 + cos(_phase) * (1.0 - _walking) * 1.0)
	torso.rotation = swing * 0.055
	head.rotation = clampf(head_pitch * 0.44, -0.26, 0.22) - torso.rotation * 0.55 + sin(_phase * 2.4) * _speaking * 0.045
	near_arm.rotation = -swing * 0.40 + _speaking * (0.10 + sin(_phase * 1.7) * 0.045)
	far_arm.rotation = swing * 0.33
	near_leg.rotation = swing * 0.32
	far_leg.rotation = -swing * 0.27

	if seated_reading:
		torso.position.y += 41.0
		torso.rotation -= 0.075
		head.rotation += 0.15
		near_arm.rotation += 0.52
		far_arm.rotation -= 0.42
		near_leg.rotation -= 0.48
		far_leg.rotation -= 0.33
		near_leg.scale.y = 0.74
		far_leg.scale.y = 0.68
