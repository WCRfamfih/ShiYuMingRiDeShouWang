extends Control

signal finished

const ActionHints := preload("res://scripts/fort/action_hints.gd")
const FortHUD := preload("res://scripts/fort/hud_theme.gd")
const View := preload("res://scripts/stage/story_view.gd")
const Bubble := preload("res://scripts/dialogue/dialogue_bubble.gd")
const Dialogue := preload("res://scripts/dialogue/dialogue_document.gd")
const WHITEBOX := "res://scenes/whitebox.tscn"
const ASSETS := "res://data/story/assets/"
const PALETTE := {"text": "#F1EBE2", "emphasis": "#FFC981", "clue": "#9BE5E7", "danger": "#FF9D92"}
const LEAD_PORTRAITS := {
	"林知微": preload("res://assets/character/story/portraits/lin_portrait.png"),
	"沈砚": preload("res://assets/character/story/portraits/shen_portrait.png"),
}

enum Phase { SHOT, INTERACT, LINE, END }

@export_file("*.json") var screenplay_path := ""
@export_range(0, 36) var after_puzzle := 0
@export var finale_music := false
@export var default_view := ""
@export var scene_views: Dictionary[String, String]
## Shot cues are keyed by the persistent ID of their blueprint node.
@export var cue_shots: Dictionary[String, Dictionary]
@export var retry_event := ""
@export var departure_prompt := ""

var debug_jump_menu: MenuButton
var findings: Dictionary = {}
var in_campaign := false
var final_story := false
var next_is_story := false
var _scenes: Array = []
var _index := -1
var _graph: Dictionary
var _nodes: Dictionary
var _edges: Dictionary
var _next := ""
var _speaker := ""
var _text_treatment := ""
var _reveal: Array[Dictionary] = []
var _revealed := 0
var _elapsed := 0.0
var _choice_count := 0
var _phase := Phase.SHOT
var _timer: Tween
var _reward := ""
var _clip := ""
var _step := 0.0
var _left := ""
var _right := ""
var _returned := false

var _view: View
var _bubble: Bubble
var _title: Label
var _scene_title: Label
var _caption: Label
var _screen_text: Label
var _reward_label: Label
var _portrait: TextureRect
var _choice_hint: Button
var _button: Button
var _retry: Button
var _sound: AudioStreamPlayer


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_build_hud()
	var script := _read_json(screenplay_path)
	_title.text = _screenplay_title(script)
	if not script.get("scenes") is Array or script.scenes.is_empty():
		push_error("无法播放剧情剧本：" + screenplay_path)
		_caption.text = "剧本资源未找到"
		_finish()
		return
	get_node("/root/CampaignScore").enter_story(finale_music)
	_scenes = script.scenes
	_next_scene()


func _build_hud() -> void:
	theme = FortHUD.shared()
	var backdrop := ColorRect.new()
	backdrop.color = FortHUD.INK
	backdrop.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_view = View.new()
	add_child(_view)
	_view.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_view.attach_effects(self)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	add_child(top)
	top.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	top.offset_left = 24
	top.offset_right = -24
	top.offset_top = 17
	var headings := VBoxContainer.new()
	headings.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(headings)
	_title = _label(headings, 24)
	_title.add_theme_color_override("font_color", FortHUD.ACCENT)
	_scene_title = _label(headings, 15)
	_scene_title.add_theme_color_override("font_color", FortHUD.MUTED)
	if debug_jump_menu:
		debug_jump_menu.get_popup().theme = FortHUD.shared()
		top.add_child(debug_jump_menu)
	var quit := Button.new()
	quit.text = "主菜单" if in_campaign else "返回白盒"
	quit.focus_mode = FOCUS_NONE
	quit.pressed.connect(_exit_story)
	top.add_child(quit)

	_caption = _label(self, 22)
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_caption.set_anchor_and_offset(SIDE_LEFT, 0.23, 0.0)
	_caption.set_anchor_and_offset(SIDE_RIGHT, 0.77, 0.0)
	_caption.set_anchor_and_offset(SIDE_TOP, 0.31, 0.0)
	_caption.set_anchor_and_offset(SIDE_BOTTOM, 0.67, 0.0)
	_screen_text = _label(self, 24)
	_screen_text.hide()

	_portrait = TextureRect.new()
	_portrait.mouse_filter = MOUSE_FILTER_IGNORE
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(_portrait)
	_portrait.hide()

	_bubble = Bubble.new()
	_bubble.show_action_hints = false
	add_child(_bubble)
	_bubble.choice_selected.connect(_walk)
	resized.connect(_layout_line)

	var bottom := VBoxContainer.new()
	bottom.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(bottom)
	bottom.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	bottom.offset_top = -104
	bottom.offset_left = 24
	bottom.offset_right = -24
	bottom.offset_bottom = -18
	bottom.alignment = BoxContainer.ALIGNMENT_END
	_reward_label = _label(bottom, 17)
	_reward_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reward_label.add_theme_color_override("font_color", FortHUD.ACCENT)
	var actions := ActionHints.new()
	add_child(actions)
	_retry = actions.add_action("R", "X", "试一次回溯", _retry_rewind, ["rewind"])
	_retry.hide()
	_button = actions.add_action("E", "A", "继续", advance, ["dialogue_interact"])
	_choice_hint = actions.add_action("Enter", "A", "选定回应")
	_choice_hint.hide()

	_sound = AudioStreamPlayer.new()
	_sound.bus = &"SFX"
	add_child(_sound)


