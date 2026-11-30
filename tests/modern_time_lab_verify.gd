extends SceneTree

const LAB := preload("res://scripts/modern/modern_time_lab.gd")
const SCENE := "res://scenes/modern_time_lab.tscn"
const WHITEBOX := "res://scenes/whitebox.tscn"
const ACTIONS := [&"move_left", &"move_right", &"move_up", &"move_down"]

var failures := 0
var lab: LAB
var player: CharacterBody3D


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	change_scene_to_file(WHITEBOX)
	await _ticks(10)
	var debug := current_scene.get_node("HUD/EraDebug")
	var entry := debug.get_node("%ModernTimeLab") as Button
	_check(not entry.visible, "Modern lab only opens in the future")
	(debug.get_node("%ChangeRoad") as Button).pressed.emit()
	(debug.get_node("%SwitchEra") as Button).pressed.emit()
	(debug.get_node("%FindClue") as Button).pressed.emit()
	_check(entry.visible, "Modern lab entry visible after changing era")
	entry.pressed.emit()
	await _ticks(10)
	_check(current_scene.scene_file_path == "res://scenes/fort/playtest.tscn", "Future whitebox opens Yongchangbao")
	change_scene_to_file(SCENE)
	await _ticks(10)
	lab = current_scene as LAB
	if lab == null:
		_check(false, "Entry loads modern lab scene")
		quit(1)
		return
	player = lab.player
	_check(lab.rooms.get_child_count() == 5 and lab.rooms.get_child(0).scene_file_path.ends_with("/lift.tscn"),
		"Lab uses editable module scene instances")
	await _screen_controls()
	await _lift()
	await _robot()
	await _card()
	await _shelves()
	await _flood()
	_check(lab.cleared.all(func(value: bool) -> bool: return value), "All five rooms register completion")
	lab.hud.next_requested.emit()
	await _ticks(10)
	var home = current_scene
	_check(home.scene_file_path == WHITEBOX and not home.is_in_past() and home.road_reinforced and home.clue_found,
		"Whitebox return restores era and world flags")
	print("MODERN_TIME_LAB failures=", failures)
	quit(int(failures != 0))


func _screen_controls() -> void:
	var start := lab.camera.unproject_position(player.global_position)
	await _move_screen(Vector2.UP, 8)
	var up := lab.camera.unproject_position(player.global_position) - start
	_check(up.y < -5.0 and absf(up.x) < 0.1, "W moves straight up on screen")
	start = lab.camera.unproject_position(player.global_position)
	await _move_screen(Vector2.RIGHT, 8)
	var right := lab.camera.unproject_position(player.global_position) - start
	_check(right.x > 5.0 and absf(right.y) < 0.1, "D moves right immediately after facing up")
	lab.load_stage(0)
	await _ticks(10)


func _lift() -> void:
	await _capture("01-lift")
	_check(player.is_on_floor(), "Lift spawn is grounded")
	var foundation := lab.room.find_child("Foundation", true, false).get_node("Mesh") as MeshInstance3D
	var deck := lab.room.find_child("CargoLift", true, false).get_node("ElevatorFloor/Mesh") as MeshInstance3D
	var floor_top := foundation.to_global(foundation.get_aabb().end).y
	var deck_top := deck.to_global(deck.get_aabb().end).y
	_check(deck_top - floor_top > 0.02, "Lower lift plate clears the floor surface")
	await _press(KEY_E)
	_check(lab.mode == LAB.Mode.WALK, "Cannot operate the lift from the upper spawn")
	await _move_world(Vector2.RIGHT, 100)
	await _move_world(Vector2.DOWN, 35)
	_check(player.global_position.y < -2.5, "Disconnected upper deck drops to the service floor")
	await _press(KEY_E)
	_check(lab.mode == LAB.Mode.OBJECT, "Lower console opens the lift timeline")
	if lab.mode != LAB.Mode.OBJECT:
		return
	lab.hud.timeline_slider.value = 0.4
	_check(lab.interactions[0].value == 0.4, "Scrubbing updates the selected lift time")
	lab.hud.timeline_cancel.pressed.emit()
	_check(is_equal_approx(lab.interactions[0].value, 1.0), "Cancel restores object state from before opening the slider")
	await _press(KEY_E)
	lab.hud.timeline_slider.value = 0.0
	lab.hud.timeline_confirm.pressed.emit()
	var latest := lab.history.last_sample()
	await _rewind(0)
	_check(lab.mode == LAB.Mode.WALK and lab.history.last_sample() < latest and lab.interactions[0].value == 0.0,
		"Player rewind truncates the route and preserves the lift state")
	await _move_world(Vector2.RIGHT, 190)
	_check(lab.mode == LAB.Mode.COMPLETE and player.global_position.y > -0.1, "Player walks across the lift to the upper exit")


