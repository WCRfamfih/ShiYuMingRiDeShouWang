@tool
extends PrimitiveMesh
## A single render mesh for a platform. Heights are measured from its walking plane.

@export var footprint := Vector2(4.0, 3.0):
	set(value):
		footprint = value.max(Vector2(0.20, 0.20))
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
	var half := footprint * 0.5
	# A thin mortar bed occludes the original flat top only inside the new joints.
	_quad(surface, Vector3(-half.x, 0.001, -half.y), Vector3(half.x, 0.001, -half.y),
			Vector3(half.x, 0.001, half.y), Vector3(-half.x, 0.001, half.y), Color.BLACK, Vector2.ZERO)
	var rows := maxi(1, roundi(footprint.y / 0.51))
	var front := -half.y
	for row in rows:
		var back := half.y if row == rows - 1 else -half.y + footprint.y * (row + 1.0) / rows + rng.randf_range(-0.037, 0.037)
		var left := -half.x
		var first := true
		while left < half.x:
			var length := rng.randf_range(0.82, 1.20)
			if first and row % 2 == 1:
				length *= 0.53
			var right := minf(left + length, half.x)
			if half.x - right < 0.29:
				right = half.x
			_slab(surface, rng, Vector2(left, front), Vector2(right, back))
			left = right
			first = false
		front = back
	surface.index()
	return surface.commit_to_arrays()


func _slab(surface: SurfaceTool, rng: RandomNumberGenerator, lo: Vector2, hi: Vector2) -> void:
	var half := footprint * 0.5
	var seam := rng.randf_range(0.007, 0.012)
	# The perimeter overhangs the supporting wall by a few millimetres so
	# the dressed ends of the stones are visible below the walking surface.
	var a := lo + Vector2.ONE * seam
	var b := hi - Vector2.ONE * seam
	if is_equal_approx(lo.x, -half.x): a.x = lo.x - 0.006
	if is_equal_approx(lo.y, -half.y): a.y = lo.y - 0.006
	if is_equal_approx(hi.x, half.x): b.x = hi.x + 0.006
	if is_equal_approx(hi.y, half.y): b.y = hi.y + 0.006
	var clips := PackedFloat32Array()
	for i in 8:
		clips.append(rng.randf_range(0.012, 0.052))
	var corners := PackedVector2Array([
		Vector2(a.x + clips[0], a.y), Vector2(b.x - clips[1], a.y),
		Vector2(b.x, a.y + clips[2]), Vector2(b.x, b.y - clips[3]),
		Vector2(b.x - clips[4], b.y), Vector2(a.x + clips[5], b.y),
		Vector2(a.x, b.y - clips[6]), Vector2(a.x, a.y + clips[7])])
	var rim := PackedVector2Array()
	for i in corners.size():
		var start := corners[i]
		var end := corners[(i + 1) % corners.size()]
		rim.append(start)
		if start.distance_to(end) > 0.32 and rng.randf() < 0.64:
			var axis := (end - start).normalized()
			var chip := Vector2(-axis.y, axis.x) * rng.randf_range(0.004, 0.013)
			rim.append(start.lerp(end, rng.randf_range(0.32, 0.69)) + chip)
	var top := PackedVector3Array()
	var shoulder := PackedVector3Array()
	var foot := PackedVector3Array()
	var center := (a + b) * 0.5
	var lift := rng.randf_range(0.015, 0.020)
	var tilt := Vector2(rng.randf_range(-0.005, 0.005), rng.randf_range(-0.006, 0.006))
	var bed := rng.randf_range(-0.123, -0.104)
	var tint := Color(rng.randf_range(0.21, 0.89), 1.0, rng.randf(), 1.0)
	var sample_offset := Vector2(rng.randf(), rng.randf())
	for i in rim.size():
		var p := rim[i]
		var incoming := (p - rim[(i + rim.size() - 1) % rim.size()]).normalized()
		var outgoing := (rim[(i + 1) % rim.size()] - p).normalized()
		var inset := Vector2(-incoming.y - outgoing.y, incoming.x + outgoing.x).normalized()
		var edge := p + inset * rng.randf_range(0.025, 0.052)
		var height := lift + tilt.dot(edge - center)
		top.append(Vector3(edge.x, height, edge.y))
		shoulder.append(Vector3(p.x, rng.randf_range(0.003, 0.006), p.y))
		foot.append(Vector3(p.x, bed, p.y))
	var mid := Vector3(center.x, lift, center.y)
	for i in rim.size():
		var next := (i + 1) % rim.size()
		_triangle(surface, mid, top[i], top[next], tint, sample_offset)
		_quad(surface, top[next], top[i], shoulder[i], shoulder[next], tint, sample_offset)
		_quad(surface, shoulder[next], shoulder[i], foot[i], foot[next], tint, sample_offset)


func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color, offset: Vector2) -> void:
	_triangle(surface, a, b, c, tint, offset)
	_triangle(surface, a, c, d, tint, offset)


func _triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color, offset: Vector2) -> void:
	var normal := (c - a).cross(b - a).normalized()
	for p: Vector3 in [a, b, c]:
		surface.set_color(tint)
		surface.set_normal(normal)
		var uv := Vector2(p.x, p.z)
		if absf(normal.y) < 0.45:
			uv = Vector2(p.z if absf(normal.x) > absf(normal.z) else p.x, -p.y)
		surface.set_uv(uv * 0.88 + offset)
		surface.add_vertex(p)
