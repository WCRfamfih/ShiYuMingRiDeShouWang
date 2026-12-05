@tool
extends "res://scripts/fort/campaign_level.gd"

@export var landing_line := ""
@export var recovered_line := ""
@onready var upper_walk: StaticBody3D = $"Terrain/初始高地"
@onready var footsteps: Marker3D = $Slide/Footsteps
@onready var playback: AnimationPlayer = $Slide/AnimationPlayer

var _running := false
var _landed := false


func begin_opening() -> void:
	if not is_inside_tree() or lab.room != self:
		return
	lab.mode = lab.Mode.STAGING
	lab._freeze_player()
	super.begin_opening()
	playback.play(&"slip")
	playback.advance(0.0)
	_running = true


func _physics_process(delta: float) -> void:
	if not _running or lab.player.is_playing_monologue():
		return
	if lab.hud.debug_jump_menu and lab.hud.debug_jump_menu.get_popup().visible:
		return
	var walking := playback.current_animation_position < 1.36
	playback.advance(delta)
	lab.player.global_position = footsteps.global_position
	lab.player.pose_staged_step(walking, footsteps.rotation.z)
	lab.history.record(lab.player)
	if playback.is_playing():
		return
	_running = false
	_landed = true
	lab.player.pose_staged_step(false)
	lab.set_objective("回到滑落前的马道。")
	lab._resume_walk()
	lab._play_monologue(landing_line, "")


func can_finish() -> bool:
	return rewound


func register_rewind(_origin: Vector3, destination: Vector3) -> void:
	if not _landed or rewound:
		return
	var ground := PhysicsRayQueryParameters3D.create(destination + Vector3.UP * 0.08,
		destination + Vector3.DOWN * 0.08, upper_walk.collision_layer, [lab.player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ground)
	if hit.get("collider") != upper_walk:
		return
	rewound = true
	lab.set_objective("沿上层马道走进石巷。")
	lab._play_monologue(recovered_line, "")
