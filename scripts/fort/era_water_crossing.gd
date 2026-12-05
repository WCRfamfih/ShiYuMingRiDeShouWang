extends "res://scripts/fort/dual_era_module.gd"

const Landing := preload("res://scripts/fort/era_legacy_landing.gd")
const EARLY_LIMIT := 0.24
const LATE_LIMIT := 0.76

@export var title := "河埠水位"
@export var focus: Marker3D
@export var shore: Marker3D
@export var shore_highlights: Array[Node3D]
@export var relay: Marker3D
@export var relay_display: Node3D
@export var relay_highlight: Node3D
@export var landing: Landing
@export var center_apron: Node3D
## Some works sites use a fixed upper span in the past, supported by the completed landing.
@export var past_work_span: StaticBody3D
@export var history: AnimationPlayer
@export_range(0.0, 1.0, 0.01) var past_time := 0.0
@export_range(0.0, 1.0, 0.01) var initial_time := 1.0

var committed := 1.0
var time := 1.0
var reached_relay := false
var chose_low := false
var chose_high_at_relay := false
var _from_relay := false
var _past := false


func _ready() -> void:
	committed = initial_time
	if center_apron:
		if landing:
			landing.masonry.visibility_changed.connect(_sync_center_apron)
		_sync_center_apron()


func _sync_center_apron() -> void:
	var supported := landing != null and landing.built
	var fixed_span := _past and past_work_span != null
	_set_walkable(center_apron, supported and not fixed_span)
	if past_work_span:
		_set_walkable(past_work_span, supported and fixed_span)
		_set_walkable($EastFloat, not fixed_span)
		_set_walkable($EastQuayApron, not fixed_span)


func _set_walkable(part: Node3D, active: bool) -> void:
	part.visible = active
	part.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED


func set_past(past: bool) -> void:
	_past = past
	if past_work_span:
		_sync_center_apron()
	seek(past_time if past else committed)
	if relay_display:
		relay_display.visible = not past and landing != null and landing.built


func interactions(past: bool) -> Array[Dictionary]:
	if past:
		return []
	var actions: Array[Dictionary] = [action_at(shore, "回放" + title, _begin.bind(false), shore_highlights)]
	if landing and landing.built:
		actions.append(action_at(relay, "在石台上调整水位时点", _begin.bind(true), [relay_highlight if relay_highlight else landing.masonry]))
	return actions


func _begin(from_relay: bool) -> void:
	_from_relay = from_relay
	reached_relay = reached_relay or from_relay
	replay_requested.emit(self)


func seek(value: float) -> void:
	time = clampf(value, 0.0, 1.0)
	if history.assigned_animation != &"water_history":
		history.play(&"water_history")
		history.pause()
	history.seek(time * history.get_animation(&"water_history").length, true, true)


func history_caption() -> String:
	var stamp := "%02d:%02d" % [8 + floori(time * 4.0), floori(fmod(time * 240.0, 60.0))]
	if time <= EARLY_LIMIT:
		return stamp + "　低水位，浮板与低岸连通"
	if time >= LATE_LIMIT:
		return stamp + "　高水位，浮板升到东岸石阶高度"
	return stamp + "　水位上涨中，浮板悬在两层之间"


func replay_value() -> float:
	return committed


func replay_button() -> String:
	return "保留此水位"


func can_record() -> bool:
	return true


func commit_history() -> String:
	committed = time
	chose_low = chose_low or time <= EARLY_LIMIT
	chose_high_at_relay = chose_high_at_relay or (_from_relay and time >= LATE_LIMIT)
	return "水位停在所选时点。"


func cancel_history() -> void:
	seek(committed)


func objective_text(past: bool) -> String:
	if not landing:
		return "请为水位机关指定落脚台。"
	if past:
		return "沿后侧施工道到河中石基，把落脚台砌好。" if not landing.built else "石台已建好。切回现代，在两种水位间换路。"
	if not landing.built:
		return "浮板能随水位升降。中间缺个落脚点，先回过去砌台。"
	if chose_high_at_relay:
		return "从石台上层走上第二块浮板，去东岸终点。"
	if reached_relay:
		return "走到石台顶，保留高水位，再从上层过另一段。"
	if chose_low and committed <= EARLY_LIMIT:
		return "沿第一块浮板走到中间石台，再走上顶层。"
	return "在岸边保留低水位，让第一块浮板接上低岸。"


func can_finish() -> bool:
	return landing != null and landing.built and chose_low and chose_high_at_relay


func player_returned_to_start(past: bool) -> void:
	if not past:
		reached_relay = false
		chose_high_at_relay = false
