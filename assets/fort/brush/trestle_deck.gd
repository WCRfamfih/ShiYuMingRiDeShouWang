@tool
extends PrimitiveMesh
const CutTimber := preload("res://scripts/beveled_box_mesh.gd")

@export var size := Vector3(2.8, 0.54, 2.1):
	set(value):
		size = value.max(Vector3(0.1, 0.05, 0.1))
		request_update()

func _create_mesh_array() -> Array:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := maxi(2, roundi(size.z / 0.235))
	var pitch := size.z / count
	var thickness := minf(size.y * 0.53, 0.145)
	var board := CutTimber.new()
	board.size = Vector3(size.x, thickness, pitch - 0.009)
	board.bevel = 0.012
	var bearer := CutTimber.new()
	bearer.size = Vector3(minf(0.24, size.x * 0.16), size.y - thickness, size.z)
	bearer.bevel = 0.016
	var peg := CylinderMesh.new()
	peg.radial_segments = 8
	peg.rings = 0
	peg.top_radius = 0.019
	peg.bottom_radius = 0.024
	peg.height = 0.006
	var top := size.y * 0.5
	var mount := size.x * 0.37
	for x in [-mount, mount]:
		CutTimber.append_part(surface, bearer, Vector3(x, -thickness * 0.5, 0.0), Color(0.44, 1, 0))
	for i in count:
		var z := pitch * (i + 0.5) - size.z * 0.5
		var tint := fposmod(i * 0.618 + 0.17, 1.0)
		CutTimber.append_part(surface, board, Vector3(0, top - thickness * 0.5, z), Color(tint, 0, 0))
		for x in [-mount, mount]:
			CutTimber.append_part(surface, peg, Vector3(x, top + 0.002, z), Color(0, 0, 1))
	surface.index()
	return surface.commit_to_arrays()
