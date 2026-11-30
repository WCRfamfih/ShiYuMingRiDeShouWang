extends CanvasLayer

signal closed

@onready var paper: PanelContainer = %Paper
@onready var title_label: Label = %NoteTitle
@onready var body_label: Label = %NoteBody
@onready var scroll: ScrollContainer = %NoteScroll
@onready var close_button: Button = %CloseNote

func _ready() -> void:
	set_process_input(false)
	close_button.pressed.connect(close)
	get_viewport().size_changed.connect(_fit_page)
	_fit_page()


func open(title: String, body: String) -> void:
	title_label.text = title if not title.strip_edges().is_empty() else "纸条"
	body_label.text = body
	show()
	scroll.set_deferred("scroll_vertical", 0)
	close_button.grab_focus()
	set_process_input(true)


func close() -> void:
	if not visible:
		return
	close_button.release_focus()
	hide()
	set_process_input(false)
	closed.emit()


func _fit_page() -> void:
	var available := get_viewport().get_visible_rect().size - Vector2(36, 40)
	var half_page := Vector2(560, 456).min(available) * 0.5
	paper.offset_left = -half_page.x
	paper.offset_top = -half_page.y
	paper.offset_right = half_page.x
	paper.offset_bottom = half_page.y


func _input(event: InputEvent) -> void:
	if not event.is_echo() and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("dialogue_interact")):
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
