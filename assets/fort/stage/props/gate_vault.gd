@tool
extends MeshInstance3D

var surface := SurfaceTool.new()


func _ready() -> void:
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for course in range(7):
		var rear := -1.57 + course * 0.45
		var front := rear + 0.448
		var outer := 1.46 if course in [0, 6] else 1.39
		for block in range(21):
			var first := PI * (block + 0.022) / 21.0
			var last := PI * (block + 0.978) / 21.0
			var ring := [polar(1.035, first), polar(outer, first), polar(outer, last), polar(1.035, last)]
			prism(ring, rear, front + (0.035 if block == 10 and course == 6 else 0.0))
	for side in [-1, 1]:
		for row in range(5):
			var lower := 0.298 * row
			prism(rectangle(1.035 * side, lower, 1.46 * side, lower + 0.294), -1.57, 1.58)
		for row in range(7):
			var lower := 1.475 + row * 0.285
			var upper := lower + 0.273
			var left := sqrt(maxf(0.0, 1.445 * 1.445 - pow(lower - 1.48, 2)))
			var right := sqrt(maxf(0.0, 1.445 * 1.445 - pow(upper - 1.48, 2)))
			var split := 0.51 + (row % 2) * 0.34
			var mid_low := lerpf(left, 1.70, split)
			var mid_high := maxf(right, mid_low)
			prism([Vector2(side*left, lower), Vector2(side*mid_low, lower), Vector2(side*mid_high, upper), Vector2(side*right, upper)], 1.29, 1.49)
			prism([Vector2(side*(mid_low+0.007), lower), Vector2(side*1.70, lower), Vector2(side*1.70, upper), Vector2(side*(mid_high+0.007), upper)], 1.29, 1.49)
	surface.set_material(preload("res://assets/fort/stage/surfaces/granite.tres"))
	surface.generate_tangents()
	surface.index()
	mesh = surface.commit()
	surface.clear()


func polar(radius: float, angle: float) -> Vector2:
	return Vector2(cos(angle) * radius, 1.48 + sin(angle) * radius)


func rectangle(left: float, lower: float, right: float, upper: float) -> Array:
	return [Vector2(left, lower), Vector2(right, lower), Vector2(right, upper), Vector2(left, upper)]


func prism(ring: Array, rear: float, front: float) -> void:
	var center := Vector3.ZERO
	var back: Array[Vector3] = []
	var face: Array[Vector3] = []
	for corner: Vector2 in ring:
		back.append(Vector3(corner.x, corner.y, rear))
		face.append(Vector3(corner.x, corner.y, front))
		center += Vector3(corner.x, corner.y, (front + rear) / 2.0) * 0.25
	quad(face[0], face[1], face[2], face[3], center)
	quad(back[0], back[1], back[2], back[3], center)
	for edge in range(4):
		var next := (edge+1) % 4
		quad(face[edge], face[next], back[next], back[edge], center)


func quad(first: Vector3, second: Vector3, third: Vector3, fourth: Vector3, center: Vector3) -> void:
	var normal := (second-first).cross(third-first).normalized()
	var order := [first, third, second, first, fourth, third]
	if normal.dot(first-center) < 0:
		normal = -normal
		order = [first, second, third, first, third, fourth]
	for vertex: Vector3 in order:
		surface.set_normal(normal)
		surface.set_color(Color.from_hsv(0, 0, 0.45 + 0.55 * fposmod(center.dot(Vector3(31.5, 47.3, 53.1)), 1.0)))
		surface.set_uv(Vector2(vertex.x, vertex.y) if absf(normal.z) > 0.5 else Vector2(vertex.z, vertex.x + vertex.y))
		surface.add_vertex(vertex)
