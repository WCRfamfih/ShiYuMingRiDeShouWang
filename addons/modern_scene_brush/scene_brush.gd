@tool
extends EditorPlugin

const Module := preload("res://scripts/modern/modern_module.gd")
const ControlPoint := preload("res://scripts/modern/modern_control_point.gd")
const TimelineObject := preload("res://scripts/fort/timeline_object.gd")
const ReadableNote := preload("res://scripts/readable_note.gd")
const TEMPLATE := "res://scenes/fort/level_template.tscn"
const CATEGORIES := ["全部", "演出道具", "永昌堡场景", "永昌堡地标", "永昌堡铺件", "永昌堡生活", "历史机关",
	"交互道具", "双时间线机关", "关卡模块", "建筑结构", "展馆设备", "档案室", "水利"]
const LIBRARY := [
	["箱上纸条", "交互道具", "res://scenes/props/crate_note.tscn", 0.25],
	["可读纸条", "交互道具", "res://scenes/props/readable_note.tscn", 0.05],
	["旧侧门", "双时间线机关", "res://scenes/fort/dual_era/side_door.tscn", 0.25],
	["历史木楼梯", "双时间线机关", "res://scenes/fort/dual_era/timber_stair.tscn", 0.25],
	["封存物证", "双时间线机关", "res://scenes/fort/dual_era/evidence_cache.tscn", 0.25],
	["传世落脚台", "双时间线机关", "res://scenes/fort/dual_era/legacy_landing.tscn", 0.25],
	["分时通行浮板", "双时间线机关", "res://scenes/fort/dual_era/water_crossing.tscn", 0.25],
	["红纱灯笼", "演出道具", "res://assets/fort/stage/props/red_lantern.tscn", 0.25],
	["城头火把", "演出道具", "res://assets/fort/stage/props/torch.tscn", 0.25],
	["城楼战鼓", "演出道具", "res://assets/fort/stage/props/watch_drum.tscn", 0.5],
	["守城旌旗", "演出道具", "res://assets/fort/stage/props/guard_banner.tscn", 0.5],
	["屋脊腾龙", "演出道具", "res://assets/fort/stage/props/roof_dragon.tscn", 0.25],
	["筒瓦四坡顶", "演出道具", "res://assets/fort/stage/props/watch_roof.tscn", 0.25],
	["石券门洞", "演出道具", "res://assets/fort/stage/props/gate_vault.tscn", 0.25],
	["朱漆槛窗", "演出道具", "res://assets/fort/stage/props/lattice_window.tscn", 0.25],
	["斜垒花岗岩墙段（4 米）", "演出道具", "res://assets/fort/stage/props/granite_wall.tscn", 4.0],
	["古民居叠瓦屋", "演出道具", "res://assets/fort/stage/props/past_house.tscn", 0.5],
	["旧址台地", "永昌堡场景", "res://scenes/fort/layouts/heritage_edge.tscn", 1.0],
	["临水居民巷", "永昌堡场景", "res://scenes/fort/layouts/residential_lane.tscn", 1.0],
	["石桥河埠", "永昌堡场景", "res://scenes/fort/layouts/bridge_landing.tscn", 1.0],
	["东门环海楼", "永昌堡地标", "res://assets/fort/landmarks/east_gate.tscn", 0.5],
	["堡内石桥", "永昌堡地标", "res://assets/fort/landmarks/stone_bridge.tscn", 0.5],
	["王氏宗祠外部", "永昌堡地标", "res://assets/fort/landmarks/ancestral_hall.tscn", 0.5],
	["青石板路（2 米）", "永昌堡铺件", "res://assets/fort/brush/stone_paving.tscn", 2.0],
	["城墙直段（2 米）", "永昌堡铺件", "res://assets/fort/brush/fort_wall.tscn", 2.0],
	["城墙转角", "永昌堡铺件", "res://assets/fort/brush/wall_corner.tscn", 1.0],
	["护岸直段（2 米）", "永昌堡铺件", "res://assets/fort/brush/bank_straight.tscn", 2.0],
	["护岸转角", "永昌堡铺件", "res://assets/fort/brush/bank_corner.tscn", 1.0],
	["河埠石阶", "永昌堡铺件", "res://assets/fort/brush/stone_stairs.tscn", 0.5],
	["临水栏杆（2 米）", "永昌堡铺件", "res://assets/fort/brush/waterfront_rail.tscn", 2.0],
	["临水民居", "永昌堡生活", "res://assets/fort/brush/canal_home.tscn", 0.5],
	["街巷杂货铺", "永昌堡生活", "res://assets/fort/brush/alley_shop.tscn", 0.5],
	["竹筐与周转箱", "永昌堡生活", "res://assets/fort/brush/crates.tscn", 0.5],
	["墙边花盆", "永昌堡生活", "res://assets/fort/brush/planter.tscn", 0.5],
	["旧城导向牌", "永昌堡生活", "res://assets/fort/brush/street_sign.tscn", 0.5],
	["临时便道", "历史机关", "res://scenes/fort/mechanisms/temporary_walkway.tscn", 0.5],
	["半塌雨棚", "历史机关", "res://scenes/fort/mechanisms/torn_canopy.tscn", 0.5],
	["水位与浮台", "历史机关", "res://scenes/fort/mechanisms/canal_water.tscn", 0.5],
	["损坏的检修跨板", "历史机关", "res://scenes/fort/mechanisms/broken_plank.tscn", 0.5],
	["可对读的检修图", "历史机关", "res://scenes/fort/mechanisms/inspection_map.tscn", 0.5],
	["空白模块", "关卡模块", "res://scenes/modern/modules/blank.tscn", 2.0],
	["展馆货梯", "关卡模块", "res://scenes/modern/modules/lift.tscn", 2.0],
	["巡检机器人与卷帘门", "关卡模块", "res://scenes/modern/modules/robot.tscn", 2.0],
	["档案借阅卡", "关卡模块", "res://scenes/modern/modules/card.tscn", 2.0],
	["密集档案架", "关卡模块", "res://scenes/modern/modules/shelves.tscn", 2.0],
	["防洪水闸与折叠栈桥", "关卡模块", "res://scenes/modern/modules/flood.tscn", 2.0],
	["地面板（2 米）", "建筑结构", "res://assets/modern/brush/floor_tile.tscn", 2.0],
	["展馆墙（2 米）", "建筑结构", "res://assets/modern/brush/wall.tscn", 2.0],
	["工字支柱", "建筑结构", "res://assets/modern/brush/pillar.tscn", 0.5],
	["护栏（2 米）", "建筑结构", "res://assets/modern/brush/guardrail.tscn", 2.0],
	["展品木箱", "展馆设备", "res://assets/modern/brush/crate.tscn", 0.5],
	["货梯踏板", "展馆设备", "res://assets/modern/brush/lift_deck.tscn", 0.5],
	["控制台外壳", "展馆设备", "res://assets/modern/brush/control_console.tscn", 0.5],
	["巡检机器人", "展馆设备", "res://assets/modern/brush/inspection_robot.tscn", 0.5],
	["设备柜", "展馆设备", "res://assets/modern/brush/equipment_locker.tscn", 0.5],
	["卷帘门", "展馆设备", "res://assets/modern/brush/roller_shutter.tscn", 0.5],
	["档案整理台", "档案室", "res://assets/modern/brush/archive_desk.tscn", 0.5],
	["阅档门", "档案室", "res://assets/modern/brush/catalogue_gate.tscn", 0.5],
	["密集档案架柜体", "档案室", "res://assets/modern/brush/archive_shelf.tscn", 0.5],
	["浮桥", "水利", "res://assets/modern/brush/pontoon.tscn", 0.5],
	["折叠栈桥", "水利", "res://assets/modern/brush/folding_bridge.tscn", 0.5],
	["排涝闸", "水利", "res://assets/modern/brush/sluice.tscn", 0.5],
]

