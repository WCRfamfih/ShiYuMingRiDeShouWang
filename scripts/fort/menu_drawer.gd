extends ColorRect

const Hud := preload("res://scripts/fort/hud_theme.gd")
var rows := VBoxContainer.new()
var heading := Label.new()
var scroll := ScrollContainer.new()
var column := VBoxContainer.new()
var slide: Tween

func _ready() -> void:
	hide()
	anchor_left = 0.0
	anchor_right = 1
	anchor_bottom = 1
	material = ShaderMaterial.new()
	material.shader = preload("res://assets/fort/menu_glass.gdshader")
	theme = Hud.shared().duplicate()
	theme.default_font = get_parent().get_theme_default_font()
	add_child(column)
	column.anchor_left = .46
	column.anchor_right = .94
	column.anchor_top = .10
	column.anchor_bottom = .90
	column.add_theme_constant_override("separation", 18)
	column.add_child(heading)
	heading.add_theme_font_size_override("font_size", 32)
	var rule := HSeparator.new()
	column.add_child(rule)
	column.add_child(scroll)
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.add_child(rows)
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 12)

func open(title: String) -> void:
	for old in rows.get_children():
		rows.remove_child(old)
		old.queue_free()
	heading.text = title
	scroll.scroll_vertical = 0
	if not visible:
		show()
		column.offset_left = -42
		column.offset_right = -42
		material.set_shader_parameter("strength", 0.0)
		if slide:
			slide.kill()
		slide = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		slide.tween_property(material, "shader_parameter/strength", 1., .25)
		slide.tween_property(column, "offset_left", 0., .28)
		slide.tween_property(column, "offset_right", 0., .28)

func settings(graphics: bool) -> void:
	open("画面" if graphics else "音频")
	if graphics:
		get_node("/root/GameSettings").graphics(rows)
	else:
		get_node("/root/GameSettings").audio(rows)
	for row in rows.get_children():
		row.custom_minimum_size.y = 42
	focus_first()

func controls() -> void:
	open("操控")
	rows.add_child(preload("res://scripts/fort/controls_page.gd").new())
	focus_first()

func focus_first() -> void:
	for control: Control in rows.find_children("*", "Control", true, false):
		if control.focus_mode == FOCUS_ALL and not (control is BaseButton and control.disabled):
			control.grab_focus()
			return
