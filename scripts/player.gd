extends CharacterBody3D

const ReadableNote := preload("res://scripts/readable_note.gd")
const NoteReader := preload("res://scenes/ui/note_reader.tscn")
const BlueprintMonologue := preload("res://scripts/dialogue/blueprint_monologue.gd")
const CutoutRig := preload("res://scripts/stage/cutout_rig.gd")
const RigbyCharacter := preload("res://scripts/stage/rigby_character.gd")
const FootContact := preload("res://scenes/fort/character_contact_shadow.tscn")
const FOOTSTEP_INTERVAL := 0.4

@export var ground_speed: float = 4.2
@export var billboard_tint := Color.WHITE
@export var accepts_movement := true
@export var screen_relative_movement := false
@export var local_note_interaction := true
@export var cutout_scene: PackedScene

@onready var rig: RigbySkeleton2D = $CharacterCanvas/Scout
@onready var billboard: Sprite3D = $Billboard

var facing: String = "down"
var animation: String = ""
var movement_locked := false
var _note_prompt: Node3D
var _note_reader: CanvasLayer
var _monologue: BlueprintMonologue
var _cutout: Node2D


func _ready() -> void:
	billboard.modulate = billboard_tint
	if cutout_scene:
		var puppet := cutout_scene.instantiate()
		if puppet is CutoutRig or puppet is RigbyCharacter:
			_cutout = puppet
			$CharacterCanvas.add_child(_cutout)
			_cutout.position = rig.position
			if _cutout is RigbyCharacter:
				_cutout.configure_billboard(billboard)
				add_child(FootContact.instantiate())
			rig.hide()
			rig.process_mode = Node.PROCESS_MODE_DISABLED
		else:
			puppet.free()


var _walking_seconds := 0.0


func _physics_process(delta: float) -> void:
	var direction := Vector2.ZERO
	if accepts_movement and not movement_locked:
		direction = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var travel := _ground_direction(direction)
	velocity.x = travel.x * ground_speed
	velocity.z = travel.y * ground_speed
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity += get_gravity() * delta
	move_and_slide()

	# For facing, prioritize horizontal input above the action deadzone even on steep diagonals.
	var horizontal := Input.get_axis("move_left", "move_right") if not direction.is_zero_approx() else 0.0
	if not is_zero_approx(horizontal):
		facing = "side"
		var faces_left: bool = _cutout is RigbyCharacter and _cutout.faces_left
		billboard.flip_h = (horizontal < 0.0) != faces_left
	elif not is_zero_approx(direction.y):
		facing = "up" if direction.y < 0.0 else "down"
		if not _cutout is RigbyCharacter:
			billboard.flip_h = false

	var moving := Vector2(get_real_velocity().x, get_real_velocity().z).length() > 0.1
	if moving and not direction.is_zero_approx() and is_on_floor():
		_walking_seconds += delta
		if _walking_seconds >= FOOTSTEP_INTERVAL:
			_walking_seconds -= FOOTSTEP_INTERVAL
			get_node("/root/GameSfx").footstep()
	else:
		_walking_seconds = 0.0
	_play_movement_animation(moving)
	if _cutout is CutoutRig:
		_cutout.pose(delta, float(moving))
		$CharacterCanvas.render_target_update_mode = SubViewport.UPDATE_ONCE
	if local_note_interaction and accepts_movement:
		_set_note_prompt(null if movement_locked else ReadableNote.nearest(self))


func _notification(what: int) -> void:
	if what == NOTIFICATION_DISABLED:
		_set_note_prompt(null)


func _unhandled_input(event: InputEvent) -> void:
	if not local_note_interaction or not is_physics_processing() or not is_instance_valid(_note_prompt):
		return
	if event.is_action_pressed("dialogue_interact") and not event.is_echo() and open_readable_note(_note_prompt):
		get_viewport().set_input_as_handled()


func open_readable_note(note: Node3D) -> bool:
	if movement_locked or not note.is_visible_in_tree() or not note.can_process():
		return false
	if _note_reader == null:
		_note_reader = NoteReader.instantiate()
		add_child(_note_reader)
		_note_reader.closed.connect(func() -> void: movement_locked = false)
	movement_locked = true
	_set_note_prompt(null)
	var content: Dictionary = note.read_content()
	_note_reader.open(content.title, content.body)
	return true


func is_reading_note() -> bool:
	return _note_reader != null and _note_reader.visible


func play_monologue(reference: String, speaker: String = "主角", fallback: String = "") -> bool:
	if movement_locked:
		return false
	if _monologue == null:
		_monologue = BlueprintMonologue.new()
		_monologue.name = "Monologue"
		add_child(_monologue)
	if not _monologue.play(self, reference, speaker, fallback):
		return false
	_set_note_prompt(null)
	return true


func is_playing_monologue() -> bool:
	return _monologue != null and _monologue.visible


func close_readable_note() -> void:
	if is_reading_note():
		_note_reader.close()


func close_monologue() -> void:
	if is_playing_monologue():
		_monologue.close()


func _set_note_prompt(note: Node3D) -> void:
	if _note_prompt == note:
		return
	if is_instance_valid(_note_prompt):
		_note_prompt.prompt.hide()
	_note_prompt = note
	if _note_prompt != null:
		_note_prompt.prompt.show()


func _ground_direction(direction: Vector2) -> Vector2:
	if not screen_relative_movement or direction.is_zero_approx():
		return direction
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return direction
	var camera_x := camera.global_basis.x
	var right := Vector2(camera_x.x, camera_x.z).normalized()
	if right.is_zero_approx():
		return direction
	return right * direction.x + Vector2(-right.y, right.x) * direction.y


func pose_staged_step(moving: bool, lean: float = 0.0, face_left := true) -> void:
	facing = "side"
	if _cutout is RigbyCharacter:
		billboard.flip_h = face_left != _cutout.faces_left
		_cutout.set_lean(lean)
	_play_movement_animation(moving)


func restore_timeline_pose(at: Vector3, direction: String, flipped: bool) -> void:
	global_position = at
	if _cutout is RigbyCharacter:
		_cutout.set_lean(0.0)
	velocity = Vector3.ZERO
	facing = direction
	billboard.flip_h = flipped
	_play_movement_animation(false)
	reset_physics_interpolation()


func _play_movement_animation(moving: bool) -> void:
	var next_animation := "walk_" + facing if moving else "idle_" + facing
	if next_animation == "idle_down":
		next_animation = "idle"
	if animation == next_animation:
		return
	if _cutout is RigbyCharacter:
		_cutout.pose(0.0, float(moving))
	if _cutout or rig.play(next_animation, true, 0.12):
		animation = next_animation
