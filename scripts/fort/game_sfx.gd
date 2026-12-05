extends Node

const CLICK := preload("res://assets/audio/sfx/通用UI点击.ogg")
const CONFIRM := preload("res://assets/audio/sfx/重要UI点击.ogg")
const AMBIENCE := preload("res://assets/audio/sfx/环境音LOOP.ogg")
const STEPS := [
	preload("res://assets/audio/sfx/走路1.ogg"),
	preload("res://assets/audio/sfx/走路2.ogg"),
	preload("res://assets/audio/sfx/走路3.ogg"),
]
var last_step := -1

static func onset_pitch() -> float:
	return pow(2.0, randf_range(-3.0, 3.0) / 1200.0)

func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)

func _on_node_added(node: Node) -> void:
	if not (node is BaseButton or node is PopupMenu):
		return
	var parent := node
	while parent and not parent.is_in_group("audible_menu"):
		parent = parent.get_parent()
	if not parent:
		return
	if node is BaseButton:
		node.pressed.connect(_button_pressed.bind(node))
	elif node is PopupMenu:
		node.id_pressed.connect(func(_id: int): play(CLICK, -9.0))

func _button_pressed(button: BaseButton) -> void:
	play(CONFIRM if button.is_in_group("important_ui") else CLICK, -9.0)

func play(clip: AudioStream, gain_db: float) -> void:
	var voice := AudioStreamPlayer.new()
	voice.process_mode = Node.PROCESS_MODE_ALWAYS
	voice.bus = &"SFX"
	voice.stream = clip
	voice.pitch_scale = onset_pitch()
	voice.volume_db = gain_db
	add_child(voice)
	voice.finished.connect(voice.queue_free)
	voice.play()

func footstep() -> void:
	last_step = (last_step + randi_range(1, STEPS.size() - 1)) % STEPS.size()
	play(STEPS[last_step], -19.0)

func add_ambience(scene: Node) -> void:
	var bed := AudioStreamPlayer.new()
	bed.stream = AMBIENCE
	bed.bus = &"SFX"
	bed.volume_db = -20.0
	scene.add_child(bed)
	bed.play()
