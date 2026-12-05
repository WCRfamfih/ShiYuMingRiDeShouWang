@tool
extends PrimitiveMesh

func _create_mesh_array() -> Array:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Radius, height. Turn the foot, gently expanding body, rolled lip and
	# inner wall out of a continuous profile, then close with a bed of soil.
	var profile := [Vector2(0.150, 0.008), Vector2(0.174, 0.012), Vector2(0.180, 0.044),
		Vector2(0.170, 0.058), Vector2(0.196, 0.115), Vector2(0.232, 0.272),
		Vector2(0.231, 0.319), Vector2(0.244, 0.323), Vector2(0.255, 0.340),
		Vector2(0.253, 0.363), Vector2(0.242, 0.376), Vector2(0.220, 0.376),
		Vector2(0.210, 0.360), Vector2(0.205, 0.313), Vector2(0.0, 0.319)]
	for i in 32:
		var a := Vector3(cos(TAU*i/32.0), 0, sin(TAU*i/32.0))
		var b := Vector3(cos(TAU*(i+1)/32.0), 0, sin(TAU*(i+1)/32.0))
		for j in profile.size()-1:
			var lo: Vector2 = profile[j]
			var hi: Vector2 = profile[j+1]
			var points := [a*lo.x + Vector3.UP*lo.y, b*lo.x + Vector3.UP*lo.y,
				b*hi.x + Vector3.UP*hi.y, a*hi.x + Vector3.UP*hi.y]
			var normal: Vector3 = (points[2] - points[0]).cross(points[1] - points[0]).normalized()
			var indices := [0, 1, 2] if hi.x == 0.0 else [0, 1, 2, 0, 2, 3]
			surface.set_normal(normal)
			surface.set_color(Color(float(j >= 6 and j <= 11), float(j == 13), 0))
			for k: int in indices: surface.add_vertex(points[k])
	surface.index()
	return surface.commit_to_arrays()
