@tool
extends MeshInstance3D

## Static meshes that meet the water plane, in the background scene.
@export var shore_groups: Array[NodePath] = [NodePath(".."), NodePath("../../台地下砌石"), NodePath("../../岸边")]
@export_tool_button("刷新岸线") var refresh_shores := rebuild_shores

const BANK_STONES := preload("res://scenes/fort/campaign/backgrounds/bank_stones.tscn")
const WET_STONES := preload("res://scenes/fort/campaign/backgrounds/wet_riprap.tscn")
const SLOPED_BANK := preload("res://scenes/fort/campaign/backgrounds/sloped_bank.res")
const BANK_GROUND := preload("res://scenes/fort/campaign/backgrounds/bank_ground.tres")
const MASONRY := preload("res://scenes/fort/campaign/backgrounds/masonry.tres")
const SHORE_LIMIT := 64


func _ready() -> void:
	rebuild_shores()


func rebuild_shores() -> void:
	if not is_inside_tree() or not mesh:
		return
	var source := mesh.surface_get_material(0) as ShaderMaterial
	if not source:
		return
	var water_frame := global_transform.orthonormalized().affine_inverse()
	var water_box := water_frame * global_transform * get_aabb()
	var center_world := water_frame.affine_inverse() * water_box.get_center()
	var footprint := Vector4(center_world.x, center_world.z, water_box.size.x*.5, water_box.size.z*.5)
	var x_axis := global_basis.x.normalized()
	var surface := water_frame.affine_inverse() * Vector3(0,water_box.end.y,0)
	var datum := Vector4(x_axis.x, x_axis.z, surface.y, minf(.049,footprint.w*.013))
	var contours := PackedVector4Array()
	for path in shore_groups:
		var group := get_node_or_null(path)
		if not group:
			continue
		for node in group.get_children():
			if node == self:
				continue
			var shape := node as MeshInstance3D
			var rounded := node.scene_file_path == BANK_STONES.resource_path or node.scene_file_path == WET_STONES.resource_path
			if rounded:
				shape = node.get_node_or_null("Stones")
			elif not shape or (not shape.mesh is BoxMesh and shape.mesh != SLOPED_BANK):
				continue
			if not shape or not shape.mesh:
				continue
			var box := water_frame * shape.global_transform * shape.get_aabb()
			var surface_y := water_box.end.y
			var material := shape.get_active_material(0)
			if material == MASONRY or material == BANK_GROUND:
				shape.set_instance_shader_parameter("water_footprint", footprint)
				shape.set_instance_shader_parameter("water_datum", datum)
			if box.end.y < surface_y + 0.01 or box.position.y > surface_y + 0.035:
				continue
			if box.end.z < water_box.position.z - 1.0 or box.position.z > water_box.end.z + 1.0:
				continue
			var center := box.get_center()
			var half_size := box.size * 0.5
			# Only the submerged core of a rounded stone displaces water.
			if rounded:
				half_size *= 0.76
			contours.append(Vector4(center.x, center.z, -half_size.x if shape.mesh == SLOPED_BANK else half_size.x,
				-half_size.z if rounded else half_size.z))

	if contours.size() > SHORE_LIMIT:
		push_warning("Water shoreline exceeds the shader limit of %d footprints." % SHORE_LIMIT)
	var count := mini(contours.size(), SHORE_LIMIT)
	contours.resize(SHORE_LIMIT)
	var finish := source.duplicate() as ShaderMaterial
	finish.set_shader_parameter("shore_count", count)
	finish.set_shader_parameter("shores", contours)
	material_override = finish
