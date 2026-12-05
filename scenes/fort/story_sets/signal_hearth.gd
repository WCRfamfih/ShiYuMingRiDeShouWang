@tool
extends PrimitiveMesh
## Mortared courses bed into the hill. The open rim and ember bed sit around
## the existing flame anchor, so the chain of signals keeps its sight line.

func _create_mesh_array() -> Array:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# An inset mortar core closes the broken joints against the sky.
	for i in 18:
		var a := Vector3(cos(TAU * i / 18), 0, sin(TAU * i / 18))
		var b := Vector3(cos(TAU * (i+1) / 18), 0, sin(TAU * (i+1) / 18))
		_face(surface, a * 1.12 + Vector3.DOWN * 2.35, b * 1.12 + Vector3.DOWN * 2.35,
				b * 0.69 + Vector3.UP * 0.20, a * 0.69 + Vector3.UP * 0.20, Color(0, 0, 0))
	for row in range(-2, 4):
		var height := -1.0 + row * 0.305
		var radius := 0.99 - row * 0.074
		var count := 9 if row < 2 else 8
		for i in count:
			var start := TAU * (i + 0.41 * (row % 2)) / count
			var end := start + TAU / count
			var tint := Color(fposmod(i * 0.43 + row * 0.37, 1.0), 0, 0)
			var a := Vector3(cos(start + 0.009), 0, sin(start + 0.009))
			var b := Vector3(cos(end - 0.009), 0, sin(end - 0.009))
			var y := Vector3.UP * height
			var cap := y + Vector3.UP * 0.297
			_face(surface, a * radius + y, b * radius + y, b * (radius - 0.035) + cap, a * (radius - 0.035) + cap, tint)
			_face(surface, a * (radius - 0.035) + cap, b * (radius - 0.035) + cap, b * 0.15 + cap, a * 0.15 + cap, tint)
	# The rolled lip and inner slope form one open iron bowl.
	var profile := [Vector2(0.32, 0.19), Vector2(0.60, 0.43), Vector2(0.66, 0.45),
			Vector2(0.65, 0.50), Vector2(0.58, 0.50), Vector2(0.43, 0.38), Vector2(0.0, 0.38)]
	for i in 24:
		var a := Vector3(cos(TAU * i / 24), 0, sin(TAU * i / 24))
		var b := Vector3(cos(TAU * (i + 1) / 24), 0, sin(TAU * (i + 1) / 24))
		for j in profile.size() - 1:
			var lo: Vector2 = profile[j]
			var hi: Vector2 = profile[j+1]
			var shade := Color(0.45, 1, float(j == profile.size()-2))
			_face(surface, a*lo.x + Vector3.UP*lo.y, b*lo.x + Vector3.UP*lo.y,
					b*hi.x + Vector3.UP*hi.y, a*hi.x + Vector3.UP*hi.y, shade)
	surface.index()
	return surface.commit_to_arrays()


func _face(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	var normal := (c - a).cross(b - a).normalized()
	surface.set_color(tint)
	surface.set_normal(normal)
	for point: Vector3 in [a, b, c]:
		surface.add_vertex(point)
	if not d.is_equal_approx(c):
		for point: Vector3 in [a, c, d]:
			surface.add_vertex(point)
