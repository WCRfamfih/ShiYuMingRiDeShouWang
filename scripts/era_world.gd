extends Node3D

enum Era { PAST, FUTURE }

const CLOSED_LEAF_X := 0.59
const OPEN_LEAF_X := 1.75
const FUTURE_PUZZLE := "res://scenes/future_time_puzzle.tscn"
const MODERN_TIME_LAB := "res://scenes/fort/playtest.tscn"
const FORT_PROLOGUE := "res://scenes/fort/stage/prologue.tscn"
const DUAL_ERA_COURTYARD := "res://scenes/fort/dual_era/playtest.tscn"
const FORT_CAMPAIGN := "res://scenes/fort/campaign/playtest.tscn"
const FORT_STORY := "res://scenes/fort/story_campaign.tscn"
const PUZZLE_RETURN_STATE := &"whitebox_before_future_time_puzzle"

@onready var past_player: CharacterBody3D = $PastPlayer
@onready var future_player: CharacterBody3D = $FuturePlayer
@onready var gate_collision: CollisionShape3D = $Level/TimeGate/Shutter/Collision
@onready var left_leaf: Node3D = $Level/TimeGate/Shutter/LeftLeaf
@onready var right_leaf: Node3D = $Level/TimeGate/Shutter/RightLeaf
@onready var reinforcement: Node3D = $Level/TimeGate/Reinforcement
@onready var lost_watch: Node3D = $Level/LostWatch
@onready var environment: Environment = $Environment.environment
@onready var sun: DirectionalLight3D = $Lighting/Sun
@onready var debug_panel: PanelContainer = $HUD/EraDebug
@onready var movement_hint: Label = $HUD/Controls
@onready var era_label: Label = debug_panel.get_node("%EraLabel")
@onready var state_label: Label = debug_panel.get_node("%StateLabel")
@onready var switch_button: Button = debug_panel.get_node("%SwitchEra")
@onready var route_button: Button = debug_panel.get_node("%ChangeRoad")
@onready var clue_button: Button = debug_panel.get_node("%FindClue")
@onready var future_puzzle_button: Button = debug_panel.get_node("%FutureTimePuzzle")
@onready var modern_lab_button: Button = debug_panel.get_node("%ModernTimeLab")
@onready var prologue_button: Button = debug_panel.get_node("%FortPrologue")
@onready var courtyard_button: Button = debug_panel.get_node("%DualEraCourtyard")
@onready var campaign_button: Button = debug_panel.get_node_or_null("%FortCampaign")

var era := Era.PAST
var road_reinforced := false
var clue_found := false
var dialogue_active := false


func _ready() -> void:
	switch_button.pressed.connect(_switch_era)
	route_button.pressed.connect(_toggle_road_reinforcement)
	clue_button.pressed.connect(_toggle_clue)
	future_puzzle_button.pressed.connect(_enter_future_time_puzzle)
	modern_lab_button.pressed.connect(_enter_future_scene.bind(MODERN_TIME_LAB))
	prologue_button.pressed.connect(_enter_scene.bind(FORT_PROLOGUE))
	courtyard_button.pressed.connect(_enter_scene.bind(DUAL_ERA_COURTYARD))
	debug_panel.get_node("%FortStory").pressed.connect(_enter_scene.bind(FORT_STORY))
	if campaign_button:
		campaign_button.pressed.connect(_enter_scene.bind(FORT_CAMPAIGN))
	var tree := get_tree()
	if tree.has_meta(PUZZLE_RETURN_STATE):
		var state: Dictionary = tree.get_meta(PUZZLE_RETURN_STATE)
		tree.remove_meta(PUZZLE_RETURN_STATE)
		era = state.get("era", Era.FUTURE)
		road_reinforced = state.road_reinforced
		clue_found = state.clue_found
		past_player.position = state.past_position
		future_player.position = state.future_position
	_refresh_world()


func _switch_era() -> void:
	if dialogue_active:
		return
	get_node("/root/GameSfx").play(preload("res://assets/audio/sfx/切换时代.ogg"), -10.0)
	era = Era.FUTURE if era == Era.PAST else Era.PAST
	_refresh_world()


