extends RefCounted

const DIRECTORY := "res://data/story/screenplays/"
const UUID := "[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}"


static func read(reference: String, type: String) -> Dictionary:
	var pattern := RegEx.create_from_string("\\A(" + UUID + ")/(" + UUID + ")\\z")
	var binding := pattern.search(reference.strip_edges())
	if binding == null:
		return {"error": "蓝图绑定格式无效"}
	var script_id := binding.get_string(1)
	var node_id := binding.get_string(2)
	var file := FileAccess.open(DIRECTORY + script_id + ".json", FileAccess.READ)
	if file == null:
		return {"error": "找不到蓝图节点所在剧本"}
	var script_data: Variant = JSON.parse_string(file.get_as_text().trim_prefix("\uFEFF"))
	if not script_data is Dictionary or script_data.get("id") != script_id or not script_data.get("scenes") is Array:
		return {"error": "剧本文件格式无效"}
	for scene in script_data.scenes:
		if not scene is Dictionary or not scene.get("blueprint") is Dictionary:
			continue
		var graph: Dictionary = scene.blueprint
		var nodes: Variant = graph.get("nodes")
		if not nodes is Array:
			continue
		for node in nodes:
			if node is Dictionary and node.get("id") == node_id and node.get("type") == type:
				return {"node": node, "graph": graph}
	return {"error": "找不到指定的蓝图节点"}
