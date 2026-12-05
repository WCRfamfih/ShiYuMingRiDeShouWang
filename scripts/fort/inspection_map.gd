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
var guide_mark: Label3D


func _ready() -> void:
	super._ready()
	_place_verification()
	if not Engine.is_editor_hint():
		guide_mark = Label3D.new()
		guide_mark.text = "▼"
		guide_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		guide_mark.modulate = Color("#ffe1ac")
		guide_mark.outline_modulate = Color("#572b28")
		guide_mark.font_size = 40
		guide_mark.pixel_size = 0.007
		guide_mark.hide()
		add_child(guide_mark)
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
	host.interactions.back().prompt = verification_prompt


func bind(host: Node3D, at: Vector3, reach: float, control_visual: Node3D = null, observation: Node3D = null) -> void:
	super.bind(host, at, reach, control_visual, observation)
	host.interactions.back()["rubbing_map"] = self
	host.interactions.back().prompt = map_prompt


func map_prompt() -> String:
	if has_both_rubbings():
		return "查看已拓的图"
	return "回放旧图，拓下路线" if not door_rubbing.is_empty() else "回放旧图，拓下门牌"


func verification_prompt() -> String:
	if verified:
		return "查看已核对的路线"
	return "交验两张拓片" if has_both_rubbings() else "查看小牌的通行要求"


func point_to_next() -> void:
	if verified:
		guide_mark.hide()
		return
	guide_mark.global_position = verification_marker.global_position + Vector3.UP * 1.1 if has_both_rubbings() else to_global(preview_offset) + Vector3.UP * 0.95
	guide_mark.show()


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
	if has_both_rubbings():
		point_to_next()


func has_both_rubbings() -> bool:
	return not route_rubbing.is_empty() and not door_rubbing.is_empty()


func read_evidence(_value: float) -> String:
	var caption := event_names[phase] if phase >= 0 and phase < event_names.size() else ""
	if has_both_rubbings():
		return "两张拓片已齐，去小牌前交验。"
	if can_take_rubbing():
		return caption + ("\n沿字迹拓下路线字母。" if time <= ROUTE_LEGIBLE_UNTIL else "\n沿字迹拓下补写的门牌号。")
	if door_rubbing.is_empty() and not route_rubbing.is_empty():
		return "路线已拓　" + route_rubbing + "\n向右拨到雨后，找补写的门牌号。"
	if not door_rubbing.is_empty():
		return "门牌已拓　" + door_rubbing + "\n向左拨到雨前，找路线字母。"
	return "墨迹模糊。向左拨回雨前找路线，或向右拨到雨后找门牌。"


func inspect_exit() -> void:
	point_to_next()
	if has_both_rubbings():
		if not verified:
			verified = true
			guide_mark.hide()
			route_verified.emit()
		lab.set_status("拓片吻合 · %s%s，可以通行。" % [route_rubbing, door_rubbing])
	elif not route_rubbing.is_empty():
		lab.set_status("还缺门牌。看看雨停后添的那行字。")
	elif not door_rubbing.is_empty():
		lab.set_status("还缺路线。回到旧图淋雨之前看看。")
	else:
		lab.set_status("先去箭头下的大图板。拨动旧图的时间，拓下路线和门牌，再回来交验。")


func is_satisfied() -> bool:
	return verified