func _label(parent: Control, font_size: int) -> Label:
	var label := Label.new()
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_shadow_color", FortHUD.SHADOW)
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.add_theme_constant_override("shadow_outline_size", 5)
	parent.add_child(label)
	return label


func _next_scene() -> void:
	_index += 1
	if _index >= _scenes.size():
		_finish()
		return
	var scene: Dictionary = _scenes[_index]
	_scene_title.text = scene.get("title", "")
	_graph = scene.get("blueprint", {})
	_nodes = {}
	_edges = {}
	var entry := ""
	for item: Dictionary in _graph.get("nodes", []):
		_nodes[item.id] = item
		if entry.is_empty() and item.type in ["event", "npc"]:
			entry = item.id
	for edge: Dictionary in _graph.get("edges", []):
		_edges[[edge.from, edge.port]] = edge.to
	_left = scene_views.get(scene.id, _asset_path(scene.get("location", "")))
	if _left.is_empty():
		_left = default_view
	_right = ""
	_view.stage(_left, "", "Wide")
	_view.effect("clear")
	_caption.text = ""
	_reward_label.text = ""
	_walk(entry)


func _walk(from: Variant) -> void:
	_bubble.hide()
	_portrait.hide()
	_view.say("")
	_retry.hide()
	_caption.text = ""
	_screen_text.hide()
	_text_treatment = ""
	var id := String(from) if from != null else ""
	var visited := {}
	while _nodes.has(id) and not visited.has(id):
		visited[id] = true
		var item: Dictionary = _nodes[id]
		_next = _edges.get([item.id, "next"], "")
		if cue_shots.has(id) and _show_shot(cue_shots[id]):
			return
		match String(item.type):
			"line", "monologue":
				if _show_line(item):
					return
			"end":
				break
		id = _next
	if visited.has(id) and _nodes[id].type != "end":
		push_warning("剧情节点形成无对白循环：" + id)
	_next_scene()


func _show_shot(shot: Dictionary) -> bool:
	_left = shot.get("left", _left)
	_right = shot.get("right", _right)
	if shot.has("start_framing"):
		_view.stage(_left, _right, shot.start_framing)
	_view.stage(_left, _right, shot.get("framing", ""), shot.get("right_framing", ""), float(shot.get("zoom", 1.0)))
	_view.effect(shot.get("effect", ""))
	_view.actor_leaves(shot.get("actor_leaves", ""))
	_clip = shot.get("clip", "")
	_view.clip(_clip, shot.get("clip_end", false))
	_step = float(shot.get("step", 0.0))
	if _step != 0.0 and not shot.has("prompt"):
		_view.step_traveler(_step)
		_step = 0.0
	var sound: String = shot.get("sound", "")
	if not sound.is_empty() and ResourceLoader.exists(sound, "AudioStream"):
		_sound.stream = load(sound) as AudioStream
		_sound.pitch_scale = preload("res://scripts/fort/game_sfx.gd").onset_pitch()
		_sound.play()
	_caption.text = shot.get("caption", "")
	_text_treatment = shot.get("text_treatment", "")
	_reward = shot.get("reward", "")
	if shot.has("prompt"):
		_phase = Phase.INTERACT
		_offer(shot.prompt)
		return true
	var seconds := float(shot.get("hold", 0.0))
	if seconds > 0.0:
		_phase = Phase.SHOT
		_offer("继续")
		_timer = create_tween()
		_timer.tween_interval(seconds)
		_timer.tween_callback(advance)
		return true
	return false


