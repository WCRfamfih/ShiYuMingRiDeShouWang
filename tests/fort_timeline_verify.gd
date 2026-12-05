extends SceneTree

const Lab := preload("res://scripts/modern/modern_time_lab.gd")
const HistoryObject := preload("res://scripts/fort/timeline_object.gd")
const Actions := [&"move_left", &"move_right", &"move_up", &"move_down"]
const Course := "res://scenes/fort/playtest.tscn"

var lab: Lab
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	change_scene_to_file(Course)
	await ticks(12)
	lab = current_scene as Lab
	check(lab != null and lab.rooms.get_child_count() == 4, "Four scene instances run in route order")
	if lab == null:
		quit(1)
		return
	await verify_camera()
	await capture("01-east-gate")
	await walk_to(Vector2(-0.47, 2.10))
	await ticks(28)
	check(lab.player.is_on_floor() and at().y < -2.1, "Unrepaired walkway drops player to the lower observation point")
	var bridge := object_named("临时便道")
	check(bridge != null and bridge.phase == 2, "Walkway begins with storm damage")
	check_motion(bridge, "连续历史/已铺木板11", 0.16, 0.20, "A walkway board travels into place within the same construction phase")
	check_motion(bridge, "连续历史/嵌合支脚", 0.62, 0.70, "A support loosens before the deck's collision is removed")
	check_motion(bridge, "连续历史/已铺木板7", 0.77, 0.83, "Detached boards turn and fall within the same damage phase")
	check_span_clearance(bridge, "已铺木板", Vector2(-1.88, 1.875), -2.2)
	check(await seek_with_e(0.18, true), "Interact with the walkway from the lower path")
	check(bridge.phase == 0 and bridge.poses[1].process_mode == Node.PROCESS_MODE_DISABLED, "Earlier incomplete walkway does not restore the span")
	check(await seek_with_e(0.51) and bridge.phase == 1, "Completed history restores working supports and the walk surface")
	await rewind(0)
	check(lab.mode == Lab.Mode.WALK and bridge.phase == 1, "Personal rewind keeps the reconstructed walkway")
	await walk_to(Vector2(7.2, 0))
	check(lab.mode == Lab.Mode.COMPLETE and at().y > -0.1, "Cross the reconstructed walkway at the upper height")

	await advance(1)
	await capture("02-lane")
	await walk_to(Vector2(-0.96, 1.88))
	check(at().x < -0.72, "Collapsed canopy blocks the upper lane")
	await walk_to(Vector2(-6.9, 1.44))
	await walk_to(Vector2(-6.9, -2.21))
	await walk_to(Vector2(-0.14, -2.21))
	var canopy := object_named("半塌雨棚")
	check_motion(canopy, "连续历史/垂帘3", 0.33, 0.38, "Canopy cloth moves during the tear")
	check_canopy_clearance(canopy)
	check(at().y < -1.0 and await seek_with_e(0.55) and canopy.phase == 1, "Side lane reaches the canopy's torn-before-collapse window")
	await rewind(0)
	check(lab.mode == Lab.Mode.WALK and canopy.phase == 1, "Canopy keeps the selected window through a personal rewind")
	await walk_to(Vector2(-3.2, 1.88))
	await walk_to(Vector2(7.25, 1.88))
	check(lab.mode == Lab.Mode.COMPLETE, "Can walk through the canopy during the recovered window")

	await advance(2)
	await capture("03-canal")
	var water := object_named("水位与浮台")
	var plank := object_named("损坏的检修跨板")
	check_motion(water, "连续历史/水面", 0.23, 0.29, "Water rises during the same historical phase")
	check_motion(water, "连续历史/浮台/浮台承重面", 0.23, 0.29, "The pontoon's surface collision follows its animated height")
	check_motion(plank, "连续历史/固定板面5", 0.74, 0.82, "Crossing plank pieces move after the break")
	check_span_clearance(plank, "固定板面", Vector2(-1.445, 1.50), -1.535)
	check(water.phase == 2, "Current water begins at the post-storm level")
	await walk_to(Vector2(-5.72, -2.28))
	check(await seek_with_e(0.48) and water.phase == 1, "Near bank observation restores the historical flood crossing")
	await walk_to(Vector2(0.42, -1.43))
	check(lab.player.is_on_floor() and at().x > 0.24 and at().y > -0.1, "High-water pontoon makes the upper crossing")
	var remembered := lab.history.last_sample()
	await walk_to(Vector2(-0.06, -4.04))
	check(lab.player.is_on_floor() and at().y < -1.0, "Reach the observation platform below the quay")
	check(await seek_with_e(0.18) and water.phase == 0, "Recover low water at an earlier date")
	await walk_to(Vector2(1.42, -3.44))
	check(await seek_with_e(0.52, true) and plank.phase == 1, "Recover the later intact crossing board")
	check(water.phase == 0 and plank.phase == 1, "Two independently controlled objects retain different historical phases")
	await rewind(remembered)
	check(lab.mode == Lab.Mode.WALK and at().y > -0.1, "Return to the fixed quay after the objects change")
	await walk_to(Vector2(0.42, 1.58))
	await ticks(22)
	check(lab.player.is_on_floor() and at().y < -1.3, "Low water exposes a walkable lower path")
	await walk_to(Vector2(7.45, 1.61))
	check(lab.mode == Lab.Mode.COMPLETE and water.phase == 0 and plank.phase == 1, "Cross using the combined two-date state")

	await advance(3)
	await capture("04-hall")
	await walk_to(Vector2(-1.35, 0.66))
	var chart := object_named("旧检修图")
	var paper: MeshInstance3D = chart.get_node("水渍/图纸")
	for moment in [0.23, 0.46, 0.31, 0.23]:
		chart.seek(moment)
		check(is_equal_approx(paper.get_instance_shader_parameter("history"), moment),
			"Ink diffusion follows the selected time in either direction")
	chart.inspect_exit()
	check(lab.mode == Lab.Mode.WALK and not chart.is_satisfied(), "Checking the route first cannot open the exit")
	await press(KEY_E)
	check(lab.mode == Lab.Mode.OBJECT, "Open the inspection map from the forecourt")
	var start_time := chart.time
	var actor_position := at()
	await press(KEY_A)
	check(chart.time < start_time, "A nudges the history backward")
	var tapped := chart.time
	Input.action_press("move_right")
	await ticks(28)
	Input.action_release("move_right")
	check(chart.time > tapped + 0.03 and at().is_equal_approx(actor_position),
		"Holding right turns the dial without moving the character")
	var held := chart.time
	await pad(JOY_BUTTON_DPAD_LEFT)
	check(chart.time < held and is_equal_approx(lab.hud._dial.progress, chart.time),
		"The controller updates the same clock and object history")
	for moment in [0.1, 0.92, 0.53]:
		lab.hud.seek_time(moment)
	check(lab.hud.timeline_confirm.disabled, "Wet ink cannot be copied")
	lab.continue_timeline()
	check(chart.route_rubbing.is_empty() and chart.door_rubbing.is_empty(), "Scrubbing and confirming wet ink leave no record")
	lab.hud.seek_time(0.92)
	await pad(JOY_BUTTON_A)
	check(lab.mode == Lab.Mode.OBJECT and chart.door_rubbing == "07" and lab.hud.timeline_confirm.disabled,
		"The controller takes the later rubbing once and preserves its leading zero")
	await pad(JOY_BUTTON_B)
	chart.inspect_exit()
	check(lab.mode == Lab.Mode.WALK and not chart.is_satisfied(), "A single rubbing survives closing the map but cannot open the exit")
	await press(KEY_E)
	lab.hud.seek_time(0.1)
	await press(KEY_E)
	check(chart.route_rubbing == "B" and lab.mode == Lab.Mode.WALK and not chart.is_satisfied(),
		"Taking both rubbings in reverse order still requires visiting the checkpoint")
	await walk_to(Vector2(2.65, 1.21))
	await pad(JOY_BUTTON_A)
	check(chart.is_satisfied() and lab.mode == Lab.Mode.WALK, "Present both rubbings at the checkpoint with one controller press")
	await walk_to(Vector2(6.92, 1.38))
	check(lab.mode == Lab.Mode.COMPLETE and lab.cleared.all(func(value: bool) -> bool: return value), "All four rooms can be completed in order")
	await reuse()
	print("FORT_TIMELINE failures=", failures)
	quit(int(failures > 0))


