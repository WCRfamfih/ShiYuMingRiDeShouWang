@tool
extends ConcavePolygonShape3D

## Closed boundary in level-local X/Z. The open top and bottom preserve falls and rewind.
@export var outline: PackedVector2Array:
	set(points):
		outline = points
		var triangles := PackedVector3Array()
		for i in points.size():
			var a := points[i]
			var b := points[(i + 1) % points.size()]
			var low_a := Vector3(a.x, -20.0, a.y)
			var low_b := Vector3(b.x, -20.0, b.y)
			var high_a := Vector3(a.x, 16.0, a.y)
			var high_b := Vector3(b.x, 16.0, b.y)
			triangles.append_array(PackedVector3Array([low_a, high_a, high_b, low_a, high_b, low_b]))
		backface_collision = true
		set_faces(triangles)
