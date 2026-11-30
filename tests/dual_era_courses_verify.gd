extends SceneTree

const ARCHIVE := "res://scenes/fort/dual_era/archive.tscn"
const FERRY := "res://scenes/fort/dual_era/ferry.tscn"
const WHITEBOX := "res://scenes/whitebox.tscn"
const MOVEMENT := [&"move_left", &"move_right", &"move_up", &"move_down"]

var failures := 0
var level: Node3D


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, label: String) -> void:
	print(("PASS " if condition else "FAIL ") + label)
	if not condition:
		failures += 1


func settle(frames := 10) -> void:
	for i in frames:
		await physics_frame
	await process_frame


func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func walk(x: float, z: float, label: String, limit := 240) -> bool:
	var player: CharacterBody3D = level._player()
	var camera_x: Vector3 = level.camera.global_basis.x
	var right := Vector2(camera_x.x, camera_x.z).normalized()
	var down := Vector2(-right.y, right.x)
	var goal := Vector2(x, z)
	var arrived := false
	for i in limit:
		var offset := goal - Vector2(player.position.x, player.position.z)
		if offset.length() < 0.085 or level.complete:
			arrived = true
			break
		var move := offset.normalized() * minf(1.0, offset.length() / 0.34)
		var strengths := [-move.dot(right), move.dot(right), -move.dot(down), move.dot(down)]
		for index in MOVEMENT.size():
			if strengths[index] > .01:
				Input.action_press(MOVEMENT[index], 0.2 + 0.8 * strengths[index])
			else:
				Input.action_release(MOVEMENT[index])
		await physics_frame
	for action in MOVEMENT:
		Input.action_release(action)
	await settle()
	if not label.is_empty():
		check(arrived, label + " @ " + str(player.position))
	return arrived


func use() -> void:
	key(KEY_E)
	await settle()


func switch() -> void:
	key(KEY_TAB)
	await settle()


func run() -> void:
	change_scene_to_file(WHITEBOX)
	await scene_changed
	var whitebox = current_scene
	whitebox.courtyard_button.pressed.emit()
	await scene_changed
	level = current_scene
	var picker: OptionButton = level.hud.get_node("%CoursePicker")
	check(picker.item_count == 4, "three playable courses show in the selector")
	level.future_player.restore_timeline_pose(Vector3(2.67, .08, 2.78), "down", false)
	await settle()
	await use()
	check(level.replay == level.exit_stair and level.record_button.text == "记下松脱处", "the first course still opens the stair history")
	if level.replay:
		level.slider.value = .45
		level.record_button.pressed.emit()
		await settle()
	check(level.exit_stair.observed and level.replay == null, "the first course can still record the loose joint")
	await close_investigation("靠墙的榫头")
	picker.item_selected.emit(2)
	await scene_changed
	level = current_scene
	await settle()
	check(level.scene_file_path == ARCHIVE, "can jump directly to the archive from the first course")
	await archive()
	if not level.complete:
		quit(1)
		return

	var next: Button = level.hud.get_node("%FinishNext")
	check(next.visible, "finishing archive offers the next course")
	next.pressed.emit()
	await scene_changed
	level = current_scene
	await settle()
	check(level.scene_file_path == FERRY, "next course opens the ferry")
	await ferry()
	check(level.complete, "the ferry course can finish")
	if level.complete:
		check(not level.hud.get_node("%FinishNext").visible, "final course has no next-course action")
		level.hud.get_node("%FinishBack").pressed.emit()
		await scene_changed
		check(current_scene.scene_file_path == WHITEBOX and current_scene.is_in_past(), "return restores whitebox progress")
	print("DUAL_ERA_COURSES failures=", failures)
	quit(0 if failures == 0 else 1)


func archive() -> void:
	var cache = level.goal_module
	await walk(-3.11, 2.75, "walk around the writing desk")
	await walk(-3.11, -1.35, "approach the weathered cabinet")
	await use()
	check(cache.inspected.has(0), "modern player identifies the damaged cabinet")
	await close_investigation("柜底都被虫蛀空了", true)
	await walk(0.0, -1.37, "reach the blocked niche")
	await use()
	check(cache.inspected.has(1), "the niche has a distinct historical result")
	await close_investigation("龛口全封住了")
	await walk(3.45, -1.38, "reach the stone cabinet")
	await use()
	check(cache.inspected.has(2), "the preserved drawer provides a clue")
	await close_investigation("抽屉还能拉开")
	await switch()
	await walk(-4.20, 2.50, "past player reaches the ledger")
	await use()
	check(cache.carrying and not cache.original.visible, "taking ledger clears it from desk")
	await walk(-3.13, 2.54, "carry the ledger around the desk")
	await walk(0.0, -1.39, "reach the future sealed niche in the past")
	await use()
	check(cache.selected == 1 and cache.stored[1].visible, "past lets the player make a wrong storage choice")
	await switch()
	check(not cache.can_finish() and not cache.recovered.visible, "a misfiled ledger is unavailable in modern")
	await walk(0.0, -1.37, "return to the cabinet holding the misfiled ledger")
	await use()
	await close_investigation("账册应该还在砖后头")
	await switch()
	await use()
	check(cache.carrying and cache.selected < 0, "can undo wrong placement in the past")
	await walk(3.45, -1.41, "walk to the stone cabinet")
	await use()
	check(cache.selected == cache.safe_slot, "ledger is filed in the durable furniture")
	await switch()
	check(cache.recovered.visible and not cache.can_finish(), "preserved ledger appears but must be collected")
	await walk(3.45, -1.38, "go to the cabinet holding the saved ledger")
	await use()
	check(cache.retrieved and not cache.recovered.visible, "retrieve the historical ledger")
	await walk(3.21, 3.39, "carry the recovered ledger around the modern inspection desk")
	await walk(4.68, 3.34, "deliver the ledger")
	check(level.complete, "archive requires retrieval and physically reaching the exit")


