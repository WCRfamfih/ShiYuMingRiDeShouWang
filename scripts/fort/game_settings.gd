extends Node

signal render_budget_changed

const PATH := "user://menu_settings.cfg"
const SIZES := [Vector2i(1280, 800), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const LEVELS := ["低", "中", "高"]
var config := ConfigFile.new()

func _ready() -> void:
	config.load(PATH)
	if not config.has_section_key("video","mode"):
		config.set_value("video","mode", 0 if config.get_value("display","fullscreen",true) else 2)
	if value("preset",0) == 0:
		_set_preset(0)
	_apply_display()
	_apply_quality()
	for bus in ["Master","Music","SFX"]:
		_volume(bus, audio_value(bus))
	get_tree().node_added.connect(_added)

func value(key: String, fallback: int) -> int:
	return int(config.get_value("video",key,fallback))

func _apply_display() -> void:
	Engine.max_fps = [30,60,120][value("fps",1)]
	if DisplayServer.get_name() == "headless" or Engine.is_embedded_in_editor() or OS.has_feature("dora"):
		return
	var win := get_window()
	var mode := value("mode",2)
	win.mode = [Window.MODE_EXCLUSIVE_FULLSCREEN,Window.MODE_FULLSCREEN,Window.MODE_WINDOWED][mode]
	if mode == 2:
		win.size = SIZES[value("size",0)]

func _added(node: Node) -> void:
	if node is SubViewport and not node.disable_3d:
		_view(node)
	if node is WorldEnvironment:
		_environment(node)

func _environment(node: WorldEnvironment) -> void:
	if not is_instance_valid(node) or not node.environment:
		return
	var env := node.environment
	if not env.has_meta("authored_glow"):
		env.set_meta("authored_glow",env.glow_strength)
	env.glow_strength = float(env.get_meta("authored_glow")) * [0.4,0.75,1.0][value("glow",2)]
	env.ssr_max_steps = [16,32,64][value("reflection",1)]

func _view(view: Viewport) -> void:
	view.texture_mipmap_bias = [1.5,0.6,0.0][value("texture",2)]
	var embedded := OS.has_feature("dora")
	var aa := value("aa",0 if embedded else 2)
	view.use_taa = aa == 0 and not embedded
	if embedded:
		if not view.has_meta("authored_msaa_3d"):
			view.set_meta("authored_msaa_3d", view.msaa_3d)
		view.msaa_3d = Viewport.MSAA_4X if aa == 0 else view.get_meta("authored_msaa_3d")
	view.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA if aa == 1 else Viewport.SCREEN_SPACE_AA_DISABLED

func _apply_quality() -> void:
	_view(get_window())
	for view: SubViewport in get_tree().root.find_children("*","SubViewport",true,false):
		if not view.disable_3d:
			_view(view)
	for node: WorldEnvironment in get_tree().root.find_children("*","WorldEnvironment",true,false):
		_environment(node)
	RenderingServer.directional_shadow_atlas_set_size([1024,2048,4096][value("shadow",1)],true)
	var ao := value("ao",1)
	RenderingServer.environment_set_ssao_quality(ao + 1,ao == 0,0.5,2,50,300)
	RenderingServer.environment_set_ssr_roughness_quality(value("reflection",1))

func automatic_pixel_budget() -> int:
	match RenderingServer.get_video_adapter_type():
		RenderingDevice.DEVICE_TYPE_DISCRETE_GPU:
			return 2560 * 1440
		RenderingDevice.DEVICE_TYPE_CPU, RenderingDevice.DEVICE_TYPE_VIRTUAL_GPU:
			return 1280 * 720
		RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
			return 1600 * 900
	return 1920 * 1080

func _set_preset(index: int) -> void:
	var budget := automatic_pixel_budget()
	var quality := 2 if budget >= 2560 * 1440 else (0 if budget <= 1280 * 720 else 1)
	if index > 0:
		quality = index - 1
	for option in ["shadow","texture","ao","reflection","glow"]:
		config.set_value("video",option,quality)


func _select(index: int,key: String,rows: VBoxContainer) -> void:
	config.set_value("video",key,index)
	if key == "preset":
		_set_preset(index)
	elif key in ["shadow","texture","ao","reflection","glow"]:
		config.set_value("video","preset",4)
	if key in ["mode","size","fps"]:
		_apply_display()
	elif key != "dora_render_size":
		_apply_quality()
	_save()
	if key in ["preset","dora_render_size","shadow","texture","ao","reflection","glow"]:
		render_budget_changed.emit()
	for child in rows.get_children():
		if child.has_meta("setting"):
			var option: OptionButton = child.get_child(1)
			var setting := str(child.get_meta("setting"))
			option.select(value(setting,option.selected))
			if setting == "size":
				option.disabled = value("mode",2) != 2

class EmbeddedSizeLabel extends Label:
	func _ready() -> void:
		get_window().size_changed.connect(_refresh)
		_refresh()

	func _refresh() -> void:
		var pixels := get_window().size
		text = "%d × %d" % [pixels.x, pixels.y]


func graphics(rows: VBoxContainer) -> void:
	for spec in [
		["显示模式","mode",["全屏","无边框窗口","窗口"],2],
		["窗口分辨率","size",["1280 × 800","1600 × 900","1920 × 1080","2560 × 1440"],0],
		["帧率上限","fps",["30","60","120"],1],
		["预设画质","preset",["自动","低","中","高","自定义"],0],
		["阴影","shadow",LEVELS,1],["贴图质量","texture",LEVELS,2],
		["环境光遮蔽","ao",LEVELS,1],["反射","reflection",LEVELS,1],
		["辉光","glow",LEVELS,2],
		["抗锯齿","aa",["MSAA 4×" if OS.has_feature("dora") else "TAA","SMAA","无"],0 if OS.has_feature("dora") else 2]]:
		if OS.has_feature("dora") and spec[1] == "size":
			spec = ["渲染分辨率","dora_render_size",["自动（跟随窗口）"] + spec[2],0]
		elif OS.has_feature("dora") and spec[1] == "mode":
			spec = ["显示模式","dora_mode",["全屏","窗口"],0]
		var row := _row(rows,spec[0])
		if (Engine.is_embedded_in_editor() or OS.has_feature("dora")) and spec[1] in ["mode","size"]:
			if spec[1] == "size":
				row.add_child(EmbeddedSizeLabel.new())
			else:
				var host := Label.new()
				host.text = "Dora 游戏窗口" if OS.has_feature("dora") else "编辑器嵌入窗口"
				row.add_child(host)
			continue
		row.set_meta("setting",spec[1])
		var option := OptionButton.new()
		row.add_child(option)
		option.custom_minimum_size.x = 165
		for label in spec[2]:
			option.add_item(label)
		if spec[1] == "preset":
			option.set_item_disabled(4,true)
		option.select(value(spec[1],spec[3]))
		option.disabled = spec[1] == "size" and value("mode",2) != 2
		option.item_selected.connect(_select.bind(spec[1],rows))

func _row(rows: VBoxContainer, caption: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	rows.add_child(row)
	var label := Label.new()
	label.text = caption
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	return row

func audio_value(bus: String) -> float:
	return config.get_value("audio","volume" if bus == "Master" else bus,60.0 if bus == "Music" else 100.0)

func audio(rows: VBoxContainer) -> void:
	for bus: String in ["Master","Music","SFX"]:
		var row := _row(rows,{"Master":"主音量", "Music":"音乐音量", "SFX":"音效音量"}[bus])
		var slider := HSlider.new()
		row.add_child(slider)
		slider.custom_minimum_size.x = 160
		slider.value = audio_value(bus)
		var percent := Label.new()
		row.add_child(percent)
		percent.custom_minimum_size.x = 50
		percent.text = "%d%%" % slider.value
		slider.value_changed.connect(func(v: float):
			_volume(bus,v)
			percent.text = "%d%%" % v
			config.set_value("audio","volume" if bus == "Master" else bus,v)
			_save())

func _volume(bus: String,v: float) -> void:
	var index := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_mute(index,v <= 0)
	AudioServer.set_bus_volume_db(index,linear_to_db(maxf(v/100.0,0.0001)))

func _save() -> void:
	if config.save(PATH) != OK:
		push_warning("设置保存失败")