var _dock: EditorDock
var _category: OptionButton
var _search: LineEdit
var _items: ItemList
var _custom: EditorResourcePicker
var _grid: SpinBox
var _height: SpinBox
var _snap_surface: CheckButton
var _brush: Button
var _asset_label: Label
var _target_label: Label
var _rotation_label: Label
var _status: Label
var _source_button: Button

var _scene: PackedScene
var _is_module := false
var _place_once := false
var _ghost: Node3D
var _ghost_basis: Basis
var _ghost_material: StandardMaterial3D
var _target: Node3D
var _turns := 0
var _hover: Variant

var _stroke_active := false
var _stroke_parent: Node3D
var _stroke_owner: Node3D
var _stroke_nodes: Array[Node3D] = []
var _stroke_points := {}
var _stroke_excluded: Array[RID] = []
var _stroke_pixel: Vector2
var _stroke_position: Variant


func _enter_tree() -> void:
	_ghost_material = StandardMaterial3D.new()
	_ghost_material.albedo_color = Color(0.42, 0.85, 0.72, 0.45)
	_ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_build_dock()
	add_dock(_dock)
	var marker_icon := EditorInterface.get_base_control().get_theme_icon("Marker3D", "EditorIcons")
	add_custom_type("ModernTimelineControl", "Marker3D", ControlPoint, marker_icon)
	scene_changed.connect(_scene_changed)
	EditorInterface.get_selection().selection_changed.connect(_update_target_label)
	set_input_event_forwarding_always_enabled()


