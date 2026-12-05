extends SceneTree

const Campaign := preload("res://scenes/fort/story_campaign.tscn")
const Story := preload("res://scripts/stage/story_level.gd")
const Puzzles := preload("res://scripts/fort/campaign.gd")
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func frames(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func run() -> void:
	var campaign := Campaign.instantiate()
	root.add_child(campaign)
	for index in 3:
		var story = campaign._current
		check(story is Story and campaign._story_index == index, "opening story %d" % (index + 1))
		for step in 180:
			if campaign._current != story:
				break
			story.advance()
			await frames(1)
			if root.get_node("LevelTransition").visible:
				await root.get_node("LevelTransition").finished
	var lab := campaign._current as Puzzles
	if not lab:
		printerr("Did not reach the first puzzle")
		quit(1)
		return
	await frames(3)
	check(lab.stage_index == 0 and lab.player.is_playing_monologue(), "horn conversation leads to the rampart")
	lab.player.close_monologue()
	await frames(35)
	lab.load_stage(0)
	await frames(3)
	check(lab.player.is_playing_monologue() and lab.history.last_sample() == 0, "restart discards the interrupted performance")
	lab.player.close_monologue()
	var started := lab.player.global_position
	var airborne := false
	for i in 200:
		if lab.player.global_position.y < -0.15 and lab.player.global_position.y > -1.30:
			airborne = true
		await frames(1)
		if lab.player.is_playing_monologue():
			break
	check(airborne and lab.player.global_position.y < -1.4 and lab.player.is_playing_monologue(), "visible fall and landing line")
	var landed := lab.player.global_position
	lab.player.close_monologue()
	await frames(4)
	lab._request_rewind()
	lab.hud.seek_time(0.0)
	lab._cancel()
	check(lab.player.global_position.distance_to(landed) < 0.05 and not lab.room.can_finish(), "cancel returns to the foot of the wall")
	lab._request_rewind()
	lab.hud.seek_time(8.0)
	lab.continue_timeline()
	await frames(4)
	check(lab.player.global_position.distance_to(started) < 0.08 and lab.room.can_finish() and lab.mode == lab.Mode.WALK, "rewinding the recorded performance returns control on the upper walk")
	lab.player.close_monologue()
	var goal := lab._exit
	check(goal.distance_to(started) > 6.0 and goal.x < -4.3, "finish is in the outgoing lane")
	# On the fixed camera, screen-left and screen-up together walk west.
	Input.action_press("move_left")
	Input.action_press("move_up")
	for i in 190:
		await frames(1)
		if lab.mode == lab.Mode.COMPLETE:
			break
	Input.action_release("move_left")
	Input.action_release("move_up")
	check(lab.mode == lab.Mode.COMPLETE and lab.player.global_position.distance_to(goal) < 1.3, "walk to the exit over the junction floor")
	print("RAMPART_SLIP failures=", failures)
	for node in root.find_children("*", "AudioStreamPlayer", true, false):
		node.stop()
	for i in 12:
		OS.delay_msec(20)
		await process_frame
	campaign.queue_free()
	await frames(4)
	quit(int(failures > 0))
