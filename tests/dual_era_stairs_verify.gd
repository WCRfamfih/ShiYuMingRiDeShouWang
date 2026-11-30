extends SceneTree

const COURTYARD := "res://scenes/fort/dual_era/playtest.tscn"
const MOVEMENT := [&"move_left", &"move_right", &"move_up", &"move_down"]

var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	change_scene_to_file(COURTYARD)
	await scene_changed
	var level = current_scene
	var stair = level.exit_stair
	await settle()
	check(stair.walk_surface.disabled, "The broken stair has no walkable surface")

	level._switch_era()
	await verify_round_trip(level.past_player, level.camera, stair.position.x, "past")
	await verify_round_trip(level.past_player, level.camera, stair.position.x - 0.35, "past, left side")

	stair.support = stair.weak_socket
	level._switch_era()
	await verify_round_trip(level.future_player, level.camera, stair.position.x + 0.35, "restored modern stair")

	stair.support = -1
	stair.set_past(false)
	await settle()
	check(stair.walk_surface.disabled, "Undoing the repair removes the walkable surface")
	print("DUAL_ERA_STAIRS failures=", failures)
	quit(0 if failures == 0 else 1)


func verify_round_trip(player: CharacterBody3D, camera: Camera3D, x: float, era: String) -> void:
	player.restore_timeline_pose(Vector3(x, 2.13, -2.84), "down", false)
	await settle()
	var reached := await walk_to(player, camera, Vector2(x, 0.0))
	check(reached and player.is_on_floor() and absf(player.position.y - 1.27) < 0.12,
		era + " can step down from the platform onto the slope at " + str(player.position))
	reached = await walk_to(player, camera, Vector2(x, 2.83))
	check(reached and player.is_on_floor() and absf(player.position.y) < 0.09,
		era + " can reach the ground from the stairs")
	reached = await walk_to(player, camera, Vector2(x, -2.84))
	check(reached and player.is_on_floor() and absf(player.position.y - 2.1) < 0.06,
		era + " can climb back onto the platform")


func walk_to(player: CharacterBody3D, camera: Camera3D, destination: Vector2) -> bool:
	var camera_x := camera.global_basis.x
	var right := Vector2(camera_x.x, camera_x.z).normalized()
	var down := Vector2(-right.y, right.x)
	var arrived := false
	for frame in range(180):
		var offset := destination - Vector2(player.position.x, player.position.z)
		if offset.length() < 0.09:
			arrived = true
			break
		var direction := offset.normalized() * minf(1.0, offset.length() / 0.34)
		var horizontal := direction.dot(right)
		var vertical := direction.dot(down)
		var strengths := [-horizontal, horizontal, -vertical, vertical]
		for i in MOVEMENT.size():
			if strengths[i] > 0.01:
				Input.action_press(MOVEMENT[i], 0.2 + 0.8 * strengths[i])
			else:
				Input.action_release(MOVEMENT[i])
		await physics_frame
	for action in MOVEMENT:
		Input.action_release(action)
	await settle()
	return arrived


func settle() -> void:
	for i in range(12):
		await physics_frame


func check(condition: bool, label: String) -> void:
	print(("PASS " if condition else "FAIL ") + label)
	if not condition:
		failures += 1
