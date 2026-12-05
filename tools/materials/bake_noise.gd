extends SceneTree
## Run from the project with Godot --headless --script res://tools/materials/bake_noise.gd.

const PALETTE := preload("res://tools/materials/noise_palette.tres")
const OUTPUT := "res://assets/materials/baked/"

func _initialize() -> void:
	_bake.call_deferred()


func _bake() -> void:
	for key in PALETTE.get_meta_list():
		var recipe := PALETTE.get_meta(key) as NoiseTexture2D
		if not recipe:
			continue
		while recipe.get_image() == null:
			await process_frame
		var texture := ImageTexture.create_from_image(recipe.get_image())
		var path := OUTPUT + String(key) + ".res"
		var error := ResourceSaver.save(texture, path, ResourceSaver.FLAG_COMPRESS)
		if error != OK:
			push_error("Could not bake %s: %s" % [path, error_string(error)])
			quit(1)
			return
	quit()
