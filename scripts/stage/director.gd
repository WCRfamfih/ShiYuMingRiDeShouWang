extends Node3D

signal finished

const Cue := preload("res://scripts/stage/cue.gd")
const Document := preload("res://scripts/dialogue/dialogue_document.gd")
const Bubble := preload("res://scripts/dialogue/dialogue_bubble.gd")
const Actor := preload("res://scripts/stage/story_actor.gd")
const WHITEBOX := "res://scenes/whitebox.tscn"

@export var cues: Array[Cue]
@export var camera: Camera3D
@export var playback: AnimationPlayer
@export var caption_layer: CanvasLayer
@export var ending: Control

var cue_index := -1
var active_line := ""
var _bubble: Bubble
var _document: Dictionary
var _lines: Dictionary
var _reveal: Array[Dictionary]
var _revealed := 0
var _elapsed := 0.0
var _anchor: Node3D


func _ready() -> void:
	_bubble = Bubble.new()
	caption_layer.add_child(_bubble)
	_bubble.choice_selected.connect(_change_line)
	playback.animation_finished.connect(_after_animation)
	get_viewport().size_changed.connect(_update_bubble_layout)
	restart()


func restart() -> void:
	playback.stop()
	active_line = ""
	_bubble.hide()
	ending.hide()
	var cast := get_node_or_null("角色")
	if cast:
		for member in cast.get_children():
			if member is Actor:
				member.say("")
				if member.enter_on_speech:
					member.hide()
	cue_index = -1
	_begin_next_cue()


func return_to_whitebox() -> void:
	get_tree().change_scene_to_file(WHITEBOX)


func _begin_next_cue() -> void:
	while cue_index + 1 < cues.size():
		cue_index += 1
		var cue := cues[cue_index]
		if cue == null:
			continue
		if not cue.animation.is_empty() and playback.has_animation(cue.animation):
			playback.play(cue.animation)
			playback.advance(0.0)
			return
		if _start_dialogue(cue):
			return
	cue_index = cues.size()
	ending.show()
	finished.emit()


func _after_animation(_animation: StringName) -> void:
	if not active_line.is_empty():
		return
	if not _start_dialogue(cues[cue_index]):
		_begin_next_cue()


func _start_dialogue(cue: Cue) -> bool:
	if cue.dialogue_path.is_empty():
		return false
	var loaded := Document.read(cue.dialogue_path)
	if loaded.has("error"):
		push_error(loaded.error)
		return false
	_document = loaded.document
	_lines = loaded.lines
	_show_line(_document.entry)
	return true


func _show_line(id: String) -> void:
	active_line = id
	var line: Dictionary = _lines[id]
	var prepared := Document.prepare(_document, line)
	_reveal = prepared.reveal
	_revealed = 0
	_elapsed = 0.0
	var cue := cues[cue_index]
	var line_animation: StringName = cue.line_animations.get(id, &"")
	if not line_animation.is_empty() and playback.has_animation(line_animation):
		playback.play(line_animation)
	var path := cue.player_anchor if line.speaker == "player" else cue.npc_anchor
	_anchor = get_node_or_null(path) as Node3D if not path.is_empty() else null
	var speaker: String = _document.speakers[line.speaker]
	var cast := get_node_or_null("角色")
	if cast:
		if cue.npc_anchor == NodePath("角色/楼内同伴") and line.speaker == "npc":
			speaker = "周成"
		for member in cast.get_children():
			if member is Actor:
				member.say(speaker)
	_bubble.load_line(speaker, _document.palette, prepared.runs,
		line.get("choices", []), get_viewport().get_visible_rect().size)
	_place_bubble()


func _process(delta: float) -> void:
	if active_line.is_empty():
		return
	_elapsed += delta
	var next := _revealed
	while next < _reveal.size() and float(_reveal[next].time) <= _elapsed:
		next += 1
	if next != _revealed:
		_revealed = next
		_bubble.set_revealed(_reveal[next - 1].end)
		if next == _reveal.size():
			_bubble.finish_reveal()
	_place_bubble()


func _unhandled_input(event: InputEvent) -> void:
	if event is not InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		return_to_whitebox()
	elif not active_line.is_empty() and event.physical_keycode in [KEY_E, KEY_ENTER, KEY_KP_ENTER]:
		get_viewport().set_input_as_handled()
		if _revealed < _reveal.size():
			_revealed = _reveal.size()
			_bubble.finish_reveal()
		elif _lines[active_line].get("choices", []).is_empty():
			_change_line(_lines[active_line].get("next"))


func _change_line(id: Variant) -> void:
	if id != null:
		_show_line(String(id))
		return
	active_line = ""
	_bubble.hide()
	_begin_next_cue()


func _update_bubble_layout() -> void:
	if not active_line.is_empty():
		_bubble.relayout(get_viewport().get_visible_rect().size)
		_place_bubble()


func _place_bubble() -> void:
	var view := get_viewport().get_visible_rect().size
	var anchor := camera.unproject_position(_anchor.global_position) if is_instance_valid(_anchor) else Vector2(view.x * 0.5, view.y * 0.65)
	_bubble.place_at(anchor + cues[cue_index].caption_offset * (view.x / 1280.0), view)
