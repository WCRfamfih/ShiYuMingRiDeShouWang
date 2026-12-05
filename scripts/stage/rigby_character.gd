extends Node2D

const LIGHTING := preload("res://assets/character/story/character_light.gdshader")
const OCCLUDED_OUTLINE := preload("res://assets/character/story/occluded_character.gdshader")
const WORLD_PIXEL_SIZE := 0.0048
const IDLE := "呼吸待机"
const WALK := "走路循环"
const BLINK := "眨眼"
const READ := "坐姿读信"
const LOOK_UP := "抬头"
const LOOK_DOWN := "低头"
const BLINK_TRACK := 1
const LOOK_TRACK := 2

@export var art_scale := 0.4
@export var foot_offset := Vector2.ZERO
@export var faces_left := false
@export_enum("default", "guard", "villager", "villager_teal", "base", "zhou_cheng") var costume := "default"
@export_range(0.5, 12.0, 0.1) var blink_cooldown := 3.8

@onready var rig: RigbySkeleton2D = $Rig

var _motion := ""
var _look := ""
var _can_read := false
var _can_look := false
var _blink_remaining := 0.0
var _blink_duration := 0.0
var _blinking := false
var _animated_rigs: Array[RigbySkeleton2D]
var _material_canvas: SubViewport
var _material_rig: RigbySkeleton2D


func _ready() -> void:
	rig.scale = Vector2.ONE * art_scale
	rig.position = foot_offset
	if costume != "default":
		rig.skin = costume
	# Drive both canvases on the same tick and use one set of animation decisions.
	rig.set_process(false)
	_animated_rigs = [rig]
	_can_read = READ in rig.get_animation_names()
	_can_look = LOOK_UP in rig.get_animation_names() and LOOK_DOWN in rig.get_animation_names()
	_blink_duration = rig.get_animation_duration(BLINK)
	_cool_down()
	pose(0.0, 0.0)


func configure_billboard(sprite: Sprite3D) -> void:
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sprite.pixel_size = WORLD_PIXEL_SIZE
	sprite.modulate = Color.WHITE
	var material := ShaderMaterial.new()
	material.shader = LIGHTING
	material.set_shader_parameter("character_texture", sprite.texture)
	var view_size := Vector2i(get_viewport().get_visible_rect().size)
	material.set_shader_parameter("feet_uv", Vector2(0.5, 0.5) + sprite.offset / Vector2(view_size))
	material.set_shader_parameter("alpha_cutoff", sprite.alpha_scissor_threshold)
	if _material_canvas == null:
		_create_material_canvas(view_size)
	if _material_canvas:
		material.set_shader_parameter("material_mask", _material_canvas.get_texture())
	var outline := ShaderMaterial.new()
	outline.shader = OCCLUDED_OUTLINE
	outline.render_priority = 2
	outline.set_shader_parameter("character_texture", sprite.texture)
	outline.set_shader_parameter("alpha_cutoff", sprite.alpha_scissor_threshold)
	material.next_pass = outline
	sprite.material_override = material


func _create_material_canvas(size: Vector2i) -> void:
	var atlas_path := String(rig.atlas_file).get_basename() + "_material.atlas"
	if not FileAccess.file_exists(atlas_path):
		return
	var mask := RigbySkeleton2D.new()
	mask.skeleton_file = rig.skeleton_file
	mask.atlas_file = atlas_path
	mask.skin = rig.skin
	mask.playing = false
	mask.transform = rig.global_transform
	var canvas := SubViewport.new()
	canvas.name = "MaterialCanvas"
	canvas.size = size
	canvas.disable_3d = true
	canvas.transparent_bg = true
	canvas.oversampling = false
	canvas.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(canvas)
	canvas.add_child(mask)
	if not mask.get_load_error().is_empty():
		push_warning("Character material mask: " + mask.get_load_error())
		canvas.queue_free()
		return
	mask.play(_motion, true, 0.14)
	_material_canvas = canvas
	_material_rig = mask
	_animated_rigs.append(mask)


func set_lean(angle: float) -> void:
	rotation = angle
	if _material_rig:
		_material_rig.transform = rig.global_transform


func pose(_delta: float, stride: float, head_pitch := 0.0, _speaking := false, seated_reading := false) -> void:
	var motion := WALK if stride > 0.12 else IDLE
	if seated_reading and _can_read:
		motion = READ
	if motion != _motion and rig.play(motion, true, 0.14):
		_motion = motion
		if _material_rig:
			_material_rig.play(motion, true, 0.14)
	if _can_look:
		_set_look(head_pitch)


func _process(delta: float) -> void:
	if rig.playing:
		for animated_rig in _animated_rigs:
			animated_rig.advance(delta * rig.speed)
	if _material_canvas:
		_material_canvas.render_target_update_mode = SubViewport.UPDATE_ONCE
	if _blinking:
		if rig.get_current_time(BLINK_TRACK) >= _blink_duration:
			for animated_rig in _animated_rigs:
				animated_rig.clear_track(BLINK_TRACK)
			_blinking = false
			_cool_down()
		return
	_blink_remaining -= delta
	if _blink_remaining <= 0.0 and _blink_duration > 0.0:
		_blinking = rig.set_animation_on(BLINK_TRACK, BLINK, false, 0.0)
		if _blinking and _material_rig:
			_material_rig.set_animation_on(BLINK_TRACK, BLINK, false, 0.0)


func _cool_down() -> void:
	_blink_remaining = blink_cooldown + randf_range(0.0, 2.0)


func _set_look(head_pitch: float) -> void:
	var weight := clampf(absf(head_pitch) / 0.60, 0.0, 1.0)
	if weight < 0.015:
		if not _look.is_empty():
			for animated_rig in _animated_rigs:
				animated_rig.clear_track(LOOK_TRACK)
			_look = ""
		return
	var next := LOOK_UP if head_pitch < 0.0 else LOOK_DOWN
	if _look != next:
		for animated_rig in _animated_rigs:
			animated_rig.set_animation_on(LOOK_TRACK, next, true, 0.0)
		_look = next
	for animated_rig in _animated_rigs:
		animated_rig.set_track_alpha(LOOK_TRACK, weight)
