extends SceneTree

const Campaign := preload("res://scenes/fort/story_campaign.tscn")
const Story := preload("res://scripts/stage/story_level.gd")
const Puzzles := preload("res://scripts/fort/campaign.gd")
const AFTER := [0, 0, 0, 5, 15, 27, 36, 36]
const BOOK_LEVELS := [12, 15, 24, 28, 30, 34, 35, 36]
var faults := 0


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	if not condition:
		printerr("FAIL ", message)
		faults += 1


func run() -> void:
	var campaign := Campaign.instantiate()
	root.add_child(campaign)
	var stories := 0
	var puzzles := 0
	var previous_junction := ""
	var saw_brick_dialogue := false
	while stories < AFTER.size():
		var story := campaign._current as Story
		if story:
			check(story.after_puzzle == puzzles and puzzles == AFTER[stories], "story order %d" % stories)
			for step in 250:
				if story._phase == Story.Phase.END:
					break
				if story._phase == Story.Phase.LINE and story._bubble.visible:
					check(story._portrait.visible == story.LEAD_PORTRAITS.has(story._speaker), "dedicated portrait for " + story._speaker)
					if stories == 0 and story._view._frames[0] == "Brick" and story._speaker == "周成":
						var gate := story._view._sets[0]
						check(gate.get("past") == true and gate.get("night") == 1.0, "past gate at night")
						check(gate.has_node("ToadBrick") and gate.has_node("Shen") and gate.has_node("Zhou"), "brick scene cast and prop")
						saw_brick_dialogue = true
				story.advance()
				await process_frame
			check(story._phase == Story.Phase.END, "story reaches its departure")
			stories += 1
			if stories == AFTER.size():
				check(story.final_story and story._returned and not story._button.visible, "final story departs automatically")
				break
			check(story._button.text == story.departure_prompt and not story.departure_prompt.is_empty(), "authored story departure")
			story.advance()
			await root.get_node("LevelTransition").finished
			continue
		var lab := campaign._current as Puzzles
		if not lab or puzzles >= 36:
			check(false, "unexpected campaign route")
			break
		await process_frame
		var level := lab.room as Puzzles.Level
		puzzles += 1
		check(lab.stage_index + 1 == puzzles, "puzzle order %d" % puzzles)
		var exit_art := level.exit_point.get_node_or_null("地标") as Node3D
		check(exit_art != null and exit_art.scene_file_path.ends_with("/exit_landmark.tscn"), "exit model %d" % puzzles)
		for marker in level.get_node("Markers").get_children():
			if marker.name.ends_with("下方检修台"):
				var maintenance_art := marker.get_node_or_null("地标") as Node3D
				check(maintenance_art != null and maintenance_art.scene_file_path.ends_with("/maintenance_landmark.tscn"), "maintenance model %d" % puzzles)
		var approach := level.get_node("Connections/Approach/Passage")
		var departure := level.get_node("Connections/Departure/Passage")
		check(puzzles == 1 or approach.scene_file_path == previous_junction, "continuous junction %d" % puzzles)
		previous_junction = departure.scene_file_path
		check(not level.departure_prompt.is_empty(), "destination %d" % puzzles)
		lab.player.close_monologue()
		var book := level.missing_book()
		check((book != null) == (puzzles in BOOK_LEVELS), "book pickup in puzzle %d" % puzzles)
		if book:
			await collect_required_book(lab, book)
		if puzzles == 1:
			# The slip and required rewind are exercised by rampart_slip_verify.
			lab.player.global_position = lab._exit
			lab.mode = lab.Mode.COMPLETE
			lab._freeze_player()
			lab._show_completion()
		else:
			if puzzles == 8:
				lab._switch_era()
				lab.player.restore_timeline_pose(lab._exit, "down", false)
				for frame in 12:
					await physics_frame
				check(not lab._at_exit() and lab.mode == lab.Mode.WALK, "past actor cannot finish at the exit")
				lab._switch_era()
			lab.player.restore_timeline_pose(lab._exit + Vector3.UP * 0.02, "down", false)
			for frame in 24:
				await physics_frame
				if lab.mode == lab.Mode.COMPLETE:
					break
			check(lab.mode == lab.Mode.COMPLETE and lab.cleared[puzzles - 1], "arrival clears puzzle %d" % puzzles)
		if puzzles in [5, 15, 27, 36]:
			check(lab.player.is_playing_monologue() and lab._departure_landmark != null, "authored exit beat %d" % puzzles)
			check(not lab.hud._result.visible, "no duplicate confirmation")
			if lab._departure_landmark:
				var angle := lab.camera.global_basis
				for frame in 55:
					await process_frame
				var safe_frame := root.get_visible_rect().grow(-22.0)
				for point: Vector3 in [lab.player.global_position + Vector3.UP, lab._departure_landmark.global_position + Vector3.UP]:
					check(safe_frame.has_point(lab.camera.unproject_position(point)), "exit composition %d" % puzzles)
				check(lab.camera.global_basis.is_equal_approx(angle), "fixed camera orientation")
			if puzzles == 5:
				lab.load_stage(4)
				await process_frame
				check(campaign._current == lab and lab.stage_index == 4, "restart cancels departure")
				lab.player.close_monologue()
				lab.mode = lab.Mode.COMPLETE
				lab._show_completion()
			lab.player.close_monologue()
		else:
			check(not lab.hud._result.visible and root.get_node("LevelTransition").visible, "exit starts transition automatically %d" % puzzles)
		await root.get_node("LevelTransition").finished
	check(stories == 8 and puzzles == 36, "all steps")
	check(saw_brick_dialogue, "Zhou speaks at the brick in the opening story")
	print("CAMPAIGN_HANDOFFS stories=%d puzzles=%d failures=%d" % [stories, puzzles, faults])
	for audio in root.find_children("*", "AudioStreamPlayer", true, false):
		audio.stop()
	campaign.queue_free()
	for frame in 16:
		OS.delay_msec(15)
		await process_frame
	quit(int(faults > 0))


func collect_required_book(lab: Puzzles, book: Puzzles.Level.EvidenceCache) -> void:
	lab.player.restore_timeline_pose(lab._exit + Vector3.UP * 0.02, "down", false)
	for frame in 12:
		await physics_frame
	check(lab._at_exit() and lab.mode == lab.Mode.WALK and lab.hud._nearby.is_visible_in_tree()
		and book.object_name in lab.hud._nearby.text, "missing book blocks exit with pickup hint")
	lab._switch_era()
	await use_at(lab, book.pickup.global_position)
	check(book.carrying and not lab.room.can_finish(), "past pickup alone cannot clear")
	await use_at(lab, book.slots[book.safe_slot].global_position)
	check(book.selected == book.safe_slot and not lab.room.can_finish(), "safe storage alone cannot clear")
	lab._switch_era()
	await use_at(lab, book.slots[book.safe_slot].global_position)
	check(lab.player == lab.present_player and book.retrieved and lab.room.can_finish(), "modern retrieval unlocks exit")


func use_at(lab: Puzzles, point: Vector3) -> void:
	lab.player.restore_timeline_pose(point + Vector3.UP * 0.02, "down", false)
	for frame in 12:
		await physics_frame
	lab._interact()
