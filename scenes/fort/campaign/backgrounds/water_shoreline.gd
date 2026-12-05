@tool
extends MeshInstance3D

## Static meshes that meet the water plane, in the background scene.
@export var shore_groups: Array[NodePath] = [NodePath(".."), NodePath("../../台地下砌石"), NodePath("../../岸边")]
## Boats moored on this water mesh, with no connection to neighboring levels.
@export var moored_boats: Array[NodePath] = []
@export_tool_button("刷新岸线") var refresh_shores := rebuild_shores

const BANK_STONES := preload("res://scenes/fort/campaign/backgrounds/bank_stones.tscn")
const WET_STONES := preload("res://scenes/fort/campaign/backgrounds/wet_riprap.tscn")
const SLOPED_BANK := preload("res://scenes/fort/campaign/backgrounds/sloped_bank.res")
const BANK_GROUND := preload("res://scenes/fort/campaign/backgrounds/bank_ground.tres")
const MASONRY := preload("res://scenes/fort/campaign/backgrounds/masonry.tres")
const MASONRY_FACING := preload("res://scenes/fort/campaign/backgrounds/masonry_facing.tres")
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

			if not shape or not shape.mesh:
				continue
			var material := shape.get_active_material(0)
			if not (rounded or shape.mesh is BoxMesh or shape.mesh == SLOPED_BANK or material == MASONRY_FACING):
				continue
			var box := water_frame * shape.global_transform * shape.get_aabb()
			var surface_y := water_box.end.y
			if material == MASONRY or material == BANK_GROUND or material == MASONRY_FACING:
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
	contours.resize(count)
	var sorted: Array[Vector4] = []
	sorted.assign(contours)
	sorted.sort_custom(func(a: Vector4, b: Vector4) -> bool: return a.x < b.x)
	contours = PackedVector4Array(sorted)
	var bounds := PackedVector4Array()
	for first in range(0, count, 8):
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for i in range(first, mini(first + 8, count)):
			var c := contours[i]
			var center := Vector2(c.x, c.y)
			var half := Vector2(absf(c.z), absf(c.w))
			# The shader measures elliptical distance in units of the shorter axis.
			var wash := half / maxf(half[half.min_axis_index()], 0.0001) if c.w < 0.0 else Vector2.ONE
			var reach := half + 1.56 * wash
			lo = lo.min(center - reach)
			hi = hi.max(center + reach)
		bounds.append(Vector4(lo.x, lo.y, hi.x, hi.y))
	var group_count := bounds.size()
	bounds.resize(8)
	contours.resize(SHORE_LIMIT)
	var finish := source.duplicate() as ShaderMaterial
	finish.set_shader_parameter("shore_count", count)
	finish.set_shader_parameter("shores", contours)
	finish.set_shader_parameter("shore_bounds", bounds)
	finish.set_shader_parameter("shore_group_count", group_count)
	_bind_boats(finish, datum)
	material_override = finish


func _bind_boats(water: ShaderMaterial, datum: Vector4) -> void:
	var frames := PackedVector4Array()
	var levels := PackedVector2Array()
	for path in moored_boats:
		var boat := get_node_or_null(path) as Node3D
		if not boat:
			continue
		# The authored origin is the waterline. All parts share the same model space.
		var axis := boat.global_basis.x.normalized()
		frames.append(Vector4(boat.global_position.x, boat.global_position.z, axis.x, axis.z))
		levels.append(Vector2(boat.global_position.y, boat.global_basis.x.length()))
		for part in boat.get_children():
			if part is MeshInstance3D:
				part.set_instance_shader_parameter("boat_wave_amplitude", datum.w)
	if frames.size() > 2:
		push_warning("The water shader supports two moored hulls per water mesh.")
	water.set_shader_parameter("boat_count", mini(frames.size(), 2))
	if frames.is_empty():
		return
	frames.resize(2)
	levels.resize(2)
	water.set_shader_parameter("boat_frames", frames)
	water.set_shader_parameter("boat_levels", levels)
