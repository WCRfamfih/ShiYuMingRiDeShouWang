extends SceneTree

# Run with the original Windows Godot editor (which has the Rigby runtime).
# Each clip keeps its origin so switching poses never moves the actor's feet.
const OUT := "res://tools/dora/overlay/assets/character/frames"
const FPS := 15.0
const IDLE := "呼吸待机"
const WALK := "走路循环"
const BLINK := "眨眼"
const READ := "坐姿读信"
const UP := "抬头"
const DOWN := "低头"
var failed := false

func _initialize() -> void:
	bake.call_deferred()

func bake() -> void:
	root.size = Vector2i(96, 96)
	for id in ["lin","shen","npc","scout"]:
		var base: String = "res://assets/character/scout" if id == "scout" else "res://assets/character/story/runtime/" + str(id)
		var skins: Array = ["villager","guard","zhou_cheng","villager_teal","base"] if id == "npc" else [""]
		for skin in skins:
			var name_key: String = id if str(skin).is_empty() else id + "_" + skin
			var doc := {}
			for mask in ([false] if id == "scout" else [false,true]):
				var rig := RigbySkeleton2D.new()
				rig.skeleton_file = base + ".json"
				rig.atlas_file = base + ("_material.atlas" if mask else ".atlas")
				if skin != "":
					rig.skin = skin
				rig.playing = false
				var view := SubViewport.new()
				view.transparent_bg = true
				view.disable_3d = true
				view.size = Vector2i(400, 450)
				view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
				root.add_child(view)
				view.add_child(rig)
				rig.scale = Vector2.ONE * (0.8 if id == "scout" else 0.46)
				rig.position = Vector2(200,410)
				await process_frame
				if not rig.get_load_error().is_empty():
					printerr(rig.get_load_error())
					quit(1)
					return
				for clip in rig.get_animation_names():
					if id != "scout" and clip not in [IDLE,WALK,BLINK,READ,UP,DOWN]:
						continue
					var key := String(clip)
					var info: Dictionary = await bake_clip(view, rig, name_key, key, mask)
					if not doc.has(key):
						doc[key] = {}
					doc[key]["mask" if mask else "paint"] = info
				view.queue_free()
				await process_frame
			var file := FileAccess.open(OUT + "/" + name_key + ".json", FileAccess.WRITE)
			file.store_string(JSON.stringify(doc))
			file.close()
			print("BAKED ", name_key)
	quit(1 if failed else 0)

func bake_clip(view: SubViewport, rig: RigbySkeleton2D, prefix: String, clip: String, mask: bool) -> Dictionary:
	rig.stop()
	if clip in [BLINK,UP,DOWN]:
		rig.play(IDLE, true, 0.0)
		rig.set_animation_on(1,clip,false,0.0)
	else:
		rig.play(clip,true,0.0)
	var duration := maxf(0.001,rig.get_animation_duration(clip))
	var count := maxi(1,ceili(duration*FPS))
	var images: Array[Image] = []
	var used := Rect2i()
	for i in range(count):
		rig.advance(0.0 if i == 0 else duration / count)
		await process_frame
		await RenderingServer.frame_post_draw
		var img := view.get_texture().get_image()
		var rect := img.get_used_rect()
		if rect.has_area():
			if rect.position.x == 0 or rect.position.y == 0 or rect.end.x == view.size.x or rect.end.y == view.size.y:
				push_error("Capture clipped: %s %s %s" % [prefix, clip, rect])
				failed = true
			used = used.merge(rect) if used.has_area() else rect
		images.append(img)
	if not used.has_area():
		push_error("Empty capture: %s %s" % [prefix,clip])
		failed = true
		return {}
	used = used.grow(2).intersection(Rect2i(Vector2i.ZERO,view.size))
	var cols := ceili(sqrt(count))
	var sheet := Image.create_empty(cols*used.size.x, ceili(float(count)/cols)*used.size.y,false,Image.FORMAT_RGBA8)
	for i in range(count):
		sheet.blit_rect(images[i],used,Vector2i(i%cols,i/cols)*used.size)
	var filename := prefix + "_" + clip + ("_mask" if mask else "") + ".png"
	if sheet.save_png(OUT + "/" + filename) != OK:
		failed = true
	var origin := Vector2(used.position) - rig.position
	return {"file":filename,"cols":cols,"count":count,"duration":duration,"w":used.size.x,"h":used.size.y,"x":origin.x,"y":origin.y,"scale":rig.scale.x}