func close_investigation(expected: String, check_controls := false) -> void:
	var player = level.future_player
	var monologue = player.get_node_or_null("Monologue")
	check(player.is_playing_monologue() and player.movement_locked and not level.walk_panel.visible,
		"investigation opens a bubble and locks movement")
	if monologue == null or not player.is_playing_monologue():
		return
	check(expected in monologue.bubble.text_label.get_parsed_text() and monologue.bubble.name_label.text == level.future_speaker,
		"the active character speaks the blueprint line")
	if check_controls:
		check(not monologue.revealed, "the monologue starts with a typewriter reveal")
		await switch()
		check(not level.in_past and player.is_playing_monologue(), "world-switch input does not interrupt the line")
		await use()
		check(monologue.revealed and player.is_playing_monologue(), "E reveals the current line before closing")
		key(KEY_ENTER)
	else:
		key(KEY_ESCAPE)
	await settle()
	check(not player.is_playing_monologue() and not player.movement_locked and level.walk_panel.visible,
		"closing the monologue returns control")


func ferry() -> void:
	var crossing = level.goal_module
	var landing = crossing.landing
	var right_float: Node3D = crossing.get_node("EastFloat")
	var west_float: Node3D = crossing.get_node("WestFloat")
	var water: Node3D = crossing.get_node("Water")
	check(not landing.built and is_equal_approx(right_float.position.y, 1.10), "modern starts at high water without a landing")
	await use()
	check(level.replay == crossing, "shore opens the shared water history panel")
	level.slider.value = 0.45
	await settle()
	check(right_float.position.y > 0.2 and right_float.position.y < 0.9 and is_equal_approx(right_float.position.y, west_float.position.y),
		"water and floats pass through intermediate heights")
	check(is_equal_approx(water.position.y + water.scale.y * 0.5, right_float.position.y - .2675) and
		is_equal_approx(water.position.y - water.scale.y * 0.5, -2.16), "the water surface tracks the floats while its base stays at the channel bed")
	key(KEY_ESCAPE)
	await settle()
	check(level.replay == null and is_equal_approx(right_float.position.y, 1.1), "cancel restores the prior water level")
	await walk(-2.24, .86, "", 60)
	check(level.future_player.position.x < -3.10 and level.future_player.position.y < 0.09,
		"modern cannot walk onto a high float from the lower bank")
	await walk(-4.11, 2.86, "reach the unbridged river edge")
	await walk(-2.05, 2.86, "", 125)
	await settle(52)
	check(not level.complete and "回到本时代" in level.message.text and level.future_player.position.x < -3.15,
		"falling in the river returns the player to shore without finishing")
	await walk(-4.20, .86, "return to the water gauge")
	await switch()
	await walk(-3.86, -2.49, "past player reaches the works access")
	await walk(-.005, -2.46, "past player walks along temporary works access")
	await use()
	check(landing.built and landing.masonry.visible, "past construction creates the reusable stone landing")
	await switch()
	await use()
	check(level.replay == crossing, "reach the same shore when switching back")
	level.slider.value = .12
	level.record_button.pressed.emit()
	await settle()
	check(crossing.chose_low and is_zero_approx(west_float.position.y), "low historical point aligns the west float")
	await walk(0, .86, "cross west float onto the lower landing")
	check(absf(level.future_player.position.y) < .10, "lower landing is at the height of the west float")
	await walk(0, -1.49, "climb to the top of the stone landing")
	check(absf(level.future_player.position.y - 1.10) < .07, "stairs really connect the two landing elevations")
	await use()
	check(level.replay == crossing and crossing.reached_relay, "second history access is actually reached on the landing")
	level.slider.value = .88
	level.record_button.pressed.emit()
	await settle()
	check(crossing.chose_high_at_relay and is_equal_approx(right_float.position.y, 1.1), "high water aligns the upper float")
	await walk(4.32, -1.79, "cross upper float to east bank")
	await walk(5.23, -1.14, "finish at the east riverbank")
