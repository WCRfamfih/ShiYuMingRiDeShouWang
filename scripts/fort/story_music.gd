extends Node

enum Cue { SILENT, THEME, STORY, PUZZLE }

const STORY_TRACKS: Array[AudioStream] = [
	preload("res://assets/audio/music/剧情音乐-未来.mp3"),
	preload("res://assets/audio/music/剧情音乐-过去.mp3"),
]
const PuzzlePair := preload("res://scripts/fort/puzzle_music.gd")
const HANDOFF_SECONDS := 0.55

@onready var _theme: AudioStreamPlayer = $Theme
@onready var _story: AudioStreamPlayer = $Story
@onready var _puzzles: PuzzlePair = $PuzzleMusic

var _destination := Cue.SILENT
var _active := Cue.SILENT
var _next_story := 0
var _fades: Dictionary[AudioStreamPlayer, Tween] = {}


func _ready() -> void:
	_story.finished.connect(_on_story_finished)


func enter_menu() -> void:
	_next_story = 0
	_request(Cue.THEME)


func enter_story(finale: bool) -> void:
	_request(Cue.THEME if finale else Cue.STORY)


func enter_puzzle(finale: bool) -> void:
	_request(Cue.THEME if finale else Cue.PUZZLE)


func set_past(past: bool) -> void:
	_puzzles.set_past(past)


func leave_for_whitebox() -> void:
	_next_story = 0
	_request(Cue.SILENT)


func _request(cue: Cue) -> void:
	_destination = cue
	# Re-evaluate the current scene at the end of the piece. Brief visits to a
	# puzzle never queue a stale cue behind a subsequent story scene.
	if cue == Cue.PUZZLE and _active == Cue.STORY:
		return
	_switch_to(cue)


func _switch_to(cue: Cue) -> void:
	if cue == _active:
		return
	match _active:
		Cue.THEME: _fade(_theme, 0.0)
		Cue.STORY: _fade(_story, 0.0)
		Cue.PUZZLE: _puzzles.set_active(false, HANDOFF_SECONDS)
	_active = cue
	match cue:
		Cue.THEME:
			if not _theme.playing:
				_theme.volume_linear = 0.0
				_theme.play()
			_fade(_theme, db_to_linear(-3.0))
		Cue.STORY:
			_play_next_story()
		Cue.PUZZLE:
			_puzzles.set_active(true, HANDOFF_SECONDS)


func _on_story_finished() -> void:
	if _active != Cue.STORY:
		return
	if _destination == Cue.STORY:
		_play_next_story()
	else:
		_switch_to(_destination)


func _play_next_story() -> void:
	_story.stream = STORY_TRACKS[_next_story]
	_next_story = (_next_story + 1) % STORY_TRACKS.size()
	_story.volume_linear = 0.0
	_story.play()
	_fade(_story, db_to_linear(-7.0))


func _fade(player: AudioStreamPlayer, gain: float) -> void:
	if _fades.has(player):
		_fades[player].kill()
	if not player.playing:
		return
	var ramp := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_fades[player] = ramp
	ramp.tween_property(player, "volume_linear", gain, HANDOFF_SECONDS)
	if gain == 0.0:
		ramp.tween_callback(player.stop)
