extends Node
## Keep UI and character canvases at their authored resolution. On large displays
## only the world views share the 3D budget, including both halves of a split.
const LARGE_VIEW_PIXELS := 2560 * 1080
const FRAME_US := 1_000_000.0 / 144.0

var _views: Array[Viewport] = []
var _large := false
var _reconstruct := false
var _last_frame := 0
var _elapsed := 0
var _frames := 0
var _late := 0
var _gpu_sum := 0.0
var _samples := 0
var _headroom := 0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_views.append(get_window())
	get_window().size_changed.connect(_resize)
	GameSettings.render_budget_changed.connect(_resize)
	_resize()


func _resize() -> void:
	var window := get_window()
	_large = RenderingServer.get_current_rendering_method() == "forward_plus" and window.size.x * window.size.y >= LARGE_VIEW_PIXELS and mini(window.size.x, window.size.y) >= 1080
	if not _large:
		_reconstruct = false
	for view in _views:
		_configure(view, _large, _reconstruct)
	_headroom = 0
	_reset_sample()
	_last_frame = Time.get_ticks_usec()
	set_process(_large)


func register_world_view(view: SubViewport) -> void:
	if _views.is_empty():
		return
	_views.append(view)
	view.tree_exiting.connect(_views.erase.bind(view), CONNECT_ONE_SHOT)
	_configure(view, _large, _reconstruct)


func _configure(view: Viewport, measure: bool, reconstruct: bool) -> void:
	RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(), measure)
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if reconstruct else Viewport.SCALING_3D_MODE_BILINEAR
	view.scaling_3d_scale = 0.8 if reconstruct else 1.0
	if GameSettings.value("preset", 0) == 0 and (not OS.has_feature("dora") or GameSettings.value("dora_render_size", 0) == 0):
		var pixels := get_window().size.x * get_window().size.y
		var scale_for_device := sqrt(float(GameSettings.automatic_pixel_budget()) / maxi(pixels, 1))
		view.scaling_3d_scale = minf(view.scaling_3d_scale, clampf(scale_for_device, 0.25, 1.0))
	if reconstruct:
		view.fsr_sharpness = 1.0


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var duration := now - _last_frame
	_last_frame = now
	_elapsed += duration
	_frames += 1
	if duration > FRAME_US:
		_late += 1
	if _frames % 12 == 0:
		var gpu_ms := 0.0
		for view in _views:
			if not is_instance_valid(view):
				continue
			if view is SubViewport and not view.get_parent().is_visible_in_tree():
				continue
			gpu_ms += RenderingServer.viewport_get_measured_render_time_gpu(view.get_viewport_rid())
		_gpu_sum += gpu_ms
		_samples += 1
	if _elapsed < 1_000_000:
		return
	if _samples:
		var mean_gpu := _gpu_sum / _samples
		var was_scaled := _reconstruct
		if not _reconstruct and _late > _frames * 0.08 and mean_gpu > 3.7:
			_reconstruct = true
		elif _reconstruct:
			_headroom = _headroom + 1 if _late < _frames * 0.02 and mean_gpu < 2.0 else 0
			if _headroom >= 5:
				_reconstruct = false
				_headroom = 0
		if _reconstruct != was_scaled:
			for view in _views:
				_configure(view, true, _reconstruct)
	_reset_sample()


func _reset_sample() -> void:
	_elapsed = 0
	_frames = 0
	_late = 0
	_gpu_sum = 0.0
	_samples = 0