func pad(button: JoyButton) -> void:
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		root.push_input(event, true)
		await ticks(2)


func check_motion(object: HistoryObject, path: NodePath, earlier: float, later: float, label: String) -> void:
	var piece := object.get_node_or_null(path) as Node3D
	if piece == null or object.history_animation == null:
		check(false, label)
		return
	var original_time := object.time
	object.seek(earlier)
	var previous := piece.global_transform
	var phase_at_start := object.phase
	object.seek(later)
	var changed := not piece.global_transform.is_equal_approx(previous) and object.phase == phase_at_start
	object.seek(earlier)
	check(changed and piece.global_transform.is_equal_approx(previous), label + " and reverses to the same pose")
	object.seek(original_time)


func check_span_clearance(object: HistoryObject, board_prefix: String, banks: Vector2, bottom: float) -> void:
	var original_time := object.time
	var clear := true
	for frame in 1001:
		object.seek(frame / 1000.0)
		var boards: Array[AABB] = []
		var beams: Array[AABB] = []
		for piece in object.get_node("连续历史").get_children():
			if not piece is MeshInstance3D:
				continue
			var bounds: AABB = piece.transform * piece.get_aabb()
			if bounds.position.y < bottom - 0.018:
				clear = false
			if bounds.position.y < -0.022 and (bounds.position.x < banks.x - 0.018 or bounds.end.x > banks.y + 0.018):
				clear = false
			if String(piece.name).begins_with(board_prefix):
				boards.append(bounds)
			elif String(piece.name).begins_with("纵梁"):
				beams.append(bounds)
		for beam in beams:
			for board in boards:
				var overlap := beam.intersection(board).size
				if minf(overlap.x, minf(overlap.y, overlap.z)) > 0.032:
					clear = false
		if not clear:
			break
	object.seek(original_time)
	check(clear, object.title + " clears the banks, floor and deck across 1001 samples")