func _exit_tree() -> void:
	_finish_stroke()
	_remove_ghost()
	EditorInterface.get_selection().selection_changed.disconnect(_update_target_label)
	remove_custom_type("ModernTimelineControl")
	remove_dock(_dock)
	_dock.queue_free()


func _build_dock() -> void:
	_dock = EditorDock.new()
	_dock.name = "ModernSceneBrush"
	_dock.title = "场景笔刷"
	_dock.default_slot = EditorDock.DOCK_SLOT_RIGHT_UL
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(235.0, 160.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_dock.add_child(scroll)
	var panel := VBoxContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_constant_override("separation", 6)
	scroll.add_child(panel)
	panel.add_child(_button("打开永昌堡关卡模板", func() -> void: EditorInterface.open_scene_from_path(TEMPLATE)))
	_category = OptionButton.new()
	for name in CATEGORIES:
		_category.add_item(name)
	_category.item_selected.connect(func(_index: int) -> void: _fill_library())
	panel.add_child(_category)
	_search = LineEdit.new()
	_search.placeholder_text = "搜索模块或美术资源"
	_search.text_changed.connect(func(_value: String) -> void: _fill_library())
	panel.add_child(_search)
	_items = ItemList.new()
	_items.custom_minimum_size.y = 170.0
	_items.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_items.item_selected.connect(_select_library_item)
	_items.item_activated.connect(func(_index: int) -> void: _open_source())
	panel.add_child(_items)
	var custom_label := Label.new()
	custom_label.text = "自定义场景资源"
	panel.add_child(custom_label)
	_custom = EditorResourcePicker.new()
	_custom.base_type = "PackedScene"
	_custom.resource_changed.connect(_select_custom)
	panel.add_child(_custom)
	_asset_label = _wrap_label("请选择一个笔刷")
	panel.add_child(_asset_label)
	_source_button = _button("打开所选源场景", _open_source)
	_source_button.disabled = true
	panel.add_child(_source_button)
	_target_label = _wrap_label("父节点 · 自动")
	panel.add_child(_target_label)
	var targets := HBoxContainer.new()
	panel.add_child(targets)
	targets.add_child(_button("用选中节点", _pin_target))
	targets.add_child(_button("自动", _clear_target))
	_grid = _spin(0.05, 32.0, 0.05, 0.5, " m")
	_height = _spin(-64.0, 64.0, 0.05, 0.0, " m")
	panel.add_child(_row("网格", _grid))
	panel.add_child(_row("平面高度", _height))
	_snap_surface = CheckButton.new()
	_snap_surface.text = "吸附到碰撞表面"
	_snap_surface.button_pressed = true
	panel.add_child(_snap_surface)
	var rotation := HBoxContainer.new()
	_rotation_label = _wrap_label("旋转 0°")
	_rotation_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rotation.add_child(_rotation_label)
	rotation.add_child(_button("旋转 90°", _rotate))
	panel.add_child(rotation)
	_brush = Button.new()
	_brush.text = "启用笔刷"
	_brush.toggle_mode = true
	_brush.disabled = true
	_brush.toggled.connect(_set_brush)
	panel.add_child(_brush)
	_status = _wrap_label("左键点击放置，拖动连续摆放。R 旋转，Esc 退出。")
	panel.add_child(_status)
	_fill_library()


func _button(words: String, action: Callable) -> Button:
	var control := Button.new()
	control.text = words
	control.pressed.connect(action)
	return control


func _wrap_label(words: String) -> Label:
	var label := Label.new()
	label.text = words
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _spin(low: float, high: float, step: float, value: float, suffix: String) -> SpinBox:
	var field := SpinBox.new()
	field.min_value = low
	field.max_value = high
	field.step = step
	field.value = value
	field.suffix = suffix
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return field


func _row(words: String, field: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = words
	label.custom_minimum_size.x = 76.0
	row.add_child(label)
	row.add_child(field)
	return row


func _fill_library() -> void:
	_items.clear()
	var category := _category.selected
	var query := _search.text.strip_edges().to_lower()
	var editor := EditorInterface.get_base_control()
	for item in LIBRARY:
		if category > 0 and CATEGORIES[category] != item[1]:
			continue
		if not query.is_empty() and not (item[0] + " " + item[2]).to_lower().contains(query):
			continue
		var icon_name := "PackedScene" if item[1] == "关卡模块" else "MeshInstance3D"
		var index := _items.add_item(item[0], editor.get_theme_icon(icon_name, "EditorIcons"))
		_items.set_item_metadata(index, item)
		_items.set_item_tooltip(index, item[2])
		if _scene and _scene.resource_path == item[2]:
			_items.select(index)


func _select_library_item(index: int) -> void:
	var item: Array = _items.get_item_metadata(index)
	_custom.edited_resource = null
	_grid.value = item[3]
	_select_scene(load(item[2]) as PackedScene, item[0])


func _select_custom(resource: Resource) -> void:
	_items.deselect_all()
	var scene := resource as PackedScene
	_select_scene(scene, scene.resource_path.get_file() if scene else "")


func _select_scene(scene: PackedScene, title: String) -> void:
	_finish_stroke()
	_remove_ghost()
	_scene = scene
	_asset_label.text = title if scene else "请选择一个笔刷"
	_brush.disabled = scene == null
	_source_button.disabled = scene == null or scene.resource_path.is_empty()
	if _brush.button_pressed:
		_set_brush(true)


func _open_source() -> void:
	if _scene and not _scene.resource_path.is_empty():
		EditorInterface.open_scene_from_path(_scene.resource_path)


func _pin_target() -> void:
	var root := EditorInterface.get_edited_scene_root() as Node3D
	var selected := EditorInterface.get_selection().get_selected_nodes()
	if root == null or selected.size() != 1 or not selected[0] is Node3D:
		_status.text = "请先在场景树选择一个 3D 父节点。"
		return
	var candidate := selected[0] as Node3D
	if candidate != root and not root.is_ancestor_of(candidate):
		return
	_finish_stroke()
	_target = candidate
	_update_target_label()


func _clear_target() -> void:
	_finish_stroke()
	_target = null
	_update_target_label()


func _update_target_label() -> void:
	var root := EditorInterface.get_edited_scene_root() as Node3D
	if root == null:
		_target_label.text = "父节点 · 自动"
		return
	var parent := _pick_parent(root, _is_module)
	_target_label.text = "父节点 · " + str(parent.name)


func _pick_parent(root: Node3D, is_module: bool) -> Node3D:
	var rooms := root.get_node_or_null("Rooms") as Node3D
	if is_module and rooms:
		return rooms
	if is_instance_valid(_target) and (_target == root or root.is_ancestor_of(_target)):
		return _target
	if rooms:
		var default_module: Module
		var selected := EditorInterface.get_selection().get_selected_nodes()
		for child in rooms.get_children():
			if not child is Module:
				continue
			if default_module == null:
				default_module = child
			if selected.size() == 1 and (child == selected[0] or child.is_ancestor_of(selected[0])):
				return child
		if default_module:
			return default_module
	return root


func _scene_changed(_root: Node) -> void:
	_deactivate()
	_clear_target()


func _set_brush(enabled: bool) -> void:
	if not enabled:
		_deactivate()
		return
	var root := EditorInterface.get_edited_scene_root() as Node3D
	if root == null or _scene == null:
		_deactivate()
		_status.text = "先打开一个以 Node3D 为根节点的场景。"
		return
	var candidate := _scene.instantiate()
	_ghost = candidate as Node3D
	if not _ghost:
		candidate.free()
		_deactivate()
		_status.text = "这个资源没有 3D 根节点。"
		return
	_is_module = _ghost is Module
	var path := _scene.resource_path
	_place_once = _is_module or _ghost is TimelineObject or _ghost is ReadableNote or path.begins_with("res://scenes/fort/layouts/") or path.begins_with("res://assets/fort/landmarks/") or path.begins_with("res://scenes/fort/dual_era/")
	_update_target_label()
	_ghost_basis = _ghost.basis
	_ghost.process_mode = Node.PROCESS_MODE_DISABLED
	_prepare_ghost(_ghost)
	root.add_child(_ghost, false, Node.INTERNAL_MODE_BACK)
	_ghost.hide()
	_status.text = "左键点击放置。R 旋转，Esc 退出。" if _place_once else "左键点击或拖刷。R 旋转，Esc 退出。"


func _prepare_ghost(node: Node) -> void:
	if node is CollisionObject3D:
		node.collision_layer = 0
		node.collision_mask = 0
	elif node is MeshInstance3D:
		node.material_override = _ghost_material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	elif node is Light3D or node is Label3D:
		node.hide()
	for child in node.get_children():
		_prepare_ghost(child)


func _remove_ghost() -> void:
	_hover = null
	if is_instance_valid(_ghost):
		if _ghost.get_parent():
			_ghost.get_parent().remove_child(_ghost)
		_ghost.queue_free()
	_ghost = null


func _deactivate() -> void:
	_finish_stroke()
	_remove_ghost()
	_brush.set_pressed_no_signal(false)


func _rotate() -> void:
	_finish_stroke()
	_turns = (_turns + 1) % 4
	_rotation_label.text = "旋转 %d°" % (_turns * 90)
	if is_instance_valid(_ghost) and _hover != null:
		_ghost.global_transform = _placement(_hover, _ghost_basis)


func _forward_3d_gui_input(camera: Camera3D, event: InputEvent) -> int:
	if not _brush or not _brush.button_pressed or not is_instance_valid(_ghost):
		return AFTER_GUI_INPUT_PASS
	if event is InputEventKey and event.pressed and not event.echo and not event.ctrl_pressed and not event.alt_pressed:
		if event.physical_keycode == KEY_ESCAPE:
			_deactivate()
			return AFTER_GUI_INPUT_STOP
		if event.physical_keycode == KEY_R:
			_rotate()
			return AFTER_GUI_INPUT_STOP
	if event is InputEventMouseMotion:
		var point = _update_hover(camera, event.position)
		if _stroke_active and not (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			_finish_stroke()
		if _stroke_active and not _place_once:
			_paint_drag(camera, event.position, point)
			return AFTER_GUI_INPUT_STOP
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.alt_pressed and not event.ctrl_pressed:
		if event.pressed:
			_begin_stroke()
			_paint_drag(camera, event.position, _update_hover(camera, event.position))
			if _place_once:
				_finish_stroke()
		else:
			_finish_stroke()
		return AFTER_GUI_INPUT_STOP
	return AFTER_GUI_INPUT_PASS


func _update_hover(camera: Camera3D, pixel: Vector2) -> Variant:
	_hover = _ray_point(camera, pixel)
	_ghost.visible = _hover != null
	if _hover != null:
		_ghost.global_transform = _placement(_hover, _ghost_basis)
	return _hover


func _ray_point(camera: Camera3D, pixel: Vector2) -> Variant:
	var origin := camera.project_ray_origin(pixel)
	var ray := camera.project_ray_normal(pixel)
	var support: Variant = null
	var world := camera.get_world_3d()
	if _snap_surface.button_pressed and world and world.direct_space_state:
		var query := PhysicsRayQueryParameters3D.create(origin, origin + ray * 3000.0)
		query.exclude = _stroke_excluded
		var hit := world.direct_space_state.intersect_ray(query)
		if not hit.is_empty() and hit.normal.y > 0.4:
			support = hit.position
	if support == null:
		support = Plane(Vector3.UP, _height.value).intersects_ray(origin, ray)
	if support == null:
		return null
	var point: Vector3 = support
	point.x = snappedf(point.x, _grid.value)
	point.z = snappedf(point.z, _grid.value)
	return point


func _placement(at: Vector3, authored_basis: Basis) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, _turns * PI * 0.5) * authored_basis, at)


func _begin_stroke() -> void:
	_finish_stroke()
	var root := EditorInterface.get_edited_scene_root() as Node3D
	if root == null:
		return
	_stroke_parent = _pick_parent(root, _is_module)
	var path := _scene.resource_path
	if not path.is_empty() and path in [_stroke_parent.scene_file_path, root.scene_file_path]:
		_status.text = "请换一个父节点或笔刷，场景不能实例化到自身。"
		return
	_stroke_owner = root
	_stroke_active = true


func _paint_drag(camera: Camera3D, pixel: Vector2, point: Variant) -> void:
	if point != null and _stroke_position != null:
		var previous: Vector3 = _stroke_position
		var offset: Vector3 = point - previous
		var steps := mini(128, ceili(Vector2(offset.x, offset.z).length() / _grid.value))
		for step in range(1, steps):
			_paint(_ray_point(camera, _stroke_pixel.lerp(pixel, float(step) / steps)))
	_paint(point)
	_stroke_pixel = pixel
	_stroke_position = point


func _paint(point: Variant) -> void:
	if not _stroke_active or point == null or not is_instance_valid(_stroke_parent):
		return
	var at: Vector3 = point
	var cell := Vector3i(roundi(at.x * 100), roundi(at.y * 100), roundi(at.z * 100))
	if _stroke_points.has(cell):
		return
	for child in _stroke_parent.get_children():
		if child is Node3D and child.scene_file_path == _scene.resource_path and child.global_position.distance_squared_to(at) < 0.0001:
			return
	var instance := _scene.instantiate() as Node3D
	if instance == null:
		return
	instance.transform = _stroke_parent.global_transform.affine_inverse() * _placement(at, instance.basis)
	_stroke_parent.add_child(instance, true)
	instance.owner = _stroke_owner
	if _is_module:
		_stroke_owner.set_editable_instance(instance, true)
	_stroke_nodes.append(instance)
	_stroke_points[cell] = true
	if instance is CollisionObject3D:
		_stroke_excluded.append(instance.get_rid())
	for collider in instance.find_children("*", "CollisionObject3D", true, false):
		_stroke_excluded.append(collider.get_rid())


func _finish_stroke() -> void:
	_stroke_active = false
	if not _stroke_nodes.is_empty() and is_instance_valid(_stroke_parent) and is_instance_valid(_stroke_owner):
		var undo := get_undo_redo()
		undo.create_action("场景笔刷放置", UndoRedo.MERGE_DISABLE, _stroke_owner)
		for node in _stroke_nodes:
			if not is_instance_valid(node):
				continue
			undo.add_do_method(_stroke_parent, "add_child", node, true)
			undo.add_do_property(node, "owner", _stroke_owner)
			if node is Module:
				undo.add_do_method(_stroke_owner, "set_editable_instance", node, true)
				undo.add_undo_method(_stroke_owner, "set_editable_instance", node, false)
			undo.add_undo_method(_stroke_parent, "remove_child", node)
			undo.add_do_reference(node)
		undo.commit_action(false)
		if _status:
			_status.text = "已放置 %d 个场景实例 · Ctrl+Z 撤销" % _stroke_nodes.size()
	_stroke_nodes.clear()
	_stroke_points.clear()
	_stroke_excluded.clear()
	_stroke_position = null
	_stroke_parent = null
	_stroke_owner = null