func _toggle_road_reinforcement() -> void:
	if era == Era.PAST and not dialogue_active:
		road_reinforced = not road_reinforced
		_refresh_world()


func _toggle_clue() -> void:
	if era == Era.FUTURE and not dialogue_active:
		clue_found = not clue_found
		_refresh_world()


func _enter_future_time_puzzle() -> void:
	_enter_future_scene(FUTURE_PUZZLE)


func _enter_future_scene(path: String) -> void:
	if era == Era.FUTURE:
		_enter_scene(path)


func _enter_scene(path: String) -> void:
	if dialogue_active:
		return
	var tree := get_tree()
	tree.set_meta(PUZZLE_RETURN_STATE, {
		"era": era,
		"road_reinforced": road_reinforced,
		"clue_found": clue_found,
		"past_position": past_player.position,
		"future_position": future_player.position
	})
	if tree.change_scene_to_file(path) != OK:
		tree.remove_meta(PUZZLE_RETURN_STATE)
		push_error("无法打开场景 " + path)


func is_in_past() -> bool:
	return era == Era.PAST


func get_active_player() -> CharacterBody3D:
	return past_player if is_in_past() else future_player


func set_dialogue_active(active: bool) -> void:
	dialogue_active = active
	get_active_player().set("movement_locked", active)
	debug_panel.visible = not active
	movement_hint.visible = not active


func _refresh_world() -> void:
	get_node("/root/EraBanner").enter(era == Era.PAST)
	var in_past := era == Era.PAST
	var gate_closed := not in_past and not road_reinforced
	if gate_closed:
		_clear_closed_gate()
	gate_collision.disabled = not gate_closed
	var leaf_x := CLOSED_LEAF_X if gate_closed else OPEN_LEAF_X
	left_leaf.position.x = -leaf_x
	right_leaf.position.x = leaf_x
	reinforcement.visible = road_reinforced
	lost_watch.visible = in_past and clue_found

	_set_player_active(past_player, in_past)
	_set_player_active(future_player, not in_past)
	environment.ambient_light_color = Color(0.88, 0.91, 0.97) if in_past else Color(0.68, 0.82, 1.0)
	sun.light_color = Color(1.0, 0.94, 0.82) if in_past else Color(0.83, 0.94, 1.0)

	era_label.text = "里世界 · 过去" if in_past else "外世界 · 未来"
	era_label.modulate = Color(1.0, 0.83, 0.66) if in_past else Color(0.66, 0.87, 1.0)
	switch_button.text = "切换到未来" if in_past else "切换到过去"
	route_button.disabled = not in_past
	route_button.text = "撤销加固" if road_reinforced else "加固通道"
	clue_button.disabled = in_past
	future_puzzle_button.visible = not in_past
	modern_lab_button.visible = not in_past
	clue_button.text = "清除线索" if clue_found else "获取线索"
	var road_status := "已开启" if road_reinforced else "封闭"
	var clue_status := "已取得" if clue_found else "未取得"
	state_label.text = "未来通道  %s    ·    怀表线索  %s" % [road_status, clue_status]


func _set_player_active(player: CharacterBody3D, active: bool) -> void:
	player.visible = active
	player.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	var character_canvas := player.get_node("CharacterCanvas") as SubViewport
	character_canvas.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	if not active:
		player.velocity = Vector3.ZERO


func _clear_closed_gate() -> void:
	# Preserve the future player's side of the passage if past reinforcement is undone.
	var gate_box := gate_collision.shape as BoxShape3D
	var future_shape := future_player.get_node("CollisionShape3D").shape as CylinderShape3D
	var offset := future_player.global_position - gate_collision.global_position
	var clearance := Vector2(gate_box.size.x, gate_box.size.z) * 0.5 + Vector2.ONE * future_shape.radius
	if absf(offset.x) < clearance.x and absf(offset.z) < clearance.y:
		var side := -1.0 if offset.z < 0.0 else 1.0
		future_player.global_position.z = gate_collision.global_position.z + side * (clearance.y + 0.05)