func check_canopy_clearance(object: HistoryObject) -> void:
	var original_time := object.time
	var roof := object.get_node("连续历史/篷顶") as MeshInstance3D
	var posts := [object.get_node("连续历史/竹木撑杆"), object.get_node("连续历史/竹木撑杆2")]
	var clear := true
	for frame in 301:
		object.seek(frame / 300.0)
		var roof_bounds: AABB = roof.transform * roof.get_aabb()
		for post in posts:
			var post_bounds: AABB = post.transform * post.get_aabb()
			var overlap := roof_bounds.intersection(post_bounds).size
			if minf(overlap.x, minf(overlap.y, overlap.z)) > 0.045 and post_bounds.end.y > roof_bounds.end.y + 0.045:
				clear = false
	object.seek(original_time)
	check(clear, "Canopy posts fold away without coming through the roof")


func verify_camera() -> void:
	var camera_start := lab.camera.global_position
	var player_start := lab.player.global_position
	var orientation := lab.camera.global_basis
	check(lab.camera.size < lab.room.camera_size and camera_centers_spawn(), "Fort starts with a closer shot centered on the player")
	var center := root.get_visible_rect().get_center()
	var mouse := InputEventMouseMotion.new()
	mouse.position = center + Vector2(center.x * 0.85, 0.0)
	mouse.relative = Vector2(25, 0)
	root.push_input(mouse, true)
	await ticks(55)
	var pan := lab.camera.global_position - camera_start
	check(pan.dot(orientation.x) > 0.45 and pan.length() < lab.camera.size * 0.11, "Mouse peeks right within the framing limit")

	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_RIGHT_Y
	stick.axis_value = -1.0
	Input.parse_input_event(stick)
	await ticks(55)
	pan = lab.camera.global_position - camera_start
	check(pan.dot(orientation.y) > 0.65 and absf(pan.dot(orientation.x)) < 0.05, "Right stick takes over and peeks up")
	stick.axis_value = -0.1
	Input.parse_input_event(stick)
	await ticks(60)
	check(lab.camera.global_position.distance_to(camera_start) < 0.05 and lab.player.global_position.distance_to(player_start) < 0.03,
		"Stick dead zone recenters without moving the player or restoring the previous mouse offset")
	stick.axis_value = 0.0
	Input.parse_input_event(stick)

	await walk_to(Vector2(-4.4, 0))
	var lag := (lab.player.global_position - player_start) - (lab.camera.global_position - camera_start)
	check(lag.length() > 0.14, "Walking leaves a visible camera lag before it settles")
	await ticks(45)
	var camera_moved := lab.camera.global_position
	check(lab.player.global_position.distance_to(player_start) > 1.5
		and (camera_moved - camera_start).distance_to(lab.player.global_position - player_start) < 0.05
		and lab.camera.global_basis.is_equal_approx(orientation), "Camera follows walking and keeps its view angle")
	await press(KEY_R)
	lab.hud.seek_time(0)
	await ticks(3)
	var remaining := lab.camera.global_position.distance_to(camera_start)
	check(lab.mode == Lab.Mode.REWIND and remaining > 0.05 and remaining < camera_moved.distance_to(camera_start),
		"Camera eases toward the selected rewind sample")
	await ticks(40)
	check(lab.camera.global_position.distance_to(camera_start) < 0.05, "Camera settles on the rewound position")
	lab.load_stage(0)
	await ticks(10)


