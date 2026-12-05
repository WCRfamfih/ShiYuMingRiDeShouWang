extends Node

const Save := preload("res://scripts/fort/campaign_save.gd")
const Puzzles := preload("res://scripts/fort/campaign.gd")
const Story := preload("res://scripts/stage/story_level.gd")

@export var puzzle_scene: PackedScene
@export var story_scenes: Array[PackedScene]

const PauseMenu := preload("res://scripts/fort/pause_menu.gd")

var _current: Node
var _story_index := -1
var _puzzles_completed := 0
var _findings := {}
var collected_notes := {}
var _puzzle_titles: Array[String]
var _story_titles: PackedStringArray
var _story_after_puzzles: PackedInt32Array
var _save := {}
var _debug_run := false


func configure_save(checkpoint: Dictionary) -> void:
	_save = checkpoint.duplicate(true)
	_findings = _save.get("findings", {})
	collected_notes = _save.get("collected_notes", {})


func _ready() -> void:
	get_node("/root/GameSfx").add_ambience(self)
	add_child(PauseMenu.new())
	var state := puzzle_scene.get_state()
	for index in state.get_node_property_count(0):
		if state.get_node_property_name(0, index) == &"levels":
			_puzzle_titles = Puzzles.level_titles(state.get_node_property_value(0, index))
			break
	for scene in story_scenes:
		var story := scene.instantiate() as Story
		_story_titles.append(story.screenplay_title())
		_story_after_puzzles.append(story.after_puzzle)
		story.free()
	var index: int = _save.get("index", -1)
	match _save.get("kind"):
		"puzzle":
			if index >= 0 and index < _puzzle_titles.size():
				_resume_puzzle(index)
				return
		"story":
			if index >= 0 and index < _story_titles.size():
				_resume_story(index)
				return
	_advance()


func _advance() -> void:
	if _story_index + 1 >= story_scenes.size():
		_checkpoint("story", _story_index, _story_titles[_story_index], true)
		get_tree().change_scene_to_file("res://scenes/fort/credits.tscn")
		return
	var goal := _story_after_puzzles[_story_index + 1]
	if _puzzles_completed < goal:
		var puzzles := puzzle_scene.instantiate() as Puzzles
		puzzles.collected_notes = collected_notes
		puzzles.note_collected.connect(func(_id: String): _on_puzzle_started(puzzles.stage_index))
		puzzles.configure_segment(_puzzles_completed, goal - 1)
		puzzles.segment_finished.connect(_finish_puzzles.bind(puzzles, goal), CONNECT_ONE_SHOT | CONNECT_DEFERRED)
		puzzles.stage_started.connect(_on_puzzle_started)
		_replace(puzzles)
	else:
		_story_index += 1
		var story := story_scenes[_story_index].instantiate() as Story
		story.findings = _findings
		story.in_campaign = true
		story.final_story = _story_index == story_scenes.size() - 1
		story.next_is_story = not story.final_story and _story_after_puzzles[_story_index + 1] <= _puzzles_completed
		story.debug_jump_menu = _make_jump_menu()
		story.finished.connect(_finish_story.bind(story), CONNECT_ONE_SHOT | CONNECT_DEFERRED)
		_replace(story)
		_checkpoint("story", _story_index, _story_titles[_story_index])


func _on_puzzle_started(index: int) -> void:
	_checkpoint("puzzle", index, "第 %02d 关　%s" % [index + 1, _puzzle_titles[index]])


func _checkpoint(kind: String, index: int, title: String, finished := false) -> void:
	if _debug_run or _save.is_empty():
		return
	_save.merge({
		"kind": kind, "index": index, "title": title, "findings": _findings, "collected_notes": collected_notes,
		"updated": Time.get_unix_time_from_system(), "finished": finished or _save.get("finished", false),
	}, true)
	if Save.write(_save) != OK:
		push_warning("主线存档写入失败")


func _finish_puzzles(puzzles: Puzzles, goal: int) -> void:
	if puzzles == _current:
		_puzzles_completed = goal
		get_node("/root/LevelTransition").play(_advance)


func _finish_story(story: Story) -> void:
	if story == _current:
		get_node("/root/LevelTransition").play(_advance)


func _make_jump_menu() -> MenuButton:
	var menu := MenuButton.new()
	menu.name = "DebugLevelJump"
	menu.text = "跳关调试"
	menu.flat = false
	menu.custom_minimum_size.x = 92.0
	var view_button := InputEventJoypadButton.new()
	view_button.button_index = JOY_BUTTON_BACK
	var shortcut := Shortcut.new()
	shortcut.events = [view_button]
	menu.shortcut = shortcut
	menu.tooltip_text = "跳关调试（Xbox 视图键）"
	menu.focus_mode = Control.FOCUS_NONE
	var popup := menu.get_popup()
	var puzzles := PopupMenu.new()
	puzzles.name = "PuzzleLevels"
	puzzles.max_size.y = 560
	popup.add_submenu_node_item("解谜关", puzzles)
	for index in _puzzle_titles.size():
		puzzles.add_item("%02d  %s" % [index + 1, _puzzle_titles[index]], index)
	puzzles.id_pressed.connect(_jump_to_puzzle, CONNECT_DEFERRED)
	var stories := PopupMenu.new()
	stories.name = "StoryLevels"
	popup.add_submenu_node_item("剧情关", stories)
	for index in _story_titles.size():
		stories.add_item("%02d  %s" % [index + 1, _story_titles[index]], index)
	stories.id_pressed.connect(_jump_to_story, CONNECT_DEFERRED)
	return menu


func _jump_to_puzzle(index: int) -> void:
	_debug_run = true
	get_node("/root/LevelTransition").play(_resume_puzzle.bind(index))


func _resume_puzzle(index: int) -> void:
	# Resume the route before the first story that follows this puzzle.
	for story_index in _story_after_puzzles.size():
		if _story_after_puzzles[story_index] > index:
			_story_index = story_index - 1
			_puzzles_completed = index
			_advance()
			return


func _jump_to_story(index: int) -> void:
	_debug_run = true
	get_node("/root/LevelTransition").play(_resume_story.bind(index))


func _resume_story(index: int) -> void:
	_story_index = index - 1
	_puzzles_completed = _story_after_puzzles[index]
	_advance()


func _replace(next: Node) -> void:
	if is_instance_valid(_current):
		remove_child(_current)
		_current.queue_free()
	_current = next
	add_child(_current)

func pause_checkpoint() -> Dictionary:
	var state := Save.new_run()
	var puzzle := _current as Puzzles
	var index := puzzle.stage_index if puzzle else _story_index
	state.merge({"kind": "puzzle" if puzzle else "story", "index": index,
		"title": ("第 %02d 关　%s" % [index + 1, _puzzle_titles[index]]) if puzzle else _story_titles[index],
		"updated": Time.get_unix_time_from_system(), "finished": false, "findings": _findings.duplicate(true),
		"collected_notes": collected_notes.duplicate(true)})
	return state


func restore_checkpoint(state: Dictionary) -> void:
	configure_save(state)
	_debug_run = false
	if state.kind == "puzzle":
		_resume_puzzle(state.index)
	else:
		_resume_story(state.index)


func restart_current() -> void:
	if _current is Puzzles:
		_current.load_stage(_current.stage_index)
	else:
		_resume_story(_story_index)
