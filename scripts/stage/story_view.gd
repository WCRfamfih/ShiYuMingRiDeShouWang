extends HBoxContainer

const INK := Color("#101b25")
const CAMERA_OFFSET := Vector3(15, 15, 15)
const DEFAULT_SIZE := 10.5
const Actor := preload("res://scripts/stage/story_actor.gd")
const PROLOGUE := "res://scenes/fort/stage/prologue.tscn"
const WEATHER := """
shader_type canvas_item;
uniform float rain = 0.0;
void fragment() {
	vec2 px = FRAGCOORD.xy;
	float drops = 0.0;
	for (int i = 0; i < 2; ++i) {
		float layer = float(i);
		float column = floor((px.x + px.y * 0.13) / (11.0 + 8.0 * layer));
		float seed = fract(sin(column * 5.31 + layer * 81.3) * 4375.1);
		float period = 103.0 + 137.0 * seed;
		float trail = mod(px.y - TIME * (440.0 + seed * 110.0) + seed * 811.0, period);
		float dx = abs(mod(px.x + px.y * 0.13, 11.0 + 8.0 * layer) - (4.0 + seed * 6.0));
		drops += (1.0 - smoothstep(0.0, 0.85, dx)) * (1.0 - smoothstep(0.0, 10.0 + 9.0 * seed, trail)) * step(0.49, seed);
	}
	COLOR = vec4(vec3(0.71, 0.80, 0.86), min(drops, 1.0) * rain * 0.34);
}
"""

var _panels: Array[Control] = []
var _paths: Array[String] = ["", ""]
var _views: Array[SubViewport] = []
var _cameras: Array[Camera3D] = []
var _sets: Array[Node3D] = [null, null]
var _frames: Array[String] = ["Wide", "Wide"]
var _actors: Array[Array] = [[], []]
var _images: Array[TextureRect] = []
var _looks: Array[Tween] = [null, null]
var _flash: ColorRect
var _rain_panels: Array[ColorRect] = []
var _rain_active := false
var _shade: ColorRect
var _lighting: Tween
var _movement: Tween
var _active := Color.WHITE
var _dim := Color("#c3ccd2")


func _ready() -> void:
	add_theme_constant_override("separation", 4)
	for _side in 2:
		var panel := Control.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.clip_contents = true
		add_child(panel)
		_panels.append(panel)
		var container := TextureRect.new()
		container.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		container.stretch_mode = TextureRect.STRETCH_SCALE
		container.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(container)
		container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var view := SubViewport.new()
		view.own_world_3d = true
		# Geometry and alpha-cut puppets move independently of one another.
		# Multisampling keeps their edges stable during the orthographic pans.
		view.use_taa = false
		view.msaa_3d = Viewport.MSAA_4X
		view.positional_shadow_atlas_size = 2048
		view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
		container.add_child(view)
		get_node("/root/RenderBudget").register_world_view(view)
		container.texture = view.get_texture()
		_views.append(view)
		panel.resized.connect(_resize_views, CONNECT_DEFERRED)
		var camera := Camera3D.new()
		camera.name = "OverheadCamera"
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.far = 240.0
		view.add_child(camera)
		camera.position = CAMERA_OFFSET
		camera.look_at(Vector3.ZERO, Vector3.UP)
		_cameras.append(camera)
		var image := TextureRect.new()
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(image)
		image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_images.append(image)
	_panels[1].hide()
	get_viewport().size_changed.connect(_resize_views, CONNECT_DEFERRED)
	_resize_views.call_deferred()


func _resize_views() -> void:
	if not is_inside_tree():
		return
	# Canvas items are laid out in design pixels. Render each panel at its
	# physical display size, including when the window changes monitors.
	for side in _views.size():
		var panel := _panels[side]
		var to_window := get_viewport().get_final_transform() * panel.get_global_transform_with_canvas()
		var pixels := panel.size * to_window.get_scale().abs()
		_views[side].size = Vector2i(pixels.round()).max(Vector2i(2, 2))


func attach_effects(root: Control) -> void:
	_flash = ColorRect.new()
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(0.71, 0.80, 0.86, 0.0)
	var shader := Shader.new()
	shader.code = WEATHER
	for panel in _panels:
		var rain := ColorRect.new()
		rain.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var material := ShaderMaterial.new()
		material.shader = shader
		material.set_shader_parameter("rain", 1.0)
		rain.material = material
		panel.add_child(rain)
		rain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		rain.hide()
		_rain_panels.append(rain)
	root.add_child(_flash)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade = ColorRect.new()
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.color = Color(INK, 0.0)
	root.add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func stage(left: String, right: String = "", frame := "", second_frame := "", zoom := 1.0) -> void:
	var left_changed := _show(0, left)
	var right_changed := _show(1, right)
	_panels[1].visible = not right.is_empty()
	_update_rain()
	if _sets[0] and _sets[0].has_meta("past_era"):
		var past := bool(_sets[0].get_meta("past_era"))
		var banner := get_node("/root/EraBanner")
		if _sets[1] and _sets[1].get_meta("past_era", past) != past:
			banner.clear()
		else:
			banner.enter(past)
	focus_side(-1)
	if left_changed or not frame.is_empty() or zoom != 1.0:
		_frame(0, frame, zoom, left_changed)
	if right_changed or not second_frame.is_empty():
		_frame(1, second_frame, 1.0, right_changed)


func clip(name: String, finish := false) -> void:
	if name.is_empty():
		return
	var timeline := _views[0].find_child("演出时间线", true, false) as AnimationPlayer
	if timeline == null or not timeline.has_animation(name):
		return
	if timeline.current_animation != name:
		timeline.play(name)
		timeline.advance(0.0)
	if finish:
		timeline.seek(timeline.get_animation(name).length, true)
		timeline.pause()


