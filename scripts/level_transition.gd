extends CanvasLayer

signal finished

const Heroine := preload("res://scripts/stage/rigby_character.gd")

@onready var curtain: ColorRect = $Curtain
@onready var canvas: SubViewport = $PortraitCanvas
@onready var heroine: Heroine = $PortraitCanvas/Heroine


func _ready() -> void:
	$Curtain/Walker.texture = canvas.get_texture()
	heroine.pose(0.0, 1.0)
	heroine.set_process(false)
	set_process_input(false)


func play(change: Callable) -> void:
	if visible or not change.is_valid():
		return
	var tree := get_tree()
	get_node("/root/GameSfx").play(preload("res://assets/audio/sfx/转场加载.ogg"), -12.0)
	var was_paused := tree.paused
	tree.paused = true
	curtain.modulate.a = 0.0
	show()
	set_process_input(true)
	heroine.set_process(true)
	canvas.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	await _fade(1.0, 0.25)
	# Present the opaque frame before instantiating any stage geometry.
	await tree.process_frame
	var earliest_reveal := Time.get_ticks_msec() + 550
	if change.is_valid():
		await change.call()
	await tree.process_frame
	var remaining := earliest_reveal - Time.get_ticks_msec()
	if remaining > 0:
		await tree.create_timer(remaining / 1000.0, true, false, true).timeout
	await _fade(0.0, 0.32)
	hide()
	canvas.render_target_update_mode = SubViewport.UPDATE_DISABLED
	heroine.set_process(false)
	set_process_input(false)
	tree.paused = was_paused
	finished.emit()


func _fade(alpha: float, seconds: float) -> void:
	var tween := create_tween().set_ignore_time_scale(true).set_trans(Tween.TRANS_SINE)
	tween.tween_property(curtain, "modulate:a", alpha, seconds).set_ease(Tween.EASE_IN_OUT)
	await tween.finished


func _input(_event: InputEvent) -> void:
	get_viewport().set_input_as_handled()
