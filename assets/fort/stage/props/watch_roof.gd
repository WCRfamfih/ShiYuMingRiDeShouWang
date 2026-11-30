@tool
extends MeshInstance3D

var surface := SurfaceTool.new()


func _ready() -> void:
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face in range(4):
		var count := 46 if face < 2 else 22
		for lane in range(count):
			var left := -1.0 + 2.0 * lane / count
			var right := left + 2.0 / count
			for course in range(8):
				var top := maxf(0.001, course / 8.0)
				var foot := (course + 1) / 8.0
				var shade := Color.from_string("#38434a", Color.GRAY).lerp(Color("#56605f"), fposmod(lane * 0.382 + course * 0.217, 1.0) * 0.70).srgb_to_linear()
				var last_top := point(face, left, top)
				var last_foot := point(face, left, foot) + Vector3.UP * 0.017
				for profile in range(1, 7):
					var step := profile / 6.0
					var across := lerpf(left, right, step)
					var rise := maxf(0.0, sin(step * TAU)) * 0.054
					var next_top := point(face, across, top) + Vector3.UP * rise
					var next_foot := point(face, across, foot) + Vector3.UP * (rise + 0.017)
					quad(last_top, next_top, next_foot, last_foot, shade, Vector3.UP)
					var hem := 0.055 if course == 7 else 0.023
					var base := point(face, across, foot) - Vector3.UP * hem
					var prior := point(face, lerpf(left, right, (profile - 1) / 6.0), foot) - Vector3.UP * hem
					quad(last_foot, next_foot, base, prior, shade.darkened(0.18), outward(face))
					last_top = next_top
					last_foot = next_foot
		for segment in range(32):
			var first := point(face, -1.0 + segment / 16.0, 1.0)
			var second := point(face, -1.0 + (segment + 1) / 16.0, 1.0)
			quad(first, second, second - Vector3.UP * 0.12, first - Vector3.UP * 0.12, Color("#353a39").srgb_to_linear(), outward(face))
			quad(first - Vector3.UP * 0.12, second - Vector3.UP * 0.12, second - outward(face) * 0.88 - Vector3.UP * 0.16, first - outward(face) * 0.88 - Vector3.UP * 0.16, Color("#684636").srgb_to_linear(), Vector3.DOWN)
	for face in range(2):
		for edge in [-1.0, 1.0]:
			for segment in range(16):
				var first := point(face, edge, segment / 16.0)
				var second := point(face, edge, (segment + 1) / 16.0)
				beam(first, second, 0.095, Color("#576061"))
	beam(Vector3(-2.48, 1.48, 0), Vector3(2.48, 1.48, 0), 0.125, Color("#50595a"))
	for side in [-1, 1]:
		for column in [-3.05, -1.05, 1.05, 3.05]:
			beam(Vector3(column, -0.30, 1.10 * side), Vector3(column, 0.23, 1.81 * side), 0.10, Color("#813e2e"), 4)
			beam(Vector3(column - 0.26, 0.18, 1.68 * side), Vector3(column + 0.26, 0.18, 1.68 * side), 0.082, Color("#94533b"), 4)
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.roughness = 0.83
	finish.normal_enabled = true
	finish.normal_texture = preload("res://assets/materials/normals/fired_clay_normal.png")
	finish.normal_scale = 0.42
	finish.uv1_triplanar = true
	surface.set_material(finish)
	surface.index()
	mesh = surface.commit()
	surface.clear()


func outward(face: int) -> Vector3:
	return [Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT][face]


func point(face: int, across: float, slope: float) -> Vector3:
	var width := lerpf(2.43, 4.13, slope)
	var depth := 1.97 * slope
	var edge_lift := pow(absf(across), 4.0) * pow(slope, 1.6)
	var elevation := 1.48 * pow(1.0 - slope, 1.45) + 0.40 * slope + 0.38 * edge_lift
	if face < 2:
		return Vector3(across * width, elevation, depth * (1 if face == 0 else -1))
	return Vector3(width * (1 if face == 2 else -1), elevation, across * depth)


func beam(first: Vector3, second: Vector3, radius: float, tint: Color, sides := 8) -> void:
	var axis := (second - first).normalized()
	var lateral := axis.cross(Vector3.UP).normalized()
	var vertical := lateral.cross(axis)
	for side in range(sides):
		var angle := TAU * side / sides + PI / sides
		var next := angle + TAU / sides
		var offset := (cos(angle) * lateral + sin(angle) * vertical) * radius
		var other := (cos(next) * lateral + sin(next) * vertical) * radius
		quad(first + offset, second + offset, second + other, first + other, tint.srgb_to_linear(), offset + other)


func quad(first: Vector3, second: Vector3, third: Vector3, fourth: Vector3, tint: Color, direction: Vector3) -> void:
	var normal := (second - first).cross(third - first).normalized()
	var order := [first, third, second, first, fourth, third]
	if normal.dot(direction) < 0.0:
		normal = -normal
		order = [first, second, third, first, third, fourth]
	for vertex: Vector3 in order:
		surface.set_normal(normal)
		surface.set_color(tint)
		surface.add_vertex(vertex)
