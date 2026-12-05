extends CanvasLayer

const Hud := preload("res://scripts/fort/hud_theme.gd")
var title := Label.new()
var current := ""
var fade: Tween


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_PAUSABLE
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", preload("res://assets/fort/menu_font.tres"))
	title.add_theme_font_size_override("font_size", 48)
	title.add_theme_color_override("font_color", Hud.PAPER)
	title.add_theme_color_override("font_outline_color", Hud.SHADOW)
	title.add_theme_constant_override("outline_size", 5)
	add_child(title)
	title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	title.anchor_top = 0.08
	title.anchor_bottom = 0.08
	hide()


func enter(past: bool) -> void:
	var caption := "500年前" if past else "现代"
	if current == caption:
		return
	clear()
	current = caption
	title.text = caption
	title.modulate.a = 0.0
	show()
	fade = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fade.tween_property(title, "modulate:a", 1.0, 0.4)
	fade.tween_interval(2.0)
	fade.tween_property(title, "modulate:a", 0.0, 0.6)
	fade.tween_callback(hide)


func clear() -> void:
	if fade:
		fade.kill()
	current = ""
	hide()
