extends "res://scripts/fort/dual_era_module.gd"

@export var object_name := "街坊账册"
@export var slot_names := PackedStringArray(["临街柜", "夹墙龛", "石底柜"])
@export var traces := PackedStringArray([
	"临街柜的木底已经被虫蛀空，叠放的东西都掉进了废料箱。",
	"夹墙龛在封墙时整面砌死。纸张可能还在里面，入口已经封住。",
	"石底柜的石脚和通气口都保留了，抽屉现在还能打开。",
])
## 按存放点顺序粘贴「主角独白」节点的 Godot 绑定。
@export var monologue_refs: PackedStringArray
## 放错后再次检查时使用，空项沿用普通调查独白。
@export var lost_monologue_refs: PackedStringArray
## 留存效果由下标配置。选项顺序应与交互点、展示节点一致。
@export var safe_slot := 2
@export var pickup: Marker3D
@export var slots: Array[Marker3D]
@export var cabinet_highlights: Array[Node3D]
## Optional modern survey points. Use the same order as the cabinet slots.
@export var modern_inspection_points: Array[Marker3D]
@export var slot_labels: Array[Label3D]
@export var original: Node3D
@export var stored: Array[Node3D]
@export var recovered: Node3D
@export var lost_pages: Node3D
@export var future_fittings: Array[Node3D]

var modern_inspection_highlights: Array[Node3D] = []
var inspected: Dictionary = {}
var carrying := false
var selected := -1
var retrieved := false


func _ready() -> void:
	for index in mini(slot_labels.size(), slot_names.size()):
		slot_labels[index].text = slot_names[index]


func set_past(past: bool) -> void:
	for fittings in future_fittings:
		fittings.visible = not past
	original.visible = past and not carrying and selected < 0 and not retrieved
	for index in stored.size():
		stored[index].visible = past and selected == index and not retrieved
	recovered.visible = not past and selected == safe_slot and not retrieved
	if lost_pages:
		lost_pages.visible = not past and selected == 0 and safe_slot != 0


func interactions(past: bool) -> Array[Dictionary]:
	var actions: Array[Dictionary] = []
	if retrieved:
		return actions
	if past and not carrying and selected < 0:
		var take := action_at(pickup, "拿起" + object_name, _take, [original])
		take.center = Vector3(original.global_position.x, pickup.global_position.y, original.global_position.z)
		take.radius = 1.65
		actions.append(take)
	for index in slots.size():
		var label := ""
		var action: Callable
		if past:
			if carrying:
				label = "存进" + slot_names[index]
				action = _store.bind(index)
			elif selected == index:
				label = "从" + slot_names[index] + "取回"
				action = _take
		else:
			if index == safe_slot and selected == safe_slot:
				label = "取出保存下来的" + object_name
				action = _retrieve
			else:
				label = "检查" + slot_names[index]
				action = _inspect.bind(index)
		if not label.is_empty():
			var target: Node3D = cabinet_highlights[index] if index < cabinet_highlights.size() else null
			if past and selected == index:
				target = stored[index]
			elif not past and index == safe_slot and selected == safe_slot:
				target = recovered
			actions.append(action_at(slots[index], label, action, [target]))
			if not past and index < modern_inspection_points.size() and modern_inspection_points[index] and index != selected:
				var point_target := modern_inspection_highlights[index] if index < modern_inspection_highlights.size() else target
				actions.append(action_at(modern_inspection_points[index], "查看" + slot_names[index] + "的巡查记录",
					_inspect.bind(index), [point_target]))
	return actions


func _take() -> void:
	get_node("/root/GameSfx").play(preload("res://assets/audio/sfx/拿起书.ogg"), -10.0)
	carrying = true
	selected = -1
	set_past(true)
	changed.emit("已拿起" + object_name + "。可以走到柜格前存放。")


func _store(index: int) -> void:
	get_node("/root/GameSfx").play(preload("res://assets/audio/sfx/放下书.ogg"), -10.0)
	carrying = false
	selected = index
	set_past(true)
	changed.emit("已存进" + slot_names[index] + "。切到现代看看留下了什么。")


func _inspect(index: int) -> void:
	inspected[index] = true
	var reference := monologue_refs[index] if index < monologue_refs.size() else ""
	var result := traces[index]
	if selected == index:
		if index < lost_monologue_refs.size() and not lost_monologue_refs[index].is_empty():
			reference = lost_monologue_refs[index]
		result += " 这次放在这里的" + object_name + "取不出来。"
	monologue_requested.emit(reference, result)


func _retrieve() -> void:
	get_node("/root/GameSfx").play(preload("res://assets/audio/sfx/拿起书.ogg"), -10.0)
	retrieved = true
	set_past(false)
	changed.emit("拿到了完好的" + object_name + "。带着它去验收点。")


func objective_text(past: bool) -> String:
	if retrieved:
		return "拿着" + object_name + "走到验收点。"
	if past:
		if selected >= 0:
			return "已经放进" + slot_names[selected] + "。切回现代验收，也可在这格取回重放。"
		if carrying:
			return "选一处到现代仍能打开、也能保存账册的地方。"
		return "到桌边拿起" + object_name + "，准备选一处封存。"
	if selected == safe_slot:
		return "这次" + object_name + "保存下来了。到对应柜格取出。"
	if selected >= 0:
		return "这处存放点出了问题。检查痕迹，再回过去取回账册换一格。"
	if inspected.size() >= 2:
		return "把柜格的使用情况带回过去，替账册选一处能留到现代的位置。"
	return "对照三个存放点的现状，找出哪一格还能保存并取出账册。"


func can_finish() -> bool:
	return retrieved
