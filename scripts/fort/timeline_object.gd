@tool
extends Node3D

const HISTORY_CLIP := &"history"

@export var title := "历史物件"
@export_multiline var hint := ""
@export_range(1.0, 600.0, 1.0) var history_seconds := 60.0
@export_range(0.0, 1.0, 0.01) var initial_time := 1.0
@export var event_starts := PackedFloat32Array([0.0, 0.33, 0.67])
@export var task_caption := ""
@export var task_phase := -1
@export var followup_caption := ""
@export var followup_phase := -1
@export var confirm_phase := -1
@export var event_names := PackedStringArray()
@export var event_evidence := PackedStringArray()
@export var poses: Array[Node3D]
@export var history_animation: AnimationPlayer
@export var preview_offset := Vector3.ZERO
## Orthographic size when framing the player with a small item. Zero keeps the walking zoom.
@export_range(0.0, 12.0, 0.1) var inspection_size := 0.0
@export var interaction_offset := Vector3.ZERO:
	set(value):
		interaction_offset = value
		_place_marker()
@export_range(0.25, 8.0, 0.05) var interaction_reach := 1.5
@export var interaction_marker: Marker3D
## Optional model at an observation point away from the object being rewound.
@export var interaction_visual: Node3D

var lab: Node3D
var time := 1.0
var phase := -1
var confirmed_phases := {}


func _ready() -> void:
	_place_marker()


func _place_marker() -> void:
	if is_instance_valid(interaction_marker):
		interaction_marker.position = interaction_offset


func register(host: Node3D) -> void:
	bind(host, to_global(interaction_offset), interaction_reach, interaction_visual)


func bind(host: Node3D, at: Vector3, reach: float, control_visual: Node3D = null, observation: Node3D = null) -> void:
	lab = host
	var targets: Array[Node3D] = [control_visual if control_visual else self]
	lab.add_timeline(title, at, initial_time, seek, read_evidence, hint, reach, history_seconds, current_time,
		observation.global_position if observation else to_global(preview_offset), targets,
		[self, observation] if observation else [self], inspection_size)
	if not task_caption.is_empty():
		lab.interactions.back().commit = func(): confirmed_phases[phase] = true
	if confirm_phase >= 0:
		lab.interactions.back().can_commit = func() -> bool: return phase == confirm_phase


func current_time() -> float:
	return time


func seek(value: float) -> void:
	time = clampf(value, 0.0, 1.0)
	var animated := history_animation != null and history_animation.has_animation(HISTORY_CLIP)
	if animated:
		if history_animation.assigned_animation != HISTORY_CLIP:
			history_animation.play(HISTORY_CLIP)
		if history_animation.is_playing():
			history_animation.pause()
		history_animation.seek(time * history_animation.get_animation(HISTORY_CLIP).length, true, true)
	var next := 0
	for index in range(1, event_starts.size()):
		if time + 0.00001 < event_starts[index]:
			break
		next = index
	if phase == next:
		return
	phase = next
	for index in poses.size():
		var pose := poses[index]
		if pose:
			var active := index == phase
			if not animated:
				pose.visible = active
			pose.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED


func read_evidence(_value: float) -> String:
	var title_at_time := event_names[phase] if phase >= 0 and phase < event_names.size() else ""
	var evidence := event_evidence[phase] if phase >= 0 and phase < event_evidence.size() else ""
	return (title_at_time + "    " + evidence).strip_edges()


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if event_starts.is_empty() or event_starts[0] != 0.0:
		warnings.append("历史阶段应从 0 开始。")
	for index in range(1, event_starts.size()):
		if event_starts[index] <= event_starts[index - 1] or event_starts[index] > 1.0:
			warnings.append("历史时点须按先后排列，结束时点最多为 1。")
			break
	if event_names.size() != event_starts.size() or poses.size() != event_starts.size():
		warnings.append("请为每个历史阶段指定标题和对应节点。")
	if history_animation and not history_animation.has_animation(HISTORY_CLIP):
		warnings.append("请选择含 history 动画的播放器。")
	return warnings
