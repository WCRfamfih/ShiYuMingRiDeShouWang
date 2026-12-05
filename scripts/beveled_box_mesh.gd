@tool
extends PrimitiveMesh
## A flat-shaded chamfer around every edge. Colliders use the original box dimensions.

@export var size := Vector3.ONE:
	set(value):
		size = value
		request_update()

@export_range(0.001, 0.25, 0.001, "suffix:m") var bevel := 0.055:
	set(value):
		bevel = value
		request_update()


func _create_mesh_array() -> Array:
	var half_size := size * 0.5
	var inset := half_size - Vector3.ONE * minf(bevel, minf(half_size.x, minf(half_size.y, half_size.z)) * 0.49)
	var points := PackedVector3Array()
	for x in [-1, 1]:
		for y in [-1, 1]:
			for z in [-1, 1]:
				var signs := Vector3(x, y, z)
				for axis in 3:
					var point := inset
					point[axis] = half_size[axis]
					points.append(point * signs)

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in [-1, 0, 1]:
		for y in [-1, 0, 1]:
			for z in [-1, 0, 1]:
				var direction := Vector3(x, y, z)
				if direction != Vector3.ZERO:
					_add_face(surface, points, direction.normalized())
	surface.generate_tangents()
	return surface.commit_to_arrays()


func _add_face(surface: SurfaceTool, points: PackedVector3Array, normal: Vector3) -> void:
	var farthest := -INF
	for point in points:
		farthest = maxf(farthest, point.dot(normal))

	var face: Array[Vector3] = []
	var center := Vector3.ZERO
	for point in points:
		if is_equal_approx(point.dot(normal), farthest):
			face.append(point)
			center += point
	center /= face.size()

	var tangent := (face[0] - center).normalized()
	var bitangent := normal.cross(tangent)
	face.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return atan2((a - center).dot(bitangent), (a - center).dot(tangent)) < atan2((b - center).dot(bitangent), (b - center).dot(tangent))
	)

	# Keep one UV frame per planar face, in local metres, including chamfers.
	var reference := Vector3.FORWARD if absf(normal.y) > 0.9 else Vector3.UP
	var uv_right := reference.cross(normal).normalized()
	var uv_down := uv_right.cross(normal)
	for index in range(1, face.size() - 1):
		for corner in [face[0], face[index + 1], face[index]]:
			surface.set_uv(Vector2(corner.dot(uv_right), corner.dot(uv_down)))
			surface.set_normal(normal)
			surface.add_vertex(corner)


## Append a fitted component with a per-piece pigment/matter mask.
static func append_part(surface: SurfaceTool, part: PrimitiveMesh, offset: Vector3, tint: Color) -> void:
	var data := part.surface_get_arrays(0)
	var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array
	if data[Mesh.ARRAY_INDEX] != null:
		indices = data[Mesh.ARRAY_INDEX]
	var count := points.size() if indices.is_empty() else indices.size()
	for i in count:
		var k := i if indices.is_empty() else indices[i]
		surface.set_normal(normals[k])
		surface.set_color(tint)
		surface.add_vertex(points[k] + offset)
