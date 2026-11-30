extends Node3D

const DialogueDocument := preload("res://scripts/dialogue/dialogue_document.gd")
const DialogueBubble := preload("res://scripts/dialogue/dialogue_bubble.gd")
const INTERACTION_RANGE := 2.10
const HEAD_HEIGHT := 2.30

enum Playback { IDLE, REVEALING, CONTINUE, CHOICES, CLOSING }

@export_file("*.json") var past_dialogue: String
@export_file("*.json") var future_dialogue: String

@onready var world = get_parent()
@onready var camera: Camera3D = $"../Camera"
@onready var npc: CharacterBody3D = $"../DialogueNpc"
@onready var hud: CanvasLayer = $"../HUD"

var bubble := DialogueBubble.new()
var interaction_prompt := Label.new()
var state: Playback = Playback.IDLE
var actor: CharacterBody3D
var speaker: Node3D
var dialogue: Dictionary
var line: Dictionary
var reveal_steps: Array[Dictionary] = []
var reveal_index := 0
var elapsed := 0.0
var camera_tween: Tween
var original_position := Vector3.ZERO
var original_size := 0.0
var hint_seconds := 0.0


func _ready() -> void:
	hud.add_child(bubble)
	bubble.choice_selected.connect(_on_choice)
	interaction_prompt.add_theme_font_size_override("font_size", 16)
	interaction_prompt.add_theme_color_override("font_color", Color("#FFF0D8"))
	interaction_prompt.add_theme_color_override("font_outline_color", Color("#18232D"))
	interaction_prompt.add_theme_constant_override("outline_size", 6)
	interaction_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(interaction_prompt)
	get_viewport().size_changed.connect(_on_viewport_resize)


func _unhandled_input(event: InputEvent) -> void:
	if state == Playback.IDLE and event.is_action_pressed("dialogue_interact") and not event.is_echo():
		var player: CharacterBody3D = world.get_active_player()
		if _can_talk(player):
			get_viewport().set_input_as_handled()
			_start(player)


func _input(event: InputEvent) -> void:
	if state == Playback.IDLE or not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()
		return
	if state == Playback.CLOSING or state == Playback.CHOICES:
		return
	if event.is_action_pressed("dialogue_interact") or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		if state == Playback.REVEALING:
			_finish_line()
		elif state == Playback.CONTINUE:
			_follow(line.get("next"))


func _process(delta: float) -> void:
	if state == Playback.IDLE:
		_update_interaction_prompt(delta)
		return
	interaction_prompt.hide()
	if state == Playback.CLOSING:
		return
	bubble.place_at(camera.unproject_position(_head(speaker)), _viewport_size())
	if state != Playback.REVEALING:
		return
	elapsed += delta
	while reveal_index < reveal_steps.size() and float(reveal_steps[reveal_index].time) <= elapsed:
		bubble.set_revealed(reveal_steps[reveal_index].end)
		reveal_index += 1
	if reveal_index == reveal_steps.size():
		_finish_line()


func _start(player: CharacterBody3D) -> void:
	var path := past_dialogue if world.is_in_past() else future_dialogue
	dialogue = DialogueDocument.read(path)
	if dialogue.has("error"):
		push_warning(dialogue.error)
		interaction_prompt.text = "这段对白暂时不可用"
		hint_seconds = 2.0
		return
	actor = player
	original_position = camera.position
	original_size = camera.size
	world.set_dialogue_active(true)
	_show_line(dialogue.document.entry, 0.45)


func _show_line(id: String, duration: float) -> void:
	line = dialogue.lines[id]
	speaker = actor if line.speaker == "player" else npc
	var formatted := DialogueDocument.prepare(dialogue.document, line)
	reveal_steps = formatted.reveal
	reveal_index = 0
	elapsed = 0.0
	var speaker_name: String = dialogue.document.speakers[line.speaker]
	bubble.load_line(speaker_name, dialogue.document.palette, formatted.runs, line.get("choices", []), _viewport_size())
	bubble.place_at(camera.unproject_position(_head(speaker)), _viewport_size())
	state = Playback.REVEALING
	_frame_pair(duration)


