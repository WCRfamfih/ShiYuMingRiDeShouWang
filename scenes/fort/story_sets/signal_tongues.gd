@tool
extends PrimitiveMesh

func _create_mesh_array() -> Array:
	var lobe := SphereMesh.new()
	lobe.radius = 0.36
	lobe.height = 1.0
	lobe.radial_segments = 18
	lobe.rings = 8
	var data := lobe.surface_get_arrays(0)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var scales := [Vector3(1, 1.15, 0.90), Vector3(0.55, 0.72, 0.54), Vector3(0.40, 0.58, 0.52)]
	var offsets := [Vector3.ZERO, Vector3(0.22, -0.20, 0.04), Vector3(-0.16, -0.26, 0.09)]
	for i in scales.size():
		for index: int in data[Mesh.ARRAY_INDEX]:
			var point: Vector3 = data[Mesh.ARRAY_VERTEX][index]
			var height := clampf(point.y + 0.5, 0.0, 1.0)
			var taper := lerpf(1.0, 0.18, smoothstep(0.24, 0.96, height))
			point.x *= taper
			point.z *= taper
			surface.set_uv(data[Mesh.ARRAY_TEX_UV][index])
			surface.set_color(Color(i / 2.0, height, 0))
			surface.set_normal(data[Mesh.ARRAY_NORMAL][index])
			surface.add_vertex(point * Vector3(scales[i]) + Vector3(offsets[i]))
	surface.index()
	return surface.commit_to_arrays()
