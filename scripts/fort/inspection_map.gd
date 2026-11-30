@tool
extends "res://scripts/fort/timeline_object.gd"

@export var route_symbol := "B"
@export var current_door := "07"
@export var first_record: Label3D
@export var final_record: Label3D
@export_multiline var question := "先从早期图上找路线字母，再找修订时补写的门牌。把字母和门牌连起来输入。"
@export var verification_offset := Vector3(2.4, 0.0, 1.25):
	set(value):
		verification_offset = value
		_place_verification()
@export var verification_marker: Marker3D

var verified := false


func _ready() -> void:
	super._ready()
	_place_verification()
	if first_record:
		first_record.text = "沿石埠走 / 线路 " + route_symbol
	if final_record:
		final_record.text = "补记门牌 / " + current_door


func _place_verification() -> void:
	if is_instance_valid(verification_marker):
		verification_marker.position = verification_offset


func register(host: Node3D) -> void:
	super.register(host)
	host.add_action("核对路线与门牌", to_global(verification_offset), inspect_exit, 1.45)


func read_evidence(value: float) -> String:
	if phase == 0:
		return "雨前巡检图    沿石埠走 · 线路 " + route_symbol
	if phase == 2:
		return "雨后补记    当前门牌 " + current_door
	return super.read_evidence(value)


func inspect_exit() -> void:
	if verified:
		lab.set_status("路线已核对，可以前往出口。")
	else:
		lab.ask_code("核对通行路线", question, route_symbol + current_door, _confirm_route)


func _confirm_route() -> void:
	verified = true
	lab.set_status("路线已核对 · " + route_symbol + current_door)


func is_satisfied() -> bool:
	return verified
