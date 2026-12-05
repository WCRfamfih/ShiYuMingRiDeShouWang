@tool
extends "res://scripts/fort/timeline_object.gd"

signal route_verified

const ROUTE_LEGIBLE_UNTIL := 0.25
const DOOR_LEGIBLE_FROM := 0.80

@export var route_symbol := "B"
@export var current_door := "07"
@export var first_record: Label
@export var final_record: Label3D
@export var verification_offset := Vector3(2.4, 0.0, 1.25):
	set(value):
		verification_offset = value
		_place_verification()
@export var verification_marker: Marker3D
@export var verification_highlight: Node3D

var route_rubbing := ""
var door_rubbing := ""
var verified := false


func _ready() -> void:
	super._ready()
	_place_verification()
	if first_record:
		first_record.text = "沿石埠走 / 线路 " + route_symbol
		var plate := first_record.get_viewport() as SubViewport
		var paper: MeshInstance3D = $"水渍/图纸"
		(paper.material_override as ShaderMaterial).set_shader_parameter("ink_plate", plate.get_texture())
		plate.render_target_update_mode = SubViewport.UPDATE_ONCE
	if final_record:
		final_record.text = "补记门牌 / " + current_door


func _place_verification() -> void:
	if is_instance_valid(verification_marker):
		verification_marker.position = verification_offset


func register(host: Node3D) -> void:
	super.register(host)
	host.add_action("核对路线与门牌", to_global(verification_offset), inspect_exit, 1.45,
		[verification_highlight if verification_highlight else self])


func bind(host: Node3D, at: Vector3, reach: float, control_visual: Node3D = null, observation: Node3D = null) -> void:
	super.bind(host, at, reach, control_visual, observation)
	host.interactions.back()["rubbing_map"] = self


func rubbing_caption() -> String:
	if time <= ROUTE_LEGIBLE_UNTIL:
		return "拓下路线" if route_rubbing.is_empty() else "路线已拓"
	if time >= DOOR_LEGIBLE_FROM:
		return "拓下门牌" if door_rubbing.is_empty() else "门牌已拓"
	return "字迹不清"


func can_take_rubbing() -> bool:
	return (time <= ROUTE_LEGIBLE_UNTIL and route_rubbing.is_empty()) or (time >= DOOR_LEGIBLE_FROM and door_rubbing.is_empty())


func take_rubbing() -> void:
	if not can_take_rubbing():
		return
	if time <= ROUTE_LEGIBLE_UNTIL:
		route_rubbing = route_symbol
	else:
		door_rubbing = current_door


func has_both_rubbings() -> bool:
	return not route_rubbing.is_empty() and not door_rubbing.is_empty()


func read_evidence(_value: float) -> String:
	var caption := event_names[phase] if phase >= 0 and phase < event_names.size() else ""
	if phase == 1:
		caption += "\n" + event_evidence[phase]
	var marks := PackedStringArray()
	if not route_rubbing.is_empty():
		marks.append("路线 " + route_rubbing)
	if not door_rubbing.is_empty():
		marks.append("门牌 " + door_rubbing)
	if not marks.is_empty():
		caption += "\n已拓：" + " · ".join(marks)
	return caption


func inspect_exit() -> void:
	if has_both_rubbings():
		if not verified:
			verified = true
			route_verified.emit()
		lab.set_status("拓片吻合 · %s%s，可以通行。" % [route_rubbing, door_rubbing])
	elif not route_rubbing.is_empty():
		lab.set_status("还缺门牌。看看雨停后添的那行字。")
	elif not door_rubbing.is_empty():
		lab.set_status("还缺路线。回到旧图淋雨之前看看。")
	else:
		lab.set_status("要凭拓片通行。去旧检修图拓下路线和门牌。")


func is_satisfied() -> bool:
	return verified
