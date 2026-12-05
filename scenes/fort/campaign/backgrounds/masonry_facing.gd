@tool
extends PrimitiveMesh
## Dressed stones around a rectangular pier. All dimensions are in local metres.
@export var size := Vector3(4.0, 2.0, 3.0):
	set(value):
		size = value.max(Vector3(0.18, 0.12, 0.18))
		request_update()

@export var below_paving := false:
	set(value):
		below_paving = value
		request_update()

@export var pattern_seed := 1:
	set(value):
		pattern_seed = value
		request_update()


func _create_mesh_array() -> Array:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = pattern_seed
	var half := size * 0.5
	# Leave the projecting ends of the pavement visible above the facing.
	var top := half.y - (0.108 if below_paving else 0.0)
	var bottom := -half.y
	var rows := maxi(1, roundi((top - bottom) / 0.38))
	var rise := (top - bottom) / rows
	var bed := Vector2(half.x, half.z) + Vector2.ONE * rng.randf_range(0.001, 0.002)
	var mortar := Color(0.23, 0, 0.4, 1)
	for side in 4:
		var outward := _face_axis(side)
		var along := Vector3.UP.cross(outward)
		var center := outward * (bed.x if side < 2 else bed.y)
		var end := along * (bed.y if side < 2 else bed.x)
		_quad(surface, center-end+Vector3.UP*bottom, center-end+Vector3.UP*top,
				center+end+Vector3.UP*top, center+end+Vector3.UP*bottom, mortar)
	if not below_paving:
		for sign_y in [-1.0, 1.0]:
			var y: float = sign_y * half.y
			var x: float = sign_y * bed.x
			_quad(surface, Vector3(-x,y,-bed.y), Vector3(x,y,-bed.y),
					Vector3(x,y,bed.y), Vector3(-x,y,bed.y), Color(0.5, 1, 0.4, 1))
	for row in rows:
		# Alternate which pair of walls bonds through the corners. Each end
		# stone carries the same grain, tint and bevel around its return.
		for side in 4:
			var across := half.z if side < 2 else half.x
			var depth := half.x if side < 2 else half.z
			var through := (side < 2) == (row % 2 == 0)
			var limit := across + 0.022 if through else across - 0.16
			var start := -limit
			var outward := _face_axis(side)
			var along := Vector3.UP.cross(outward)
			while start < limit - 0.0001:
				var length := rng.randf_range(0.76, 1.18)
				if is_equal_approx(start, -limit) and (row + side) % 2 == 1:
					length *= 0.62
				var stop := minf(start + length, limit)
				if limit - stop < 0.30:
					stop = limit
				var lo := bottom + row * rise + 0.008
				var hi := bottom + (row + 1) * rise - rng.randf_range(0.005, 0.012)
				var reach := rng.randf_range(0.019, 0.038)
				var tint := Color(rng.randf_range(0.18, 0.87), 1, rng.randf(), 1)
				_block(surface, rng, along, outward, depth + reach, start + 0.006,
						stop - 0.006, lo, hi, tint, through and is_equal_approx(start,-limit),
						through and is_equal_approx(stop,limit), depth - 0.16)
				start = stop
	surface.index()
	return surface.commit_to_arrays()


func _face_axis(side: int) -> Vector3:
	return [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD][side]


func _block(surface: SurfaceTool, rng: RandomNumberGenerator, along: Vector3, outward: Vector3,
		depth: float, left: float, right: float, low: float, high: float, tint: Color,
		start_return: bool, end_return: bool, rear: float) -> void:
	# Front perimeter in horizontal/vertical coordinates, starting at lower left.
	var cut := minf(rng.randf_range(0.023, 0.047), (high - low) * 0.15)
	var points := PackedVector2Array([
		Vector2(left, low + cut), Vector2(left, high - cut * 0.72),
		Vector2(left + cut * 0.92, high), Vector2(right - cut * 1.32, high),
		Vector2(right, high - cut), Vector2(right, low + cut * 0.77),
		Vector2(right - cut * 0.85, low), Vector2(left + cut, low)])
	var center := Vector2((left + right) * 0.5, (low + high) * 0.5)
	var rim := PackedVector3Array()
	var face := PackedVector3Array()
	for point in points:
		var inner := point + Vector2(signf(center.x - point.x), signf(center.y - point.y)) * rng.randf_range(0.009, 0.024)
		rim.append(along * point.x + Vector3.UP * point.y + outward * (depth - 0.010))
		face.append(along * inner.x + Vector3.UP * inner.y + outward * (depth + rng.randf_range(-0.005, 0.004)))
	var middle := along * center.x + Vector3.UP * center.y + outward * (depth + 0.003)
	for i in points.size():
		var j := (i + 1) % points.size()
		_triangle(surface, middle, face[i], face[j], tint)
		_quad(surface, face[j], face[i], rim[i], rim[j], tint)
		# The stone extends back into its mortar bed. Only end blocks expose
		# their entire return. Elsewhere the narrow joints only reveal the lip.
		var reveal := 0.20 if (start_return and i in [7,0,1]) or (end_return and i in [3,4,5]) else 0.045
		var inset := outward * minf(reveal, depth - 0.010 - rear)
		_quad(surface, rim[j], rim[i], rim[i] - inset, rim[j] - inset, tint)


func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	_triangle(surface, a, b, c, tint)
	_triangle(surface, a, c, d, tint)


func _triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	var normal := (c - a).cross(b - a).normalized()
	for p: Vector3 in [a,b,c]:
		surface.set_color(tint)
		surface.set_normal(normal)
		surface.add_vertex(p)
