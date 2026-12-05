@tool
extends Node3D
## Copies only the static scenery around the adjoining level's socket. The source
## path deliberately stays a string so adjacent PackedScenes never preload each other.
@export_file("*.tscn") var source_level: String
@export_enum("Approach", "Departure") var source_end := 0

const StaticBatch := preload("res://scripts/stage/static_mesh_batch.gd")
const VIEW_DEPTH := 7.5

func _ready() -> void:
	if source_level.is_empty():
		return
	var scene := load(source_level) as PackedScene
	if scene == null:
		return
	var state := scene.get_state()
	var socket := NodePath("./Connections/" + ("Approach" if source_end == 0 else "Departure"))
	var index := _index_at(state, socket)
	if index < 0:
		push_error("Missing junction socket %s in %s" % [socket, source_level])
		return
	var frame := _pose(_properties(state, index)).affine_inverse()
	_copy_strip(state, frame, false)
	var background := _index_at(state, NodePath("./Background"))
	if background >= 0:
		_copy_strip(state.get_node_instance(background).get_state(), frame, true)


func _copy_strip(state: SceneState, frame: Transform3D, background: bool) -> void:
	var poses := {NodePath("."): Transform3D.IDENTITY}
	for i in range(1, state.get_node_count()):
		var path := state.get_node_path(i)
		var parent := state.get_node_path(i, true)
		var branch := path.get_name(1)
		if background:
			var potted_tree := state.get_node_name(i).begins_with("盆景枝叶") and branch == &"岸边"
			if branch != &"台地下砌石" and branch != &"石板铺装" and not potted_tree:
				continue
		elif branch != &"Terrain" and branch != &"Dressing":
			continue
		var props := _properties(state, i)
		var pose: Transform3D = poses.get(parent, Transform3D.IDENTITY) * _pose(props)
		poses[path] = pose
		var local_pose := frame * pose
		if absf(local_pose.origin.x) > VIEW_DEPTH or absf(local_pose.origin.z) > 5.5:
			continue
		var kind := state.get_node_type(i)
		var art: Node3D
		if kind == &"MeshInstance3D":
			art = MeshInstance3D.new()
		elif kind == &"Decal":
			art = Decal.new()
		elif state.get_node_instance(i):
			# Furnishings may contain static bodies in the playable room.
			# Only mesh leaves enter the vista, so no physics or logic runs here.
			var prop := state.get_node_instance(i).instantiate() as Node3D
			var furniture := Node3D.new()
			furniture.transform = local_pose
			add_child(furniture)
			_copy_prop_meshes(prop, Transform3D.IDENTITY, furniture)
			StaticBatch.batch_children(furniture)
			prop.free()
			continue
		else:
			continue
		for key in props:
			if key not in [&"script", &"position", &"rotation", &"rotation_degrees", &"scale", &"transform"]:
				art.set(key, props[key])
		art.name = state.get_node_name(i)
		art.transform = local_pose
		add_child(art, true)


func _copy_prop_meshes(node: Node3D, parent_pose: Transform3D, furniture: Node3D) -> void:
	if not node.visible:
		return
	var pose := parent_pose * node.transform
	if node is MeshInstance3D and node.mesh:
		var copy := MeshInstance3D.new()
		copy.mesh = node.mesh
		copy.material_override = node.material_override
		copy.cast_shadow = node.cast_shadow
		for surface in node.get_surface_override_material_count():
			copy.set_surface_override_material(surface, node.get_surface_override_material(surface))
		copy.transform = pose
		furniture.add_child(copy)
	for child in node.get_children():
		if child is Node3D:
			_copy_prop_meshes(child, pose, furniture)


func _index_at(state: SceneState, path: NodePath) -> int:
	for i in state.get_node_count():
		if state.get_node_path(i) == path:
			return i
	return -1


func _properties(state: SceneState, index: int) -> Dictionary:
	var result := {}
	for j in state.get_node_property_count(index):
		result[state.get_node_property_name(index, j)] = state.get_node_property_value(index, j)
	return result


func _pose(props: Dictionary) -> Transform3D:
	if props.has(&"transform"):
		return props.transform
	var angles: Vector3 = props.get(&"rotation_degrees", Vector3.ZERO)
	var basis := Basis.from_euler(props.get(&"rotation", angles * PI / 180.0))
	return Transform3D(basis.scaled_local(props.get(&"scale", Vector3.ONE)), props.get(&"position", Vector3.ZERO))
