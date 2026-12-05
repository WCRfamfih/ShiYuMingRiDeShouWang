@tool
extends PrimitiveMesh
## Lay curved overlapping tiles on the existing loft. The source mesh supplies
## the ridge, gable lift and eave positions of this particular building.
@export var roof_profile: ArrayMesh:
	set(value):
		roof_profile = value
		request_update()

const SEGMENTS := 6

func _create_mesh_array() -> Array:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	if not roof_profile:
		return surface.commit_to_arrays()
	var faces := roof_profile.get_faces()
	var ridge := roof_profile.get_aabb().get_center().z
	for i in range(0, faces.size() - 5, 6):
		_tile(surface, faces.slice(i, i + 6), ridge)
	surface.index()
	return surface.commit_to_arrays()


func _tile(surface: SurfaceTool, face: PackedVector3Array, ridge: float) -> void:
	var bounds := AABB(face[0], Vector3.ZERO)
	for p in face:
		bounds = bounds.expand(p)
	var center := bounds.get_center()
	# Up and down refer to the drainage direction on either pitch.
	var up := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
	var down := up.duplicate()
	for p in face:
		var side := int(p.x > center.x)
		if (p.z > center.z) == (center.z > ridge):
			down[side] = p
		else:
			up[side] = p
	var radius := minf(bounds.size.x * 0.34, 0.067)
	var tint := fposmod(sin(center.dot(Vector3(14.27, 5.39, 27.84))) * 785.3, 1.0)
	for i in SEGMENTS:
		var u := float(i) / SEGMENTS
		var v := float(i + 1) / SEGMENTS
		var a := up[0].lerp(up[1], u)
		var b := up[0].lerp(up[1], v)
		var c := down[0].lerp(down[1], u)
		var d := down[0].lerp(down[1], v)
		var lip := Vector3.UP * 0.017
		a.y += sin(PI * u) * radius
		b.y += sin(PI * v) * radius
		c.y += sin(PI * u) * radius
		d.y += sin(PI * v) * radius
		_quad(surface, a, b, c + lip, d + lip, tint, 1.0, u, v, Vector3.UP)
		_quad(surface, c + lip, d + lip, c, d, tint, 0.0, u, v,
				Vector3.BACK if center.z > ridge else Vector3.FORWARD)


func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		tint: float, face: float, u: float, v: float, outward: Vector3) -> void:
	var normal := (c - a).cross(b - a).normalized()
	var indices := [0, 1, 2, 2, 1, 3]
	if normal.dot(outward) < 0.0:
		normal = -normal
		indices = [0, 2, 1, 2, 3, 1]
	var points := [a, b, c, d]
	var uv := [Vector2(u, 0.0), Vector2(v, 0.0), Vector2(u, 1.0), Vector2(v, 1.0)]
	for id: int in indices:
		surface.set_normal(normal)
		surface.set_color(Color(tint, face, 0.0))
		surface.set_uv(uv[id])
		surface.add_vertex(points[id])
