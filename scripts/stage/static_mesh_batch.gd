@tool
extends Node3D
## Opt-in for rigid, unanimated parts of a single architectural prop.
## Keep batches local to the prop so rooms, eras and camera culling stay independent.

func _ready() -> void:
	if not Engine.is_editor_hint():
		batch_children(self)


static func batch_children(parent: Node3D) -> void:
	var groups := {}
	for part in parent.get_children():
		if not part is MeshInstance3D or not part.visible or not part.mesh:
			continue
		if part.get_script() or part.get_child_count() or part.mesh.get_surface_count() != 1:
			continue
		var material: Material = part.get_active_material(0)
		var key := [part.mesh, material, part.cast_shadow, part.layers]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(part)
	for key: Array in groups:
		var parts: Array = groups[key]
		if parts.size() < 4:
			continue
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = key[0]
		instances.instance_count = parts.size()
		for i in parts.size():
			var part: MeshInstance3D = parts[i]
			instances.set_instance_transform(i, part.transform)
			part.hide()
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = instances
		batch.material_override = key[1]
		batch.cast_shadow = key[2]
		batch.layers = key[3]
		parent.add_child(batch)
