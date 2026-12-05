extends CanvasLayer

const ActionHints := preload("res://scripts/fort/action_hints.gd")

signal closed

@onready var paper: TextureRect = %Paper
@onready var title_label: Label = %NoteTitle
@onready var body_label: Label = %NoteBody
@onready var scroll: ScrollContainer = %NoteScroll
var _scroll_hint: Button

func _ready() -> void:
	set_process_input(false)
	var actions := ActionHints.new()
	$Veil.add_child(actions)
	_scroll_hint = actions.add_action("↑ / ↓", "↑ / ↓", "翻读")
	actions.add_action("Esc", "B", "收起纸条", close)
	scroll.get_v_scroll_bar().visibility_changed.connect(_update_scroll_hint)
	_update_scroll_hint()
	get_viewport().size_changed.connect(_fit_page)
	_fit_page()


func open(title: String, body: String) -> void:
	if not visible:
		get_node("/root/GameSfx").play(preload("res://assets/audio/sfx/打开书页.ogg"), -12.0)
	title_label.text = title if not title.strip_edges().is_empty() else "纸条"
	body_label.text = body
	show()
	scroll.set_deferred("scroll_vertical", 0)
	_update_scroll_hint()
	set_process_input(true)


func close() -> void:
	if not visible:
		return
	hide()
	get_node("/root/GameSfx").play(preload("res://assets/audio/sfx/关闭书页.ogg"), -12.0)
	set_process_input(false)
	closed.emit()


func _update_scroll_hint() -> void:
	_scroll_hint.visible = scroll.get_v_scroll_bar().visible


func _fit_page() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	# Fit the memo itself. The surrounding folder can extend past the viewport.
	var factor := minf(viewport_size.x / 1280.0, viewport_size.y / 800.0)
	paper.scale = Vector2.ONE * factor
	paper.position = viewport_size * 0.5 - Vector2(800, 505) * factor


func _input(event: InputEvent) -> void:
	if not event.is_echo() and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("dialogue_interact") or event.is_action_pressed("ui_accept")):
		get_viewport().set_input_as_handled()
		close()
	elif event.is_pressed() and (event.is_action("ui_page_up") or event.is_action("ui_page_down")
			or event.is_action("ui_up") or event.is_action("ui_down")):
		get_viewport().set_input_as_handled()
		var direction := -1 if event.is_action("ui_page_up") or event.is_action("ui_up") else 1
		var page := roundi(scroll.size.y * 0.85)
		var step := page if event.is_action("ui_page_up") or event.is_action("ui_page_down") else 38
		scroll.scroll_vertical += step * direction
	elif event is InputEventKey and not event.is_action("ui_accept"):
		get_viewport().set_input_as_handled()
