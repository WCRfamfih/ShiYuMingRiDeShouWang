@tool
extends PrimitiveMesh
const DressedBox := preload("res://scripts/beveled_box_mesh.gd")

@export var size := Vector3(3.6, 0.77, 0.22):
	set(value):
		size = value.max(Vector3(0.08, 0.15, 0.08))
		request_update()

func _create_mesh_array() -> Array:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var along_x := size.x >= size.z
	var length := maxf(size.x, size.z)
	var width := minf(size.x, size.z)
	var cap_height := minf(0.105, size.y * 0.16)
	var plinth := minf(0.145, size.y * 0.24)
	var top := size.y * 0.5
	var body := DressedBox.new()
	body.size = size - Vector3(0, cap_height + plinth, 0)
	body.bevel = 0.012
	DressedBox.append_part(surface, body, Vector3.UP * (plinth - cap_height) * 0.5, Color(0.5, 1, 0))
	# Offset the joint rhythm of the granite toe and overhanging coping.
	for course in 2:
		var cap := course == 1
		var count := maxi(1, ceili(length / (0.78 if cap else 0.94)))
		var spacing := length / count
		var block := DressedBox.new()
		var height := cap_height if cap else plinth
		var w := width + (0.032 if cap else 0.019)
		block.size = Vector3(spacing - 0.005, height, w) if along_x else Vector3(w, height, spacing - 0.005)
		block.bevel = 0.012 if cap else 0.008
		for i in count:
			var offset := (Vector3.RIGHT if along_x else Vector3.BACK) * ((i + 0.5) * spacing - length * 0.5)
			offset.y = top - height * 0.5 if cap else -top + height * 0.5
			var shade := fposmod(i * 0.386 + course * 0.31, 1.0)
			DressedBox.append_part(surface, block, offset, Color(shade, 0, float(course)))
	surface.index()
	return surface.commit_to_arrays()
