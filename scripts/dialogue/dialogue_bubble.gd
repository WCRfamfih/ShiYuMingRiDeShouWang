extends Control

signal choice_selected(target: Variant)

const ActionHints := preload("res://scripts/fort/action_hints.gd")
const FortHUD := preload("res://scripts/fort/hud_theme.gd")
const ShakeEffect := preload("res://scripts/dialogue/dialogue_shake.gd")
const TEXT_SIZE := 23
const NAME_SIZE := 15
const EDGE := 16.0
const INSET := 24.0
const HEADER := 43.0
const FOOTER := 12.0
const CHOICE_BOTTOM := 26.0

var body := Panel.new()
var name_label := Label.new()
var text_label := RichTextLabel.new()
var show_action_hints := true
var _actions: ActionHints
var _advance_hint: Button
var _choice_hint: Button
var choice_panel := Panel.new()
var choice_scroll := ScrollContainer.new()
var choice_list := VBoxContainer.new()
var shake := ShakeEffect.new()
var choice_data: Array = []
var choice_buttons: Array[Button] = []
var bubble_size := Vector2.ZERO


func _ready() -> void:
	theme = FortHUD.shared()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_stylebox_override("panel", _surface())
	add_child(body)

	name_label.add_theme_font_size_override("font_size", NAME_SIZE)
	name_label.add_theme_color_override("font_color", FortHUD.ACCENT)
	name_label.clip_text = true
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(name_label)

	text_label.add_theme_font_size_override("normal_font_size", TEXT_SIZE)
	text_label.add_theme_constant_override("line_separation", 7)
	var shake_padding := StyleBoxEmpty.new()
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		shake_padding.set_content_margin(side, 8.0)
	text_label.add_theme_stylebox_override("normal", shake_padding)
	text_label.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_label.mouse_filter = Control.MOUSE_FILTER_PASS
	body.add_child(text_label)

	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	if show_action_hints:
		_actions = ActionHints.new()
		add_child(_actions)
		_advance_hint = _actions.add_action("E", "A", "展开", Callable(), ["dialogue_interact"])
		_choice_hint = _actions.add_action("Enter", "A", "选定回应")
		_choice_hint.hide()
		_actions.add_action("Esc", "B", "结束对话")

	choice_panel.add_theme_stylebox_override("panel", _surface())
	choice_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(choice_panel)
	choice_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	choice_scroll.follow_focus = true
	choice_panel.add_child(choice_scroll)
	choice_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choice_list.add_theme_constant_override("separation", 5)
	choice_scroll.add_child(choice_list)
	hide()


func load_line(speaker: String, palette: Dictionary, runs: Array[Dictionary], options: Array, viewport_size: Vector2) -> void:
	name_label.text = speaker
	choice_data = options
	for button in choice_buttons:
		choice_list.remove_child(button)
		button.queue_free()
	choice_buttons.clear()
	for option in choice_data:
		var button := Button.new()
		button.text = option.label
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.clip_text = true
		button.add_theme_font_size_override("font_size", 17)
		button.pressed.connect(_choose.bind(option.target))
		choice_list.add_child(button)
		choice_buttons.append(button)
	choice_panel.hide()

	text_label.clear()
	text_label.visible_characters = -1
	for run in runs:
		var style: Dictionary = run.style
		text_label.push_color(Color.html(palette[style.theme]))
		if float(style.shake_px) > 0.0:
			text_label.push_customfx(shake, {"amplitude": style.shake_px, "hz": style.shake_hz})
		text_label.add_text(run.text)
		if float(style.shake_px) > 0.0:
			text_label.pop()
		text_label.pop()
	relayout(viewport_size)
	text_label.scroll_following_visible_characters = true
	text_label.scroll_to_line(0)
	choice_scroll.scroll_vertical = 0
	set_revealed(0)
	if _advance_hint:
		_advance_hint.text = "展开"
		_advance_hint.show()
		_choice_hint.hide()
	show()


func relayout(viewport_size: Vector2) -> void:
	var font := text_label.get_theme_font("normal_font")
	var natural_width := 0.0
	for paragraph in text_label.get_parsed_text().split("\n"):
		natural_width = maxf(natural_width, font.get_string_size(paragraph, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x)
	natural_width = maxf(natural_width, font.get_string_size(name_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE).x)
	var width_limit := maxf(150.0, minf(560.0, viewport_size.x - 2.0 * EDGE))
	var width := clampf(ceilf(natural_width + INSET * 2.0 + 16.0), minf(252.0, width_limit), width_limit)
	var choice_width := minf(520.0, width_limit)

	var option_height := 0.0
	for button in choice_buttons:
		var measured := font.get_multiline_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, choice_width - 60.0, 17)
		button.custom_minimum_size.y = maxf(33.0, ceilf(measured.y + 10.0))
		option_height += button.custom_minimum_size.y + 5.0
	if not choice_buttons.is_empty():
		option_height = minf(option_height + 11.0, maxf(45.0, viewport_size.y * 0.19))

	text_label.position = Vector2(INSET, HEADER)
	text_label.size.x = width - INSET * 2.0
	text_label.scroll_active = false
	var content_height := float(text_label.get_content_height()) + 8.0
	var bubble_fraction := 0.38 if option_height > 0.0 else 0.52
	var available := maxf(45.0, viewport_size.y * bubble_fraction - HEADER - FOOTER)
	if content_height > available:
		text_label.scroll_active = true
		content_height = minf(content_height, available)
	text_label.size.y = content_height

	body.size = Vector2(width, HEADER + content_height + FOOTER)
	name_label.position = Vector2(INSET, 12.0)
	name_label.size.x = width - INSET * 2.0
	choice_panel.size = Vector2(choice_width, option_height)
	choice_panel.position = Vector2((viewport_size.x - choice_width) * 0.5, viewport_size.y - option_height - CHOICE_BOTTOM)
	choice_scroll.position = Vector2(8.0, 8.0)
	choice_scroll.size = Vector2(choice_width - 16.0, maxf(0.0, option_height - 16.0))
	bubble_size = body.size


func choice_space() -> float:
	return 0.0 if choice_buttons.is_empty() else choice_panel.size.y + CHOICE_BOTTOM


func place_at(screen_anchor: Vector2, viewport_size: Vector2) -> void:
	body.position = Vector2(
		clampf(screen_anchor.x - bubble_size.x * 0.5, EDGE, maxf(EDGE, viewport_size.x - bubble_size.x - EDGE)),
		clampf(screen_anchor.y - bubble_size.y - 16.0, EDGE, maxf(EDGE, viewport_size.y - bubble_size.y - EDGE))
	)


func set_revealed(character_count: int) -> void:
	text_label.visible_characters = character_count


func finish_reveal() -> void:
	text_label.visible_characters = -1
	text_label.scroll_following_visible_characters = false
	if _advance_hint:
		_advance_hint.text = "继续"
		_advance_hint.visible = choice_buttons.is_empty()
		_choice_hint.visible = not choice_buttons.is_empty()
	if not choice_buttons.is_empty():
		choice_panel.show()
		choice_buttons[0].grab_focus()


func _choose(target: Variant) -> void:
	if is_visible_in_tree() and choice_panel.visible:
		choice_selected.emit(target)


func _surface() -> StyleBoxFlat:
	var paint := FortHUD.panel(FortHUD.PANEL, FortHUD.EDGE, 0, 0)
	paint.set_corner_radius_all(11)
	paint.shadow_color = Color(FortHUD.SHADOW, 0.43)
	paint.shadow_size = 8
	paint.shadow_offset = Vector2(0, 4)
	return paint