func _finish_line() -> void:
	state = Playback.CONTINUE if line.get("choices", []).is_empty() else Playback.CHOICES
	bubble.finish_reveal()


func _on_choice(target: Variant) -> void:
	if state == Playback.CHOICES:
		_follow(target)


func _follow(target: Variant) -> void:
	if target == null:
		_close()
	else:
		_show_line(target, 0.22)


func _close() -> void:
	if state == Playback.CLOSING:
		return
	state = Playback.CLOSING
	bubble.hide()
	_move_camera(original_position, original_size, 0.32)
	camera_tween.finished.connect(_finish_close)


func _finish_close() -> void:
	world.set_dialogue_active(false)
	state = Playback.IDLE
	actor = null
	speaker = null


func _frame_pair(duration: float) -> void:
	var axes := camera.transform.basis.orthonormalized()
	var points := [actor.position, npc.position, _head(actor), _head(npc)]
	var first: Vector3 = points[0]
	var minimum := Vector2(first.dot(axes.x), first.dot(axes.y))
	var maximum := minimum
	for point: Vector3 in points:
		var projected := Vector2(point.dot(axes.x), point.dot(axes.y))
		minimum = minimum.min(projected)
		maximum = maximum.max(projected)
	var viewport_size := _viewport_size()
	var aspect := viewport_size.x / viewport_size.y
	var top := clampf((bubble.bubble_size.y + 43.0) / viewport_size.y, 0.29, 0.63)
	var bottom := maxf(0.10, (bubble.choice_space() + 22.0) / viewport_size.y)
	var actor_space := maxf(0.20, 1.0 - top - bottom)
	var span := maximum - minimum
	var shot_size := maxf(4.7, maxf((span.x + 1.25) / (0.79 * aspect), (span.y + 0.65) / actor_space))
	var center := (minimum + maximum) * 0.5
	var midpoint := (actor.position + npc.position) * 0.5
	var to_speaker := speaker.position - midpoint
	center.x += clampf(to_speaker.dot(axes.x) * 0.24, -0.28, 0.28)
	center.y += (top - bottom) * shot_size * 0.5 + clampf(to_speaker.dot(axes.y) * 0.16, -0.12, 0.12)
	var target := axes.x * center.x + axes.y * center.y + axes.z * original_position.dot(axes.z)
	_move_camera(target, shot_size, duration)


func _move_camera(target: Vector3, size: float, duration: float) -> void:
	if camera_tween and camera_tween.is_running():
		camera_tween.kill()
	camera_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	camera_tween.tween_property(camera, "position", target, duration)
	camera_tween.tween_property(camera, "size", size, duration)


func _can_talk(player: CharacterBody3D) -> bool:
	if player.movement_locked or player.global_position.distance_squared_to(npc.global_position) > INTERACTION_RANGE * INTERACTION_RANGE:
		return false
	var eye := Vector3.UP * 0.95
	var query := PhysicsRayQueryParameters3D.create(player.global_position + eye, npc.global_position + eye)
	query.exclude = [player.get_rid(), npc.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _update_interaction_prompt(delta: float) -> void:
	var player: CharacterBody3D = world.get_active_player()
	var in_range := _can_talk(player)
	interaction_prompt.visible = in_range
	if not in_range:
		return
	hint_seconds = maxf(0.0, hint_seconds - delta)
	if hint_seconds == 0.0:
		interaction_prompt.text = "E  交谈"
	interaction_prompt.reset_size()
	var point := camera.unproject_position(_head(npc))
	interaction_prompt.position = point - Vector2(interaction_prompt.size.x * 0.5, 26.0)


func _on_viewport_resize() -> void:
	if state != Playback.IDLE and state != Playback.CLOSING:
		bubble.relayout(_viewport_size())
		_frame_pair(0.22)


func _head(person: Node3D) -> Vector3:
	return person.position + Vector3.UP * HEAD_HEIGHT


func _viewport_size() -> Vector2:
	return get_viewport().get_visible_rect().size
