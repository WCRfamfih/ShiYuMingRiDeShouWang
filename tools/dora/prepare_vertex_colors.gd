extends SceneTree

# Normalize linear vertex colors in the staged meshes. Forward+/Mobile honor
# vertex_color_is_srgb, while Compatibility always interprets vertex paint as sRGB.
# Re-encode RGB and mark it sRGB so the same mesh reads correctly in both paths.
func _initialize() -> void:
	if not FileAccess.file_exists("res://scripts/stage/dora_frame_rig.gd"):
		printerr("Run the color conversion in the staging project with baked characters.")
		quit(1)
		return
	var encoded := PackedByteArray()
	encoded.resize(256)
	for i in 256:
		encoded[i] = roundi(Color(i / 255.0, 0, 0).linear_to_srgb().r * 255.0)
	var total := 0
	var paths: Array[String] = []
	_mesh_files("res://assets/fort", paths)
	_mesh_files("res://scenes/fort", paths)
	for path in paths:
		var mesh := load(path) as ArrayMesh
		if mesh == null:
			continue
		var edited := false
		var surfaces: Array = mesh.get("_surfaces")
		for surface: Dictionary in surfaces:
			var material := surface.get("material") as StandardMaterial3D
			if material == null or not material.vertex_color_use_as_albedo or material.vertex_color_is_srgb:
				continue
			var format := int(surface.format)
			if not (format & Mesh.ARRAY_FORMAT_COLOR):
				continue
			var count := int(surface.vertex_count)
			var stride := RenderingServer.mesh_surface_get_format_attribute_stride(format, count)
			var offset := RenderingServer.mesh_surface_get_format_offset(format, count, Mesh.ARRAY_COLOR)
			var packed: PackedByteArray = surface.attribute_data
			for i in count:
				var index := offset + i * stride
				packed[index] = encoded[packed[index]]
				packed[index + 1] = encoded[packed[index + 1]]
				packed[index + 2] = encoded[packed[index + 2]]
			var color_material := material.duplicate() as StandardMaterial3D
			color_material.vertex_color_is_srgb = true
			surface.material = color_material
			surface.attribute_data = packed
			edited = true
			total += 1
		if edited:
			mesh.clear_surfaces()
			mesh.set("_surfaces", surfaces)
			if ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS) != OK:
				printerr("Cannot save ", path)
				quit(1)
				return
	print("Normalized vertex paint on ", total, " mesh surfaces.")
	quit()

func _mesh_files(folder: String, out: Array[String]) -> void:
	for subdir in DirAccess.get_directories_at(folder):
		_mesh_files(folder.path_join(subdir), out)
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".res"):
			out.append(folder.path_join(file))
