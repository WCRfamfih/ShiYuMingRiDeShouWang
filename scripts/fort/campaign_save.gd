extends RefCounted

const FOLDER := "user://campaign_saves"
const MENU := "res://scenes/main_menu.tscn"
const VERSION := 1


static func new_run() -> Dictionary:
	return {"id": "%d-%d" % [int(Time.get_unix_time_from_system()), Time.get_ticks_usec()]}


static func list_runs() -> Array[Dictionary]:
	var saves: Array[Dictionary] = []
	if not DirAccess.dir_exists_absolute(FOLDER):
		return saves
	for filename in DirAccess.get_files_at(FOLDER):
		if not filename.ends_with(".cfg"):
			continue
		var file := ConfigFile.new()
		if file.load(FOLDER.path_join(filename)) != OK or file.get_value("campaign", "version", 0) != VERSION:
			continue
		var state = file.get_value("campaign", "checkpoint", {})
		if state is Dictionary and _valid_checkpoint(state, filename.get_basename()):
			saves.append(state)
	saves.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.updated > b.updated)
	return saves


static func write(state: Dictionary) -> Error:
	var result := DirAccess.make_dir_recursive_absolute(FOLDER)
	if result != OK:
		return result
	var path := FOLDER.path_join(state.id + ".cfg")
	var temporary := path + ".tmp"
	var file := ConfigFile.new()
	file.set_value("campaign", "version", VERSION)
	file.set_value("campaign", "checkpoint", state)
	result = file.save(temporary)
	if result != OK:
		return result
	return DirAccess.rename_absolute(temporary, path)


static func _valid_checkpoint(state: Dictionary, filename: String) -> bool:
	return state.get("id") == filename \
		and state.get("kind") in ["story", "puzzle"] \
		and state.get("index") is int and state.index >= 0 \
		and state.get("title") is String \
		and state.get("updated") is float \
		and state.get("findings") is Dictionary \
		and state.get("finished") is bool
