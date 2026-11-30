extends RefCounted

const DEFAULT_STYLE := {"theme": "text", "cps": 32.0, "shake_px": 0.0, "shake_hz": 10.0}
const ROLES := ["player", "npc"]


static func read(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"error": "无法打开对白文件 %s" % path}
	var parser := JSON.new()
	if parser.parse(file.get_as_text().trim_prefix("\uFEFF")) != OK:
		return {"error": "%s:%d %s" % [path, parser.get_error_line(), parser.get_error_message()]}
	return validate(parser.data)


static func validate(document: Variant) -> Dictionary:
	if not document is Dictionary or document.get("version") != 1:
		return {"error": "对白文件版本须为 1。"}
	for key in ["speakers", "palette"]:
		if not document.get(key) is Dictionary:
			return {"error": "缺少 %s。" % key}
	for role in ROLES:
		if not _has_text(document.speakers.get(role)):
			return {"error": "缺少说话人名称 %s。" % role}
	if not document.palette.has("text"):
		return {"error": "主题色板缺少 text。"}
	if not _valid_palette(document.palette):
		return {"error": "主题色使用 #RRGGBB。"}
	var id_pattern := RegEx.create_from_string("^[A-Za-z0-9_-]+$")
	if not _valid_style(document.get("defaults", {}), document.palette):
		return {"error": "默认文字样式无效。"}
	if not document.get("nodes") is Array:
		return {"error": "缺少对白句子。"}
	var lines := {}
	for line in document.nodes:
		if not line is Dictionary or not _has_text(line.get("id")):
			return {"error": "对白句子缺少 ID。"}
		var id: String = line.id
		if id_pattern.search(id) == null or lines.has(id):
			return {"error": "无效或重复的句子 ID：%s" % id}
		if not ROLES.has(line.get("speaker")) or not _valid_paragraphs(line, document.palette):
			return {"error": "%s 的说话人、正文或样式无效。" % id}
		lines[id] = line
	if not _has_text(document.get("entry")) or not lines.has(document.entry):
		return {"error": "入口句不存在。"}

	var links := {}
	for id in lines:
		var line: Dictionary = lines[id]
		var choices: Variant = line.get("choices", [])
		if not choices is Array or (not choices.is_empty() and line.has("next")):
			return {"error": "%s 的后继句与选项配置有冲突。" % id}
		var targets: Array = [line.get("next")] if choices.is_empty() else []
		for choice in choices:
			if not choice is Dictionary or not _has_text(choice.get("label")) or not choice.has("target"):
				return {"error": "%s 有缺少文字或去向的选项。" % id}
			targets.append(choice.target)
		for target in targets:
			if target != null and (not target is String or not lines.has(target)):
				return {"error": "%s 跳转到不存在的句子 %s。" % [id, str(target)]}
		links[id] = targets

	var can_end := {}
	var reverse := {}
	var queue: Array = []
	for id in links:
		for target in links[id]:
			if target == null:
				if not can_end.has(id):
					can_end[id] = true
					queue.append(id)
			else:
				if not reverse.has(target):
					reverse[target] = []
				reverse[target].append(id)
	var cursor := 0
	while cursor < queue.size():
		for source in reverse.get(queue[cursor], []):
			if not can_end.has(source):
				can_end[source] = true
				queue.append(source)
		cursor += 1
	for id in links:
		if not can_end.has(id):
			return {"error": "%s 所在的分支没有结束出口。" % id}
	return {"document": document, "lines": lines}


static func validate_spoken_text(line: Dictionary, palette: Dictionary, defaults: Variant) -> bool:
	return palette.has("text") and _valid_palette(palette) and _valid_style(defaults, palette) and _valid_paragraphs(line, palette)


static func _valid_palette(palette: Dictionary) -> bool:
	var pattern := RegEx.create_from_string("^[A-Za-z0-9_-]+$")
	for key in palette:
		var hex: Variant = palette[key]
		if not key is String or pattern.search(key) == null or not hex is String or hex.length() != 7 or not hex.begins_with("#") or not Color.html_is_valid(hex):
			return false
	return true


static func prepare(document: Dictionary, line: Dictionary) -> Dictionary:
	var line_style := DEFAULT_STYLE.duplicate()
	line_style.merge(document.get("defaults", {}), true)
	line_style.merge(line.get("style", {}), true)
	var runs: Array[Dictionary] = []
	var reveal: Array[Dictionary] = []
	var total_chars := 0
	var elapsed := 0.0
	for paragraph_index in line.paragraphs.size():
		if paragraph_index > 0:
			runs.append({"text": "\n", "style": line_style, "start": total_chars})
			total_chars += 1
			reveal.append({"end": total_chars, "time": elapsed})
		var paragraph: Dictionary = line.paragraphs[paragraph_index]
		var block_style := line_style.duplicate()
		block_style.merge(paragraph.get("style", {}), true)
		for run in paragraph.runs:
			var style := block_style.duplicate()
			style.merge(run.get("style", {}), true)
			var spelling: String = run.text
			runs.append({"text": spelling, "style": style, "start": total_chars})
			for boundary in TextServerManager.get_primary_interface().string_get_character_breaks(spelling):
				elapsed += 1.0 / float(style.cps)
				reveal.append({"end": total_chars + boundary, "time": elapsed})
			total_chars += spelling.length()
	return {"runs": runs, "reveal": reveal}


static func _valid_paragraphs(line: Dictionary, palette: Dictionary) -> bool:
	if not line.get("paragraphs") is Array or not _valid_style(line.get("style", {}), palette):
		return false
	var has_words := false
	for paragraph in line.paragraphs:
		if not paragraph is Dictionary or not paragraph.get("runs") is Array or not _valid_style(paragraph.get("style", {}), palette):
			return false
		var paragraph_text := ""
		var run_ends: Array[int] = []
		for run in paragraph.runs:
			if not run is Dictionary or not run.get("text") is String or run.text.is_empty() or "\n" in run.text or "\r" in run.text or not _valid_style(run.get("style", {}), palette):
				return false
			paragraph_text += run.text
			run_ends.append(paragraph_text.length())
		var breaks := TextServerManager.get_primary_interface().string_get_character_breaks(paragraph_text)
		for end in run_ends:
			if not breaks.has(end):
				return false
		has_words = has_words or not paragraph_text.strip_edges().is_empty()
	return has_words


static func _valid_style(style: Variant, palette: Dictionary) -> bool:
	if not style is Dictionary:
		return false
	for key in style:
		var value: Variant = style[key]
		match key:
			"theme":
				if not value is String or not palette.has(value):
					return false
			"cps":
				if not _in_range(value, 1.0, 120.0):
					return false
			"shake_px":
				if not _in_range(value, 0.0, 8.0):
					return false
			"shake_hz":
				if not _in_range(value, 1.0, 24.0):
					return false
			_:
				return false
	return true


static func _in_range(value: Variant, minimum: float, maximum: float) -> bool:
	return (value is float or value is int) and is_finite(value) and value >= minimum and value <= maximum


static func _has_text(value: Variant) -> bool:
	return value is String and not value.strip_edges().is_empty()
