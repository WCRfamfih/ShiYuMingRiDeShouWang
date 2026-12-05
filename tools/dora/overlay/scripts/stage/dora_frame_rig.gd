extends Node2D

# Playback of textures captured from the original rigs for runtimes without native extensions.
const DIRECTORY := "res://assets/character/frames/"
const BLINK := "眨眼"
const IDLE := "呼吸待机"

@export_file var skeleton_file := ""
@export_file var atlas_file := ""
@export var animation := ""
@export var skin := "":
	set(value):
		if skin != value:
			skin = value
			if is_node_ready():
				_load_clips()
				_update_frame()
var speed := 1.0
var playing := true
var _clips: Dictionary
var _sheets: Dictionary[String, Texture2D] = {}
var _times := [0.0, 0.0, 0.0]
var _look := ""
var _look_weight := 0.0
var _blink := false
var _texture: Texture2D
var _frame_rect := Rect2()
var _draw_rect := Rect2()
var _current_file := ""

func _ready() -> void:
	_load_clips()
	_update_frame()

func _load_clips() -> void:
	var key := skeleton_file.get_file().get_basename()
	if key == "npc":
		key += "_" + (skin if not skin.is_empty() and skin != "default" else "villager")
	var path := DIRECTORY + key + ".json"
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	_clips = data if data is Dictionary else {}
	_sheets.clear()
	_current_file = ""
	var channel := "mask" if atlas_file.ends_with("_material.atlas") else "paint"
	for clip: Dictionary in _clips.values():
		var file := String(clip[channel].file)
		if not _sheets.has(file):
			_sheets[file] = load(DIRECTORY + file) as Texture2D
	if _clips.is_empty():
		push_error("No baked character frames at " + path)

func _process(delta: float) -> void:
	if playing:
		advance(delta * speed)

func _draw() -> void:
	if _texture:
		draw_texture_rect_region(_texture, _draw_rect, _frame_rect)

func play(clip: String, _loop: bool, _mix: float) -> bool:
	if not _clips.has(clip):
		return false
	animation = clip
	_times[0] = 0.0
	_update_frame()
	return true

func get_animation_names() -> Array:
	return _clips.keys()

func get_animation_duration(clip: String) -> float:
	if not _clips.has(clip):
		return 0.0
	return _clips[clip].paint.duration

func get_current_time(track: int) -> float:
	return _times[track]

func get_load_error() -> String:
	return "Missing baked character frames" if _clips.is_empty() else ""

func set_animation_on(track: int, clip: String, _loop: bool, _mix: float) -> bool:
	if not _clips.has(clip):
		return false
	if track == 1:
		_blink = true
	elif track == 2:
		_look = clip
	_times[track] = 0.0
	return true

func clear_track(track: int) -> void:
	if track == 1:
		_blink = false
	elif track == 2:
		_look = ""
	_update_frame()

func set_track_alpha(track: int, weight: float) -> void:
	if track == 2:
		_look_weight = weight

func advance(delta: float) -> void:
	for i in _times.size():
		_times[i] += delta
	_update_frame()

func _update_frame() -> void:
	var clip := animation
	var time: float = _times[0]
	# A baked expression includes the whole head and torso. Keep an active stride
	# or seated pose continuous when an independent blink is requested.
	if clip == IDLE:
		if not _look.is_empty() and _look_weight >= 0.15:
			clip = _look
			time = _times[2]
		elif _blink:
			clip = BLINK
			time = _times[1]
	if not _clips.has(clip):
		return
	var item: Dictionary = _clips[clip]["mask" if atlas_file.ends_with("_material.atlas") else "paint"]
	var file := String(item.file)
	if file != _current_file:
		_texture = _sheets[file]
		_current_file = file
	var count := int(item.count)
	var index := floori(fposmod(time, float(item.duration)) * count / float(item.duration))
	if clip == BLINK:
		index = mini(count - 1, floori(time * count / float(item.duration)))
	var cell := Vector2i(int(item.w), int(item.h))
	var coords := Vector2i(index % int(item.cols), floori(float(index) / int(item.cols)))
	_frame_rect = Rect2(coords * cell, cell)
	_draw_rect = Rect2(Vector2(item.x, item.y) / float(item.scale), Vector2(cell) / float(item.scale))
	queue_redraw()