func step_traveler(distance: float) -> void:
	var traveler := _views[0].find_child("Traveler", true, false) as Node3D
	if traveler == null or is_zero_approx(distance):
		return
	if _movement:
		_movement.kill()
	traveler.set("walk_amount", 0.65)
	_movement = create_tween()
	_movement.tween_property(traveler, "position:x", traveler.position.x + distance, 0.95)
	_movement.tween_callback(traveler.set.bind("walk_amount", 0.0))


func say(speaker: String) -> bool:
	var on_set := false
	for cast in _actors:
		for actor: Actor in cast:
			actor.say(speaker)
			on_set = on_set or actor.speaker_name == speaker
	return on_set


func actor_leaves(speaker: String) -> void:
	if speaker.is_empty():
		return
	for cast in _actors:
		for actor: Actor in cast:
			if actor.speaker_name == speaker:
				actor.hide()


func focus_side(side: int) -> void:
	for i in _panels.size():
		_panels[i].modulate = _active if not _panels[1].visible or side < 0 or side == i else _dim


func effect(kind: String) -> void:
	if kind in ["clear", "dim", "black", "dawn"]:
		if _lighting:
			_lighting.kill()
		_shade.color = Color(INK, 0.0)
	match kind:
		"rain":
			_rain_active = true
			_update_rain()
		"clear":
			_rain_active = false
			_update_rain()
		"flash":
			_flash.color.a = 0.46
			create_tween().tween_property(_flash, "color:a", 0.0, 0.65)
		"dim":
			_shade.color.a = 0.72
			_lighting = create_tween()
			_lighting.tween_property(_shade, "color:a", 0.0, 0.85)
		"black":
			_lighting = create_tween()
			_lighting.tween_property(_shade, "color:a", 1.0, 0.36)
		"dawn":
			_shade.color = Color("#ffe0b300")
			_lighting = create_tween()
			_lighting.set_parallel()
			_lighting.tween_property(_shade, "color:a", 0.055, 1.45)
			var stage_set := _sets[0]
			if stage_set:
				var key := stage_set.get_node_or_null("KeyLight") as DirectionalLight3D
				var world := stage_set.get_node_or_null("Environment") as WorldEnvironment
				if key and world:
					world.environment = world.environment.duplicate()
					_lighting.tween_property(key, "light_color", Color("#ffcf9f"), 1.45)
					_lighting.tween_property(key, "light_energy", 1.28, 1.45)
					_lighting.tween_property(key, "rotation", Vector3(-0.37, -0.92, 0.0), 1.45)
					_lighting.tween_property(world.environment, "ambient_light_color", Color("#bab8c4"), 1.45)


func _update_rain() -> void:
	for side in _rain_panels.size():
		_rain_panels[side].visible = _rain_active and side == int(_panels[1].visible)


static func texture(resource: String) -> Texture2D:
	if ResourceLoader.exists(resource, "Texture2D"):
		return load(resource) as Texture2D
	if FileAccess.file_exists(resource) and resource.get_extension().to_lower() in ["png", "jpg", "jpeg", "webp"]:
		var image := Image.load_from_file(resource)
		if image and not image.is_empty():
			return ImageTexture.create_from_image(image)
	return null


func _show(side: int, path: String) -> bool:
	if _paths[side] == path:
		return false
	_paths[side] = path
	if _looks[side]:
		_looks[side].kill()
	if side == 0 and _movement:
		_movement.kill()
	var view := _views[side]
	if is_instance_valid(_sets[side]):
		view.remove_child(_sets[side])
		_sets[side].queue_free()
		_sets[side] = null
	_frames[side] = "Wide"
	_actors[side].clear()
	var image := _images[side]
	image.texture = null
	image.hide()
	view.get_parent().hide()
	if path.is_empty() or not path.begins_with("res://"):
		return true
	if path.ends_with(".tscn") and ResourceLoader.exists(path, "PackedScene"):
		var packed := load(path) as PackedScene
		var instance := packed.instantiate()
		if not instance is Node3D:
			instance.free()
			return true
		if path == PROLOGUE:
			instance.set_script(null)
			instance.get_node("对白").free()
		view.add_child(instance)
		_sets[side] = instance
		_actors[side] = instance.find_children("*", "Node3D", true, false).filter(func(node: Node) -> bool: return node is Actor)
		_cameras[side].make_current()
		view.get_parent().show()
	else:
		image.texture = texture(path)
		image.visible = image.texture != null
	return true


func _frame(side: int, name: String, zoom: float, immediate: bool) -> void:
	var set := _sets[side]
	if not is_instance_valid(set):
		return
	if not name.is_empty():
		_frames[side] = name
	var framing := set.get_node_or_null("Framing/" + _frames[side]) as Marker3D
	if framing == null:
		framing = set.get_node_or_null("Framing/Wide") as Marker3D
	var center := framing.global_position if framing else set.global_position
	var view_size := float(framing.get_meta("view_size", DEFAULT_SIZE)) if framing else DEFAULT_SIZE
	var camera := _cameras[side]
	var position := center + CAMERA_OFFSET
	var target_size := view_size * clampf(zoom, 0.75, 1.30)
	if _looks[side]:
		_looks[side].kill()
	if immediate:
		camera.position = position
		camera.size = target_size
	else:
		_looks[side] = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		_looks[side].tween_property(camera, "position", position, 0.7)
		_looks[side].tween_property(camera, "size", target_size, 0.7)
