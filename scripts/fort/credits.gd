extends Node3D

const SHOT_SECONDS := 12.0
const THANKS_START := 7.5
const MENU := "res://scenes/main_menu.tscn"
const FONT := preload("res://assets/fort/menu_font.tres")
const Hints := preload("res://scripts/fort/action_hints.gd")
# Travel between the original story camera marks, from the rampart to the last letter.
const SHOTS := [
	[preload("res://scenes/fort/story_sets/wall_walk.tscn"), "GateReturn", "Wide",
		["策划", "WCRfamfih", "程序", "WCRfamfih"]],
	[preload("res://scenes/fort/story_sets/patrol_store.tscn"), "Wide", "WestStore",
		["人物立绘", "散修", "场景美术", "WCRfamfih"]],
	[preload("res://scenes/fort/story_sets/sea_watch.tscn"), "Signals", "Signals",
		["骨骼绑定", "露米", "骨骼动画", "WCRfamfih"]],
	[preload("res://scenes/fort/story_sets/farewell_desk.tscn"), "Wide", "FarewellDesk",
		["人物美术", "散修&露米", "文案", "柠溪&四月", "音乐", "脏孩子"]],
	[preload("res://scenes/fort/story_sets/epilogue_steps.tscn"), "Wide", "Gate",
		["音效", "WCRfamfih", "剧情CG", "露米"]],
]

var elapsed := 0.0
var shot := -1
var set_piece: Node3D
var camera := Camera3D.new()
var overlay := Control.new()
var signatures := VBoxContainer.new()
var thanks: Label
var curtain := ColorRect.new()
var start: Marker3D
var end: Marker3D
var anchor: Vector3
var leaving := false

func _ready() -> void:
	get_node("/root/EraBanner").clear()
	get_node("/root/CampaignScore").enter_menu()
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.rotation = Vector3(-0.61548, PI / 4.0, 0.0)
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(signatures)
	signatures.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thanks = _line(overlay, "鸣谢：Loofi", 34, Color("#fff7e8"))
	thanks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thanks.hide()
	overlay.add_child(curtain)
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	curtain.color = Color.BLACK
	curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hints := Hints.new()
	overlay.add_child(hints)
	hints.add_action("Esc", "B", "跳过", _leave)
	_frame()

func _process(delta: float) -> void:
	if leaving:
		return
	elapsed += delta
	if elapsed >= SHOTS.size() * SHOT_SECONDS:
		_leave()
	else:
		_frame()

func _frame() -> void:
	var index := int(elapsed / SHOT_SECONDS)
	if shot != index:
		_open_shot(index)
	var seconds := fmod(elapsed, SHOT_SECONDS)
	var t := smoothstep(0.0, SHOT_SECONDS, seconds)
	var origin := start.global_position.lerp(end.global_position, t)
	var side := 1.0 if shot % 2 == 0 else -1.0
	var width := lerpf(start.get_meta("view_size"), end.get_meta("view_size"), t)
	camera.size = width * lerpf(1.12, 1.0, t)
	camera.position = origin + camera.basis.z * 24.0 + camera.basis.x * width * (t - 0.5) * 0.12 * side
	var screen := overlay.size
	var drift := camera.unproject_position(anchor) - screen * 0.5
	var center := screen * Vector2(0.29 if side > 0 else 0.71, 0.48)
	center += drift.clamp(-screen * 0.08, screen * 0.08)
	signatures.position = (center - signatures.size * 0.5).clamp(Vector2.ZERO, (screen - signatures.size).max(Vector2.ZERO))
	var final_shot := index == SHOTS.size() - 1
	var fade_out := smoothstep(6.2, THANKS_START, seconds) if final_shot else smoothstep(9.9, 11.2, seconds)
	signatures.modulate.a = smoothstep(0.7, 2.4, seconds) * (1.0 - fade_out)
	thanks.visible = final_shot and seconds >= THANKS_START
	if thanks.visible:
		thanks.position = (center - thanks.size * 0.5).clamp(Vector2.ZERO, (screen - thanks.size).max(Vector2.ZERO))
		thanks.modulate.a = smoothstep(THANKS_START, THANKS_START + 0.8, seconds) * (1.0 - smoothstep(10.4, 11.2, seconds))
	curtain.color.a = maxf(1.0 - smoothstep(0.0, 0.8, seconds), smoothstep(11.2, 12.0, seconds))

func _open_shot(index: int) -> void:
	shot = index
	if set_piece:
		remove_child(set_piece)
		set_piece.queue_free()
	var data: Array = SHOTS[index]
	set_piece = data[0].instantiate()
	add_child(set_piece)
	camera.make_current()
	start = set_piece.get_node("Framing/" + data[1])
	end = set_piece.get_node("Framing/" + data[2])
	anchor = start.global_position.lerp(end.global_position, 0.5)
	for old in signatures.get_children():
		signatures.remove_child(old)
		old.queue_free()
	var lines: Array = data[3]
	for i in range(0, lines.size(), 2):
		var pair := VBoxContainer.new()
		pair.add_theme_constant_override("separation", 0)
		signatures.add_child(pair)
		_line(pair, lines[i], 19, Color("#ebd7b4"))
		_line(pair, lines[i + 1], 37, Color("#fff7e8"))
	signatures.add_theme_constant_override("separation", 16)
	signatures.reset_size()

func _line(parent: Control, value: String, points: int, ink: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", ink)
	label.add_theme_color_override("font_outline_color", Color("#271e18cf"))
	label.add_theme_constant_override("outline_size", 4)
	parent.add_child(label)
	return label

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()

func _leave() -> void:
	if leaving:
		return
	leaving = true
	overlay.move_child(curtain, -1)
	curtain.mouse_filter = Control.MOUSE_FILTER_STOP
	var fade := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fade.tween_property(curtain, "color:a", 1.0, 0.55 * (1.0 - curtain.color.a))
	fade.tween_interval(0.18)
	await fade.finished
	get_tree().set_meta("return_from_credits", true)
	get_tree().change_scene_to_file(MENU)
