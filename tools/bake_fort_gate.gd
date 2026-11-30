extends SceneTree

const PROPS := "res://assets/fort/stage/props/"


func _initialize() -> void:
	for part in ["watch_roof", "gate_vault"]:
		var generator: MeshInstance3D = load(PROPS + part + ".gd").new()
		generator.call("_ready")
		var result := ResourceSaver.save(generator.mesh, PROPS + part + ".res", ResourceSaver.FLAG_COMPRESS)
		generator.free()
		if result != OK:
			push_error("Could not bake " + part + ": " + error_string(result))
			quit(1)
			return
	quit()
