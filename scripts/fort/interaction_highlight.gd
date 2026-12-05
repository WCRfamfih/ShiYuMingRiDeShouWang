extends RefCounted

const OUTLINE := preload("res://assets/fort/interaction_outline.gdshader")
const BREATH := preload("res://assets/fort/interaction_breath.gdshader")
const IGNORE_GROUP := &"interaction_highlight_ignore"

var _nearby := _make_material(Color.WHITE, 2.5, 0.24)
var _timeline := _make_material(Color("#ffbf45"), 3.1, 0.12)
var _nearby_box := _box_variant(_nearby)
var _timeline_box := _box_variant(_timeline)
var _targets: Array = []
var _editing := false
var _original_overlays: Dictionary[MeshInstance3D, Material] = {}


func show_targets(targets: Array, editing := false) -> void:
	if targets == _targets and editing == _editing:
		return
	clear()
	_targets = targets.duplicate()
	_editing = editing
	for root: Node3D in targets:
		if not is_instance_valid(root):
			continue
		_apply(root)


func clear() -> void:
	for mesh in _original_overlays:
		if is_instance_valid(mesh):
			mesh.material_overlay = _original_overlays[mesh]
	_original_overlays.clear()
	_targets.clear()
	_editing = false


func _apply(node: Node3D) -> void:
	if node.is_in_group(IGNORE_GROUP):
		return
	var mesh := node as MeshInstance3D
	if mesh and mesh.mesh and not mesh.mesh is TorusMesh and not _original_overlays.has(mesh):
		_original_overlays[mesh] = mesh.material_overlay
		if mesh.mesh is BoxMesh:
			mesh.material_overlay = _timeline_box if _editing else _nearby_box
		else:
			mesh.material_overlay = _timeline if _editing else _nearby
	for child in node.get_children():
		if child is Node3D:
			_apply(child)


static func _make_material(color: Color, width: float, strength: float) -> ShaderMaterial:
	var outline := ShaderMaterial.new()
	outline.shader = OUTLINE
	outline.set_shader_parameter("highlight_color", color)
	outline.set_shader_parameter("outline_pixels", width)
	var breath := ShaderMaterial.new()
	breath.shader = BREATH
	breath.render_priority = 1
	breath.set_shader_parameter("highlight_color", color)
	breath.set_shader_parameter("breathing_strength", strength)
	outline.next_pass = breath
	return outline


static func _box_variant(material: ShaderMaterial) -> ShaderMaterial:
	var variant := material.duplicate() as ShaderMaterial
	variant.set_shader_parameter("box_mesh", true)
	return variant
