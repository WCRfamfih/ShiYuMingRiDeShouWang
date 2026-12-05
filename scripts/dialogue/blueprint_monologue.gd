extends CanvasLayer

const DialogueBubble := preload("res://scripts/dialogue/dialogue_bubble.gd")
const Document := preload("res://scripts/dialogue/dialogue_document.gd")
const ScreenplayNode := preload("res://scripts/dialogue/screenplay_node.gd")
const PALETTE := {"text": "#F1EBE2", "emphasis": "#FFC981", "clue": "#9BE5E7", "danger": "#FF9D92"}

var bubble := DialogueBubble.new()
var actor: CharacterBody3D
var reveal: Array[Dictionary] = []
var elapsed := 0.0
var index := 0
var revealed := false


func _ready() -> void:
	layer = 18
	var shield := Control.new()
	shield.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shield)
	shield.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shield.add_child(bubble)
	get_viewport().size_changed.connect(_resize)
	_set_open(false)


func play(who: CharacterBody3D, reference: String, speaker: String, fallback: String) -> bool:
	var written := _load_line(reference, fallback)
	if written.is_empty():
		return false
	var style: Dictionary = written.style
	var content := Document.prepare(style, written.line)
	actor = who
	actor.set("movement_locked", true)
	reveal = content.reveal
	elapsed = 0.0
	index = 0
	revealed = false
	bubble.load_line(speaker, style.palette, content.runs, [], get_viewport().get_visible_rect().size)
	_set_open(true)
	_place_bubble()
	return true


func _load_line(reference: String, fallback: String) -> Dictionary:
	if not reference.strip_edges().is_empty():
		var found := ScreenplayNode.read(reference, "monologue")
		if found.has("node"):
			var node: Dictionary = found.node
			var graph: Dictionary = found.graph
			var palette := PALETTE.duplicate()
			if graph.get("palette") is Dictionary:
				palette.merge(graph.palette, true)
			if node.get("palette") is Dictionary:
				palette.merge(node.palette, true)
			var defaults := {}
			if graph.get("defaults") is Dictionary:
				defaults.merge(graph.defaults, true)
			if node.get("defaults") is Dictionary:
				defaults.merge(node.defaults, true)
			var line := {"paragraphs": node.get("paragraphs"), "style": node.get("style", {})}
			if Document.validate_spoken_text(line, palette, defaults):
				return {"line": line, "style": {"palette": palette, "defaults": defaults}}
		if not found.get("unbound", false):
			push_warning("独白 %s：%s" % [reference, found.get("error", "正文或文字效果无效")])
	if fallback.strip_edges().is_empty():
		return {}
	var paragraphs: Array[Dictionary] = []
	for paragraph in fallback.replace("\r\n", "\n").replace("\r", "\n").split("\n"):
		paragraphs.append({"runs": [{"text": paragraph}] if not paragraph.is_empty() else []})
	return {"line": {"paragraphs": paragraphs}, "style": {"palette": PALETTE}}


func _process(delta: float) -> void:
	_place_bubble()
	if revealed:
		return
	elapsed += delta
	while index < reveal.size() and float(reveal[index].time) <= elapsed:
		bubble.set_revealed(reveal[index].end)
		index += 1
	if index == reveal.size():
		_finish_reveal()


func _input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
	elif event.is_action_pressed("dialogue_interact") or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		if revealed:
			close()
		else:
			_finish_reveal()


func _finish_reveal() -> void:
	revealed = true
	bubble.finish_reveal()


func close() -> void:
	bubble.hide()
	_set_open(false)
	if is_instance_valid(actor):
		actor.set("movement_locked", false)
	actor = null


func _set_open(open: bool) -> void:
	visible = open
	set_process(open)
	set_process_input(open)


func _resize() -> void:
	if visible:
		bubble.relayout(get_viewport().get_visible_rect().size)
		_place_bubble()


func _place_bubble() -> void:
	var viewport := get_viewport()
	var camera := viewport.get_camera_3d()
	var size := viewport.get_visible_rect().size
	if camera == null:
		bubble.place_at(size * Vector2(0.5, 0.48), size)
	else:
		var head := actor.global_position + Vector3.UP * 2.30
		bubble.place_at(camera.unproject_position(head), size)
