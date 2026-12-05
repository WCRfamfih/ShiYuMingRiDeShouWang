@tool
extends RefCounted

const Paving := preload("res://scenes/fort/campaign/backgrounds/flagstone_paving.gd")
const Masonry := preload("res://scenes/fort/campaign/backgrounds/masonry_facing.gd")

var _historic: Array[Node3D] = []
var _modern: Array[Node3D] = []
var _surfaces: Array[MeshInstance3D] = []


func bind(site: Node3D) -> void:
	_historic.clear()
	_modern.clear()
	_surfaces.clear()
	for node: Node3D in site.find_children("*", "Node3D", true, false):
		if node.is_in_group(&"fort_historic_art"):
			_historic.append(node)
		elif node.is_in_group(&"fort_modern_art"):
			_modern.append(node)
		if node is MeshInstance3D and node.mesh:
			var generator = node.mesh.get_script()
			if generator == Paving or generator == Masonry or node.is_in_group(&"fort_preserved_surface"):
				_surfaces.append(node)


func apply(past: bool) -> void:
	for node in _historic:
		node.visible = past
	for node in _modern:
		node.visible = not past
	for surface in _surfaces:
		surface.set_instance_shader_parameter("site_age", 0.0 if past else 1.0)
