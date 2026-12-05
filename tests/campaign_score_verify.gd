extends SceneTree

const CAMPAIGN := "res://scenes/fort/story_campaign.tscn"
const MENU := "res://scenes/main_menu.tscn"
var faults := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		faults += 1
		printerr("FAIL ",message)

func playhead(playback: AudioStreamPlayback) -> int:
	return playback.get_instance_id() if playback else 0

func settle() -> void:
	await create_timer(.70).timeout

func finish_piece(player: AudioStreamPlayer) -> void:
	# Exercise the decoder's finished signal rather than emitting it ourselves.
	var ended := [false]
	var mark_ended := func() -> void: ended[0] = true
	player.finished.connect(mark_ended, CONNECT_ONE_SHOT)
	player.seek(player.stream.get_length() - .24)
	var deadline := Time.get_ticks_msec() + 3500
	while not ended[0] and Time.get_ticks_msec() < deadline:
		await process_frame
	if player.finished.is_connected(mark_ended):
		player.finished.disconnect(mark_ended)
	check(ended[0],"MP3 reached its natural ending")

func run() -> void:
	change_scene_to_file(MENU)
	await scene_changed
	var score = root.get_node("CampaignScore")
	var theme: AudioStreamPlayer = score.get_node("Theme")
	var story: AudioStreamPlayer = score.get_node("Story")
	var future: AudioStreamPlayer = score.get_node("PuzzleMusic/Future")
	var past: AudioStreamPlayer = score.get_node("PuzzleMusic/Past")
	check(theme.playing and not future.playing,"title theme")
	# Exercise the scene handoff without creating a player save slot.
	change_scene_to_file(CAMPAIGN)
	await scene_changed
	var campaign = current_scene
	await settle()
	check(story.playing and story.stream == score.STORY_TRACKS[0] and not theme.playing,"menu hands off to future story")
	story.seek(14.0)
	var first := playhead(story.get_stream_playback())
	campaign._resume_story(1)
	campaign._resume_story(2)
	await process_frame
	check(playhead(story.get_stream_playback()) == first and story.get_playback_position() >= 13.9,"01–03 retain the playhead")
	campaign._resume_puzzle(0)
	await process_frame
	check(playhead(story.get_stream_playback()) == first and not future.playing and not past.playing,"story covers the puzzle entry")
	campaign._resume_story(3)
	await finish_piece(story)
	check(story.stream == score.STORY_TRACKS[1] and not future.playing,"latest context wins at EOF, past story follows future")
	campaign._resume_puzzle(6)
	campaign._current.player.close_monologue()
	# Some levels lock the in-game era switch. Exercise its music input while the pair is waiting.
	score.set_past(true)
	await finish_piece(story)
	await settle()
	check(not story.playing and future.playing and past.playing,"puzzles take over only at EOF")
	check(past.volume_linear > .25 and future.volume_linear < .001,"waiting pair opens in the current era")
	check(absf(past.get_playback_position()-future.get_playback_position()) < .06,"puzzle playheads in sync")
	var pair := playhead(past.get_stream_playback())
	score.set_past(false)
	await create_timer(1.0).timeout
	check(pair == playhead(past.get_stream_playback()) and future.volume_linear > .25 and past.volume_linear < .001,"era swap mixes the live pair")
	campaign._resume_story(4)
	await settle()
	check(story.stream == score.STORY_TRACKS[0] and story.playing and not past.playing,"story 05 takes priority over puzzles")
	story.seek(17.0)
	campaign._resume_story(5)
	await settle()
	check(story.playing and not theme.playing and story.get_playback_position() >= 16.9,"story 06 continues the story cue")
	campaign._resume_puzzle(34)
	await finish_piece(story)
	await settle()
	check(future.playing and not theme.playing,"puzzle 35 uses regular puzzle music")
	campaign._current._advance()
	await root.get_node("LevelTransition").finished
	await settle()
	check(campaign._current.stage_index == 35 and theme.playing and not future.playing,"entering puzzle 36 starts the theme")
	theme.seek(23.0)
	var finale := playhead(theme.get_stream_playback())
	campaign._resume_story(6)
	campaign._resume_story(7)
	check(playhead(theme.get_stream_playback()) == finale and not past.playing and not future.playing,"final puzzles and epilogue share the theme")
	# Same route callback used by the final departure.
	campaign._advance()
	await scene_changed
	check(current_scene.scene_file_path == "res://scenes/fort/credits.tscn" and playhead(theme.get_stream_playback()) == finale,"credits continue the finale theme")
	current_scene._leave()
	await scene_changed
	check(current_scene.scene_file_path == MENU and playhead(theme.get_stream_playback()) == finale and theme.get_playback_position() >= 22.9,"credits return without restarting theme")
	theme.seek(theme.stream.get_length()-.24)
	var loop_playback := playhead(theme.get_stream_playback())
	await settle()
	check(theme.playing and playhead(theme.get_stream_playback()) == loop_playback and theme.get_playback_position() < 2.0,"theme loops naturally across the menu")
	change_scene_to_file(CAMPAIGN)
	await scene_changed
	campaign = current_scene
	check(story.stream == score.STORY_TRACKS[0] and story.playing,"new run resets the alternation")
	campaign._resume_puzzle(35)
	await settle()
	check(theme.playing and not future.playing and not story.playing,"late puzzle checkpoint restores finale")
	campaign._resume_puzzle(0)
	await settle()
	check(future.playing and not theme.playing,"early checkpoint releases finale")
	score.leave_for_whitebox()
	await settle()
	for player in root.find_children("*","AudioStreamPlayer",true,false):
		player.stop()
	current_scene.queue_free()
	for i in 25:
		await process_frame
	print("CAMPAIGN_SCORE failures=",faults)
	quit(int(faults > 0))
