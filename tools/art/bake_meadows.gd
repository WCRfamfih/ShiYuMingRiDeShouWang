extends SceneTree
## Rebuild the static foreground batches after moving paths, props or banks.
## godot --path . --script res://tools/art/bake_meadows.gd

const GROUND = preload("res://scenes/fort/campaign/backgrounds/bank_ground.tres")
const PLANTS = [
	preload("res://assets/fort/meadow/bent_grass.res"),
	preload("res://assets/fort/meadow/flowering_verge.res"),
	preload("res://assets/fort/meadow/stone_herbs.res"),
]
const PLOTS = "res://assets/fort/meadow/plots/"
const CELL := 0.92
const TILE := 14.0
const MASK_SCALE := 3.0

func _initialize() -> void:
	if RenderingServer.get_video_adapter_name().is_empty():
		push_error("Use a rendering driver that stores MultiMesh buffers when baking.")
		quit(1)
		return
	for i in range(1,37):
		var level := "%02d" % i
		if not _bake("res://scenes/fort/campaign/levels/"+level+".tscn",level,i):
			quit(1)
			return
	var sets := ["stage/east_gate_set","story_sets/wall_walk","story_sets/sea_watch","stage/menu_quay"]
	for i in sets.size():
		var key: String = sets[i]
		if not _bake("res://scenes/fort/"+key+".tscn",key.get_file(),101+i):
			quit(1)
			return
	quit()

func _bake(path: String, key: String, seed_value: int) -> bool:
	var scene: Node = load(path).instantiate()
	var objects: Array[Dictionary] = []
	_collect(scene,Transform3D.IDENTITY,objects)
	var plot := Node3D.new()
	plot.name = "地被与野石"
	var rng := RandomNumberGenerator.new()
	rng.seed = 514229 + seed_value * 283
	var noise := FastNoiseLite.new()
	noise.seed = 177 + seed_value
	noise.frequency = .31
	var bounds := Rect2()
	var markers := scene.get_node_or_null("Markers")
	if markers:
		for marker: Node in markers.get_children():
			if marker is Node3D:
				var xz := Vector2(marker.position.x,marker.position.z)
				bounds = bounds.expand(xz)
		bounds = bounds.grow(21.0)
	var batches := {}
	for object in objects:
		if object.ground:
			_scatter(object,objects,bounds,rng,noise,batches)
	for tile: Vector3i in batches:
		var transforms: Array = batches[tile]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = PLANTS[tile.z]
		batch.instance_count = transforms.size()
		for i in transforms.size():
			batch.set_instance_transform(i,transforms[i])
		if batch.get_instance_transform(0).basis.determinant() <= 0.0:
			push_error("Rendering driver discarded the baked transforms.")
			plot.free()
			scene.free()
			return false
		var node := MultiMeshInstance3D.new()
		node.name = "%s_%d_%d" % [["草簇","野花","野石"][tile.z],tile.x,tile.y]
		node.position = Vector3(tile.x*TILE,0,tile.y*TILE)
		node.multimesh = batch
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plot.add_child(node)
		node.owner = plot
	var packed := PackedScene.new()
	var result := packed.pack(plot)
	if result == OK and not batches.is_empty():
		result = ResourceSaver.save(packed,PLOTS+key+".scn",ResourceSaver.FLAG_COMPRESS)
	else:
		result = ERR_INVALID_DATA
	print(key," batches ",batches.size()," ",error_string(result))
	plot.free()
	scene.free()
	return result == OK

func _collect(node: Node, parent_frame: Transform3D, objects: Array[Dictionary]) -> void:
	if node.name == &"地被与野石":
		return
	var frame := parent_frame
	if node is Node3D:
		frame = parent_frame * node.transform
	if node is MeshInstance3D and node.mesh:
		var bounds: AABB = frame * node.get_aabb()
		if bounds.size.x > .03 and bounds.size.z > .03:
			objects.append({"node":node,"box":bounds,"frame":frame,
				"ground":node.mesh is BoxMesh and node.get_active_material(0) == GROUND})
	for child in node.get_children():
		_collect(child,frame,objects)