func _show_line(item: Dictionary) -> bool:
	var palette := PALETTE.duplicate()
	palette.merge(_graph.get("palette", {}), true)
	palette.merge(item.get("palette", {}), true)
	var defaults: Dictionary = _graph.get("defaults", {}).duplicate()
	defaults.merge(item.get("defaults", {}), true)
	if not Dialogue.validate_spoken_text(item, palette, defaults):
		return false
	var prepared := Dialogue.prepare({"defaults": defaults}, item)
	_reveal = prepared.reveal
	_revealed = 0
	_elapsed = 0.0
	var speaker: Dictionary = item.get("speaker", {})
	var asset := _read_json(ASSETS + String(speaker.get("asset", "")) + ".json")
	_speaker = asset.get("name", speaker.get("name", "主角"))
	var side := -1
	if _speaker == "林知微":
		side = 0
	elif _speaker in ["沈砚", "周成", "陈里长", "士兵"]:
		side = 1
	_view.focus_side(side)
	_view.say(_speaker)
	var choices := []
	for choice: Dictionary in item.get("choices", []):
		choices.append({"label": choice.get("label", ""), "target": _edges.get([item.id, choice.id], "")})
	_choice_count = choices.size()
	_phase = Phase.LINE
	if choices.is_empty() and _text_treatment in ["letter", "vertical"]:
		_portrait.hide()
		_display_screen_text(prepared.runs)
	else:
		_text_treatment = ""
		_portrait.texture = _line_portrait()
		_portrait.visible = _portrait.texture != null
		_bubble.load_line(_speaker, palette, prepared.runs, choices, size)
		_layout_line()
	_offer("展开")
	return true


func _line_portrait() -> Texture2D:
	var artwork: Texture2D = LEAD_PORTRAITS.get(_speaker)
	if not artwork:
		return null
	var portrait := AtlasTexture.new()
	portrait.atlas = artwork
	var image_size := artwork.get_size()
	var top := floorf(image_size.y * 0.13)
	var frame := Rect2(0, top, image_size.x, image_size.y - top)
	if _speaker == "沈砚":
		# Match the face scale in Lin's portrait and keep the cap inside the frame.
		frame.size = (frame.size / 1.5).floor()
		frame.position = (image_size * Vector2(0.18, 0.16)).floor()
	portrait.region = frame
	portrait.filter_clip = true
	return portrait


func _display_screen_text(runs: Array[Dictionary]) -> void:
	var copy := ""
	for span in runs:
		copy += span.text
	var vertical := _text_treatment == "vertical"
	var styled := LabelSettings.new()
	styled.font_size = 16 if vertical else 26
	styled.line_spacing = 3 if vertical else 17
	styled.font_color = FortHUD.PAPER if vertical else FortHUD.INK
	if vertical:
		styled.shadow_size = 3
		styled.shadow_color = Color("#090b0e")
		styled.shadow_offset = Vector2(2, 1)
	else:
		_view.effect("clear")
	_screen_text.label_settings = styled
	_screen_text.autowrap_mode = TextServer.AUTOWRAP_OFF if vertical else TextServer.AUTOWRAP_WORD_SMART
	_screen_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if vertical else HORIZONTAL_ALIGNMENT_LEFT
	_screen_text.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_screen_text.set_anchor_and_offset(SIDE_LEFT, 0.86 if vertical else 0.225, 0.0)
	_screen_text.set_anchor_and_offset(SIDE_RIGHT, 0.93 if vertical else 0.77, 0.0)
	_screen_text.set_anchor_and_offset(SIDE_TOP, 0.08 if vertical else 0.25, 0.0)
	_screen_text.set_anchor_and_offset(SIDE_BOTTOM, 0.92 if vertical else 0.76, 0.0)
	_screen_text.text = "\n".join(copy.split("")) if vertical else copy
	_screen_text.visible_characters = 0
	_screen_text.show()


