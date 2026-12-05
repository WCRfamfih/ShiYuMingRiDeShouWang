extends Node3D

const CutoutRig := preload("res://scripts/stage/cutout_rig.gd")
const RigbyCharacter := preload("res://scripts/stage/rigby_character.gd")

@export var skeleton_scene: PackedScene
@export var speaker_name := ""
@export var seated_reading := false
@export var enter_on_speech := false
@export_range(0.0, 1.0, 0.01) var walk_amount := 0.0

@onready var canvas: SubViewport = $CharacterCanvas
@onready var billboard: Sprite3D = $Billboard
@onready var head_anchor: Marker3D = $"头部"

var _rig: Node2D
var _speaking := false


func _ready() -> void:
	if skeleton_scene:
		var puppet := skeleton_scene.instantiate()
		if puppet is CutoutRig or puppet is RigbyCharacter:
			_rig = puppet
			_rig.position = Vector2(256, 468)
			canvas.add_child(_rig)
			if _rig is RigbyCharacter:
				_rig.configure_billboard(billboard)
			_rig.pose(0.0, walk_amount, head_anchor.rotation.x, _speaking, seated_reading)
		else:
			puppet.free()
	if enter_on_speech:
		hide()
	visibility_changed.connect(_sync_visibility)
	_sync_visibility()


func _process(delta: float) -> void:
	if _rig:
		_rig.pose(delta, walk_amount, head_anchor.rotation.x, _speaking, seated_reading)
	var camera := get_viewport().get_camera_3d()
	if camera:
		var facing := global_basis.z.dot(camera.global_basis.x)
		if absf(facing) > 0.16:
			var faces_left: bool = _rig is RigbyCharacter and _rig.faces_left
			billboard.flip_h = (facing < 0.0) != faces_left


func say(speaker: String) -> void:
	_speaking = not speaker_name.is_empty() and speaker_name == speaker
	if _speaking and enter_on_speech:
		show()


func _sync_visibility() -> void:
	var active := is_visible_in_tree()
	canvas.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	if _rig:
		_rig.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	set_process(active)