func _footprint(box: AABB) -> Rect2:
	return Rect2(box.position.x,box.position.z,box.size.x,box.size.z)

func _scatter(ground: Dictionary, objects: Array[Dictionary], play_area: Rect2, rng: RandomNumberGenerator, noise: FastNoiseLite, batches: Dictionary) -> void:
	var box: AABB = ground.box
	var area := _footprint(box).grow(-.65)
	if play_area.has_area():
		if ground.node.name == &"对岸滩地":
			# Some U-shaped rooms look back at a bank outside the marker bounds.
			play_area = play_area.merge(Rect2(play_area.position.x,area.position.y,play_area.size.x,17.0))
		area = area.intersection(play_area)
	if not area.has_area():
		return
	# Rasterize foundations, channels, gardens and props in both eras once in the baker.
	var mask := Image.create_empty(ceili(area.size.x*MASK_SCALE)+1,ceili(area.size.y*MASK_SCALE)+1,false,Image.FORMAT_L8)
	mask.fill(Color.BLACK)
	for item in objects:
		var other: AABB = item.box
		if item.node == ground.node or other.position.y > box.end.y+.36 or other.end.y < box.end.y+.006:
			continue
		var overlap := _footprint(other).grow(.50).intersection(area)
		if overlap.has_area():
			var a := Vector2i(((overlap.position-area.position)*MASK_SCALE).floor())
			var b := Vector2i(((overlap.end-area.position)*MASK_SCALE).ceil())
			mask.fill_rect(Rect2i(a,b-a),Color.WHITE)
	var trail: Vector4 = ground.node.get_instance_shader_parameter("trail_frame")
	var shape: Vector4 = ground.node.get_instance_shader_parameter("trail_shape")
	var inverse_frame: Transform3D = ground.frame.affine_inverse()
	var axis_scale: Vector3 = ground.frame.basis.get_scale()
	for row in ceili(area.size.y/CELL):
		for col in ceili(area.size.x/CELL):
			var point := area.position + Vector2(col+rng.randf(),row+rng.randf())*CELL
			if not area.has_point(point):
				continue
			var pixel := Vector2i((point-area.position)*MASK_SCALE)
			if mask.get_pixelv(pixel).r > .5:
				continue
			var density := smoothstep(-.39,.44,noise.get_noise_2dv(point))
			if rng.randf() > lerpf(.055,.84,density):
				continue
			var pos := Vector3(point.x,box.end.y-.004,point.y)
			var local: Vector3 = (inverse_frame*pos)*axis_scale
			var delta := Vector2(local.x-trail.x,local.z-trail.y)
			var direction := Vector2(trail.z,trail.w)
			var phase := delta.dot(direction)*shape.z+shape.y
			var bend := shape.x*(sin(phase)+.34*sin(2.37*phase+.8))
			var verge := absf(delta.dot(Vector2(-direction.y,direction.x))-bend)-shape.w
			if shape.w > 0.0 and verge < .45:
				continue
			var choice := rng.randf()
			var kind := 0
			if choice < .075 and density > .41:
				kind = 2
			elif choice < .26 and (verge < 1.8 or density > .57):
				kind = 1
			var tile := Vector3i(floori(pos.x/TILE),floori(pos.z/TILE),kind)
			if not batches.has(tile):
				batches[tile] = []
			var size := rng.randf_range(.64,1.21)
			var basis := Basis(Vector3.UP,rng.randf_range(0.0,TAU)).scaled(Vector3(size,size*rng.randf_range(.7,1.08),size))
			pos -= Vector3(tile.x*TILE,0,tile.y*TILE)
			batches[tile].append(Transform3D(basis,pos))