func _layout_line() -> void:
	if _bubble == null or not _bubble.visible:
		return
	_bubble.relayout(size)
	var anchor := size * Vector2(0.50, 0.89)
	if not _right.is_empty():
		if _speaker == "林知微":
			anchor.x = size.x * 0.28
		elif _speaker in ["沈砚", "周成", "陈里长", "士兵"]:
			anchor.x = size.x * 0.72
	_bubble.place_at(anchor, size)
	if _portrait.visible:
		var limit := size * Vector2(0.31, 0.61)
		var image_size := _portrait.texture.get_size()
		var zoom := minf(limit.x / image_size.x, limit.y / image_size.y)
		_portrait.size = image_size * zoom
		_portrait.position = Vector2(0.0 if _speaker == "林知微" else size.x - _portrait.size.x, size.y - _portrait.size.y)


func _process(delta: float) -> void:
	if _phase != Phase.LINE or _revealed >= _reveal.size():
		return
	_elapsed += delta
	while _revealed < _reveal.size() and float(_reveal[_revealed].time) <= _elapsed:
		var count: int = _reveal[_revealed].end
		if _screen_text.visible:
			_screen_text.visible_characters = count * 2 - 1 if _text_treatment == "vertical" else count
		else:
			_bubble.set_revealed(count)
		_revealed += 1
	if _revealed == _reveal.size():
		_reveal_all()


func advance() -> void:
	match _phase:
		Phase.END:
			if _returned:
				return
			_returned = true
			if in_campaign:
				finished.emit()
			else:
				_exit_story()
		Phase.LINE:
			if _revealed < _reveal.size():
				_reveal_all()
			elif _choice_count == 0:
				_walk(_next)
		Phase.SHOT, Phase.INTERACT:
			if _timer:
				_timer.kill()
				_timer = null
			if not _clip.is_empty():
				_view.clip(_clip, true)
				_clip = ""
			if _step != 0.0:
				var distance := _step
				_step = 0.0
				_view.step_traveler(distance)
				_phase = Phase.SHOT
				_button.hide()
				_timer = create_tween()
				_timer.tween_interval(0.97)
				_timer.tween_callback(advance)
				return
			if not _reward.is_empty() and not findings.has(_reward):
				findings[_reward] = true
				_reward_label.text = "已取得 · " + _reward
			_reward = ""
			_walk(_next)


func _reveal_all() -> void:
	_revealed = _reveal.size()
	if _screen_text.visible:
		_screen_text.visible_characters = -1
	else:
		_bubble.finish_reveal()
	_offer("继续" if _choice_count == 0 else "")


func _retry_rewind() -> void:
	if _phase != Phase.END or not _nodes.has(retry_event):
		return
	_index -= 1
	_walk(retry_event)


func _finish() -> void:
	_phase = Phase.END
	_bubble.hide()
	_portrait.hide()
	_retry.visible = not retry_event.is_empty() and _nodes.has(retry_event)
	if final_story:
		_offer("")
		advance()
	elif in_campaign and not departure_prompt.is_empty():
		_offer(departure_prompt)
	elif next_is_story:
		_offer("继续剧情")
	elif in_campaign:
		_offer("继续旅程")
	else:
		_offer("返回白盒")


func _offer(text: String) -> void:
	_choice_hint.visible = text.is_empty() and _choice_count > 0
	_button.text = text
	_button.visible = not text.is_empty()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("ui_cancel") and not in_campaign:
		get_viewport().set_input_as_handled()
		_exit_story()
	elif _retry.visible and event.is_action_pressed("rewind"):
		get_viewport().set_input_as_handled()
		_retry_rewind()
	elif event.is_action_pressed("dialogue_interact") or event.is_action_pressed("ui_accept"):
		if _button.visible:
			get_viewport().set_input_as_handled()
			advance()


func _exit_story() -> void:
	if in_campaign:
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	else:
		get_node("/root/CampaignScore").leave_for_whitebox()
		get_tree().change_scene_to_file(WHITEBOX)


func _asset_path(id: String) -> String:
	if id.is_empty():
		return ""
	return _resource_path(_read_json(ASSETS + id + ".json").get("resource", ""))


func _resource_path(path: String) -> String:
	return "" if path.is_empty() else "res://" + path.trim_prefix("res://")


func screenplay_title() -> String:
	return _screenplay_title(_read_json(screenplay_path))


func _screenplay_title(script: Dictionary) -> String:
	return script.get("title", "剧情关")


func _read_json(path: String) -> Dictionary:
	if path.is_empty() or not FileAccess.file_exists(path):
		return {}
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(path).trim_prefix("\uFEFF"))
	return value if value is Dictionary else {}