func _robot() -> void:
	await _select(1)
	await _capture("02-robot")
	await _move_world(Vector2.UP, 50)
	await _move_world(Vector2.RIGHT, 111)
	await _move_world(Vector2.DOWN, 34)
	await _move_world(Vector2.RIGHT, 42)
	_check(await _set_object(0.03), "Patrol robot can be docked from the east service console")
	var north := lab.history.positions[0]
	await _walk_to(Vector2(3.7, -3.18))
	var blocked := not await _walk_to(Vector2(-3.4, -3.18), 130)
	_check(blocked and _room_position().x > -1.5, "Docked robot physically blocks the return crossing")
	var occupied := -1
	for index in lab.history.positions.size():
		var point := lab.room.to_local(lab.history.positions[index])
		if absf(point.x + 0.65) < 0.3 and absf(point.z + 3.19) < 0.3:
			occupied = index
			break
	_check(occupied >= 0, "Recorded path includes the robot's new position")
	if occupied >= 0:
		await _rewind(occupied)
		_check(lab.mode == LAB.Mode.REWIND, "Cannot resume inside the docked robot")
		lab.hud.timeline_slider.value = 0.0
		lab.hud.timeline_confirm.pressed.emit()
		await _ticks(4)
	else:
		await _rewind(0)
	_check(player.global_position.distance_to(north) < 0.18 and lab.interactions[0].value < 0.09,
		"Personal rewind preserves the docked robot")
	await _move_world(Vector2.DOWN, 32)
	await _move_world(Vector2.RIGHT, 187)
	_check(lab.mode == LAB.Mode.COMPLETE, "Player walks through the opened southern shutter")


func _card() -> void:
	await _select(2)
	await _capture("03-card")
	await _walk_to(Vector2(-6.05, 1.03))
	await _press(KEY_E)
	_check(lab.mode == LAB.Mode.NOTE, "Kiosk directs the player to the unreadable card")
	lab.hud.message_confirm.pressed.emit()
	await _walk_to(Vector2(-3.0, 0.90))
	await _walk_to(Vector2(3.65, 0.90))
	await _walk_to(Vector2(3.65, -0.35))
	_check(player.global_position.y < -1.5, "Player reaches the lower archive sorting room")
	_check(await _set_object(0.0), "Restoring the card reveals its archive index")
	await _rewind(0)
	await _walk_to(Vector2(-6.05, 1.03))
	await _press(KEY_E)
	_check(lab.mode == LAB.Mode.CODE, "Restored card stays readable after player rewind")
	lab.hud.code_submitted.emit("123 / 456")
	_check(lab.mode == LAB.Mode.CODE, "Wrong index does not unlock the archive")
	lab.hud.code_submitted.emit("407 / 128")
	_check(lab.mode == LAB.Mode.WALK, "Correct volume and page unlock the route")
	await _walk_to(Vector2(-6.65, -4.56))
	_check(lab.mode == LAB.Mode.COMPLETE, "Accepted lookup opens the physical archive exit")


func _shelves() -> void:
	await _select(3)
	await _capture("04-shelves")
	await _walk_to(Vector2(1.75, 0.08))
	var mark := lab.history.last_sample()
	var blocked := not await _walk_to(Vector2(1.75, -3.70), 95)
	_check(blocked and player.global_position.z > -2.05, "Initial carriage state blocks the right portal")
	await _walk_to(Vector2(1.75, 0.08))
	await _walk_to(Vector2(-4.65, 0.08))
	await _walk_to(Vector2(-4.65, -4.39))
	await _walk_to(Vector2(-5.25, -4.39))
	_check(await _set_object(0.5), "Shelf console can hold a middle position")
	await _rewind(mark)
	await _walk_to(Vector2(1.75, -4.35))
	await _walk_to(Vector2(2.05, -4.75))
	_check(lab.mode == LAB.Mode.COMPLETE, "Only the aligned aisle connects the marked position to the exit")


