extends SceneTree

const Director := preload("res://scripts/stage/director.gd")
const PROLOGUE := "res://scenes/fort/stage/prologue.tscn"
const WHITEBOX := "res://scenes/whitebox.tscn"

var scene: Director
var failures := 0
var view_basis: Basis
var rotation_changed := false


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	change_scene_to_file(WHITEBOX)
	await frames(10)
	var debug := current_scene.get_node("HUD/EraDebug")
	(debug.get_node("%ChangeRoad") as Button).pressed.emit()
	(debug.get_node("%FortPrologue") as Button).pressed.emit()
	await frames(10)
	scene = current_scene as Director
	check(scene != null and current_scene.scene_file_path == PROLOGUE, "Whitebox opens the prologue from the past")
	if scene == null:
		quit(1)
		return
	view_basis = scene.camera.global_basis
	var first_position := scene.camera.global_position
	var first_size := scene.camera.size
	var scenery := scene.get_node("布景")
	var traveler := scene.get_node("角色/女主") as Node3D
	var watchman := scene.get_node("角色/男主") as Node3D
	var lamp := scenery.get_node("环海楼主体/红纱灯笼") as Node3D
	var blur := scene.get_node("转场/虚焦") as ColorRect
	var opening := scene.playback.get_animation(&"落日与入场")
	var has_caw := false
	for index in opening.get_track_count():
		if opening.track_get_type(index) == Animation.TYPE_AUDIO and opening.audio_track_get_key_stream(index, 0) != null:
			has_caw = true
	check(has_caw, "Opening timeline carries reusable crow audio")
	await capture("01-sunset")
	await frames(297)
	await capture("02-gate")
	await wait_line("arrival")
	check(traveler.visible and traveler.position.is_equal_approx(Vector3(-1.0, 0, 2.26)), "Opening brings the traveler to the arch")
	check(scene.camera.global_position.distance_to(first_position) > 5.0 and scene.camera.size < first_size, "Opening pans and pushes in")
	check(not scenery.past and not watchman.visible and is_zero_approx(lamp.light.light_energy), "Present set opens with unlit lanterns")
	await frames(48)
	await capture("03-arrival")
	await advance_line()
	check(scene.active_line == "lantern", "The present monologue advances to the lantern cue")
	await frames(68)
	var head := traveler.get_node("头部") as Node3D
	check(head.rotation.x < -0.32, "At the memory line, the traveler looks up")
	await advance_line()
	check(scene.cue_index == 1 and scene.active_line.is_empty(), "The lantern shot starts when the monologue ends")
	await frames(167)
	check(blur.visible and blur.material.get_shader_parameter("blur") > 2.0 and scenery.past,
		"Past dressing changes under defocus")
	await capture("04-defocus")
	await frames(87)
	await capture("05-lit-lantern")
	await wait_line("watch")
	check(not blur.visible and scenery.night > 0.99 and lamp.light.light_energy > 0.8
		and watchman.visible and not traveler.visible, "The pullback reveals the watchman in lit night dressing")
	var dusk := scenery.get_node("现代陈设") as Node3D
	var past := scenery.get_node("过去陈设") as Node3D
	check(past.visible and not dusk.visible and past.find_child("城楼战鼓", false, false) != null, "Past dressing includes the drum and removes modern objects")
	await frames(45)
	await capture("06-watchman")
	await advance_line()
	check(scene.active_line == "call", "Companion calls from inside the tower")
	await frames(44)
	await advance_line()
	await frames(115)
	check(scene.ending.visible and not watchman.visible, "The watchman returns inside and the act ends")
	check(not rotation_changed, "Camera basis is fixed for the entire prologue")
	scene.restart()
	await frames(10)
	check(scene.cue_index == 0 and not scenery.past and scenery.night == 0.0 and not scene.ending.visible,
		"Replay resets the set and sequence to the present")
	scene.return_to_whitebox()
	scene = null
	await frames(10)
	check(current_scene.scene_file_path == WHITEBOX and current_scene.is_in_past() and current_scene.road_reinforced,
		"Returning restores the original whitebox era and progress")
	change_scene_to_file("res://scenes/fort/stage/past_night.tscn")
	await frames(10)
	check(current_scene.past and current_scene.night == 1.0 and root.get_camera_3d() != null,
		"The standalone past-night set opens with a camera and lit past props")
	print("FORT_PROLOGUE failures=", failures)
	quit(int(failures != 0))


func wait_line(id: String) -> void:
	for frame in 660:
		if scene.active_line == id:
			return
		await frames(1)
	check(false, "Timed out waiting for " + id)


func advance_line() -> void:
	await press_enter()
	if not scene.active_line.is_empty() and scene._revealed == scene._reveal.size():
		var shown := scene.active_line
		if shown in ["arrival", "lantern", "watch", "call"] and scene._elapsed < float(scene._reveal.back().time):
			await press_enter()


func press_enter() -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_ENTER
	key.keycode = KEY_ENTER
	key.pressed = true
	Input.parse_input_event(key)
	await frames(2)
	key.pressed = false
	Input.parse_input_event(key)


func frames(count: int) -> void:
	for frame in count:
		await process_frame
		if scene and view_basis != Basis.IDENTITY and not scene.camera.global_basis.is_equal_approx(view_basis):
			rotation_changed = true


func capture(name: String) -> void:
	var directory := OS.get_environment("FORT_PROLOGUE_CAPTURE_DIR")
	if directory.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(directory.path_join(name + ".png")) == OK, "Rendered " + name)


func check(result: bool, label: String) -> void:
	print("PASS " if result else "FAIL ", label)
	failures += int(not result)