func camera_centers_spawn() -> bool:
	var position_on_screen := lab.camera.unproject_position(lab.player.global_position + Vector3.UP * 0.9)
	return position_on_screen.distance_to(root.get_visible_rect().get_center()) < 4.0


func reuse() -> void:
	var author := (load("res://scenes/fort/level_template.tscn") as PackedScene).instantiate()
	var room := author.get_node("Rooms/自制模块")
	var layout := (load("res://scenes/fort/layouts/heritage_edge.tscn") as PackedScene).instantiate() as Node3D
	layout.name = "另一种布局"
	layout.position.x = 8.0
	room.add_child(layout)
	layout.owner = author
	author.set_editable_instance(layout, true)
	var prefab := load("res://scenes/fort/mechanisms/torn_canopy.tscn") as PackedScene
	var first := prefab.instantiate() as HistoryObject
	var second := prefab.instantiate() as HistoryObject
	first.name = "同一模板甲"
	second.name = "同一模板乙"
	second.position.x = 3.0
	second.rotation.y = PI / 2.0
	first.interaction_offset = Vector3(-2.0, 0, 0)
	second.interaction_offset = Vector3(0.5, 0, -1.0)
	room.add_child(first)
	first.owner = author
	layout.add_child(second)
	second.owner = author
	var saved := PackedScene.new()
	check(saved.pack(author) == OK, "Authoring template can be saved with two differently placed instances")
	root.add_child(author)
	await process_frame
	author.queue_free()
	await process_frame
	var path := "user://fort_verify_%s.tscn" % OS.get_process_id()
	check(ResourceSaver.save(saved, path) == OK, "Save editable module to disk")
	var reopened := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	check(reopened != null, "Reopen the authored Godot scene")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if reopened == null:
		return
	change_scene_to_packed(reopened)
	await ticks(12)
	lab = current_scene as Lab
	first = lab.room.get_node("同一模板甲") as HistoryObject
	second = lab.room.get_node("另一种布局/同一模板乙") as HistoryObject
	check(first.poses[1] != second.poses[1] and first.is_ancestor_of(first.poses[1])
		and first.is_ancestor_of(first.history_animation) and second.is_ancestor_of(second.history_animation),
		"Instance phases and animation players resolve to local nodes")
	first.seek(0.55)
	check(first.phase == 1 and second.phase == 2 and second.time == 1.0 and is_equal_approx(second.rotation.y, PI / 2.0),
		"Changing one instance leaves the other state and layout intact")
	check(lab.interactions.size() == 2 and lab.interactions[0].position != lab.interactions[1].position, "Both individually positioned observation points register")
	unload_current_scene()
	await ticks(4)