func _flood() -> void:
	await _select(4)
	await _capture("05-flood")
	await _flood_controls()
	await _rewind(0)
	await _move_world(Vector2.RIGHT, 122)
	_check(player.global_position.y < -0.8 and lab.mode != LAB.Mode.COMPLETE,
		"Draining the basin stops the old way from the starting bank")
	await _select(4)
	var middle := await _flood_controls()
	await _rewind(middle)
	var at := _room_position()
	_check(absf(at.x) < 0.2 and absf(at.z) < 0.2 and at.y > -0.1,
		"Intermediate rewind reaches the central pier above the new route")
	_check(lab.interactions[0].value == 0.0 and lab.interactions[1].value == 1.0, "Both object states survive the personal rewind")
	await _walk_to(Vector2(9.55, 0.0), 210)
	_check(lab.mode == LAB.Mode.COMPLETE, "Low water and unfolded deck connect the lower outlet")


func _flood_controls() -> int:
	await _walk_to(Vector2(0.0, 0.0))
	var middle := lab.history.last_sample()
	_check(player.is_on_floor() and player.global_position.y > -0.1, "High water allows crossing to the central pier")
	await _walk_to(Vector2(0.0, 4.30))
	await _walk_to(Vector2(-1.30, 4.30))
	_check(await _set_object(0.0), "Sluice console drains the basin")
	await _walk_to(Vector2(1.30, 4.30))
	_check(await _set_object(1.0), "A different console unfolds the maintenance bridge")
	return middle


func _select(index: int) -> void:
	if lab.stage_index == index:
		lab.load_stage(index)
	else:
		lab.hud.stage_buttons[index].pressed.emit()
	await _ticks(10)
	_check(lab.stage_index == index and lab.mode == LAB.Mode.WALK and player.is_on_floor(), "Module %d opens at a walkable spawn" % (index + 1))


func _set_object(value: float) -> bool:
	await _press(KEY_E)
	if lab.mode != LAB.Mode.OBJECT:
		print("No object at ", player.global_position, " mode=", lab.mode)
		return false
	lab.hud.timeline_slider.value = value
	await _ticks(2)
	lab.hud.timeline_confirm.pressed.emit()
	await _ticks(2)
	return lab.mode == LAB.Mode.WALK


func _rewind(sample: int) -> void:
	await _press(KEY_R)
	_check(lab.mode == LAB.Mode.REWIND and sample <= lab.history.last_sample(), "Requested history sample is available")
	if lab.mode != LAB.Mode.REWIND:
		return
	lab.hud.timeline_slider.value = sample
	lab.hud.timeline_confirm.pressed.emit()
	await _ticks(4)


func _walk_to(target: Vector2, limit: int = 190) -> bool:
	for tick in limit:
		var at := _room_position()
		var delta := target - Vector2(at.x, at.z)
		if delta.length() < 0.12 or lab.mode == LAB.Mode.COMPLETE:
			_release()
			await _ticks(4)
			return true
		var step := Vector2(signf(delta.x) if absf(delta.x) > 0.075 else 0.0,
			signf(delta.y) if absf(delta.y) > 0.075 else 0.0)
		_press_screen(_screen_chord(step))
		await physics_frame
	_release()
	await _ticks(4)
	return false


func _room_position() -> Vector3:
	return lab.room.to_local(player.global_position)


func _move_world(direction: Vector2, ticks: int) -> void:
	await _move_screen(_screen_chord(direction), ticks)


func _screen_chord(direction: Vector2) -> Vector2:
	# In the 45-degree room view, each ground axis is a two-key chord.
	return Vector2(direction.x - direction.y, direction.x + direction.y)


func _move_screen(direction: Vector2, ticks: int) -> void:
	_press_screen(direction)
	await _ticks(ticks)
	_release()
	await _ticks(3)


func _press_screen(direction: Vector2) -> void:
	_release()
	if not is_zero_approx(direction.x):
		Input.action_press(ACTIONS[1 if direction.x > 0.0 else 0])
	if not is_zero_approx(direction.y):
		Input.action_press(ACTIONS[3 if direction.y > 0.0 else 2])


func _release() -> void:
	for action in ACTIONS:
		Input.action_release(action)


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	Input.parse_input_event(event)
	await _ticks(2)
	event.pressed = false
	Input.parse_input_event(event)


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame
	await process_frame


func _check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _capture(name: String) -> void:
	var directory := OS.get_environment("MODERN_LAB_CAPTURE_DIR")
	if directory.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var capture := root.get_texture().get_image()
	var result := capture.save_png(directory.path_join(name + ".png"))
	_check(result == OK, "Rendered " + name)
