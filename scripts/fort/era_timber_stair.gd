extends Node3D

const FAILURE_START := 0.22
const FALL_START := 0.55
const HISTORICAL_SECONDS := 48

@export var title := "木楼梯"
@export var socket_names := PackedStringArray(["井侧", "墙侧"])
## 按两个支点的顺序绑定记下失效位置时的独白。
@export var failure_monologue_refs: PackedStringArray
@export_enum("左侧", "右侧") var weak_socket := 1
@export var sockets: Array[Marker3D]
@export var observation: Marker3D
@export var focus: Marker3D
@export var braces: Array[Node3D]
@export var left_highlight: Array[Node3D]
@export var right_highlight: Array[Node3D]
@export var walk_surface: CollisionShape3D
@export var history_animation: AnimationPlayer

var observed := false
var support := -1
var history_time := 1.0


func support_highlight(index: int) -> Array[Node3D]:
	return left_highlight if index == 0 else right_highlight


func is_preserved() -> bool:
	return support == weak_socket


func set_past(past: bool) -> void:
	var intact := past or is_preserved()
	seek(0.0 if intact else 1.0)
	walk_surface.set_deferred("disabled", not intact)
	for index in braces.size():
		braces[index].visible = index == support


func seek(value: float) -> void:
	history_time = clampf(value, 0.0, 1.0)
	var clip := &"left_failure" if weak_socket == 0 else &"right_failure"
	if history_animation.assigned_animation != clip:
		history_animation.play(clip)
		history_animation.pause()
	history_animation.seek(history_time * history_animation.get_animation(clip).length, true, true)


func can_record() -> bool:
	return history_time >= FAILURE_START and history_time < FALL_START


func history_caption() -> String:
	var seconds := roundi(history_time * HISTORICAL_SECONDS)
	var trace := "两侧榫口都还在承重"
	if can_record():
		trace = socket_names[weak_socket] + "榫口先退出，踏板开始偏斜"
	elif history_time >= FALL_START:
		trace = "踏板落下，已看不出哪一侧先松脱"
	return "%02d 秒　%s" % [seconds, trace]


func replay_value() -> float:
	return 1.0


func replay_button() -> String:
	return "记下松脱处"


func failure_monologue_ref() -> String:
	return failure_monologue_refs[weak_socket] if weak_socket < failure_monologue_refs.size() else ""


func commit_history() -> String:
	observed = true
	set_past(false)
	return "记下了：%s榫口最先松脱。切回过去，到这个支点加固。" % socket_names[weak_socket]


func cancel_history() -> void:
	set_past(false)