func advance(index: int) -> void:
	if lab.mode == Lab.Mode.COMPLETE:
		lab.hud.next_requested.emit()
	else:
		lab.load_stage(index)
	await ticks(10)
	check(lab.stage_index == index and lab.player.is_on_floor(), "Stage %d starts on walkable ground" % (index + 1))
	check(camera_centers_spawn(), "Stage %d begins with the camera at its own spawn" % (index + 1))


func object_named(title: String) -> HistoryObject:
	return lab.room.find_child(title, true, false) as HistoryObject


func at() -> Vector3:
	return lab.room.to_local(lab.player.global_position)


func seek_with_e(value: float, verify_view: bool = false) -> bool:
	await press(KEY_E)
	if lab.mode != Lab.Mode.OBJECT:
		print("  no timeline at ", at(), ", grounded=", lab.player.is_on_floor())
		return false
	if verify_view:
		await ticks(44)
		var prompts := lab.hud._time_hints.get_global_rect()
		var viewport := root.get_visible_rect()
		var focus: Vector3 = lab.interactions[lab.active_object].preview
		var projection := lab.camera.unproject_position(focus)
		check(not lab.hud._header.visible and prompts.position.x > viewport.size.x * 0.55
			and projection.distance_to(viewport.get_center()) < 8.0 and not prompts.has_point(projection),
			"The corner hints leave the focused mechanism clear")
	lab.hud.seek_time(value)
	await ticks(2)
	lab.hud.timeline_confirm.pressed.emit()
	await ticks(2)
	return lab.mode == Lab.Mode.WALK


func rewind(sample: int) -> void:
	await press(KEY_R)
	if lab.mode == Lab.Mode.REWIND:
		lab.hud.seek_time(sample)
		lab.hud.timeline_confirm.pressed.emit()
		await ticks(4)


func walk_to(target: Vector2) -> void:
	for index in 225:
		var current := at()
		var offset := target - Vector2(current.x, current.z)
		if offset.length() < 0.12 or lab.mode == Lab.Mode.COMPLETE:
			break
		var x := signf(offset.x) if absf(offset.x) > 0.075 else 0.0
		var z := signf(offset.y) if absf(offset.y) > 0.075 else 0.0
		release_keys()
		var horizontal := x - z
		var vertical := x + z
		if absf(horizontal) > 0.0:
			Input.action_press(Actions[1 if horizontal > 0 else 0])
		if absf(vertical) > 0.0:
			Input.action_press(Actions[3 if vertical > 0 else 2])
		await physics_frame
	if lab.mode == Lab.Mode.WALK and target.distance_to(Vector2(at().x, at().z)) > 0.3:
		for index in lab.player.get_slide_collision_count():
			var collision := lab.player.get_slide_collision(index)
			print("  contact: ", collision.get_collider().get_path(), " normal ", collision.get_normal())
	release_keys()
	await ticks(5)
	for frame in 25:
		if lab.player.is_on_floor() or lab.mode == Lab.Mode.COMPLETE:
			break
		await physics_frame


func release_keys() -> void:
	for action in Actions:
		Input.action_release(action)


func press(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	Input.parse_input_event(event)
	await ticks(3)
	event.pressed = false
	Input.parse_input_event(event)


func ticks(count: int) -> void:
	for index in count:
		await physics_frame
	await process_frame


func check(result: bool, label: String) -> void:
	print("PASS " if result else "FAIL ", label)
	if not result:
		failures += 1
		if lab:
			print("  position=", at(), " mode=", lab.mode)


func capture(label: String) -> void:
	var path := OS.get_environment("FORT_CAPTURE_DIR")
	if not path.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(path.path_join(label + ".png")) == OK, "Rendered " + label)
