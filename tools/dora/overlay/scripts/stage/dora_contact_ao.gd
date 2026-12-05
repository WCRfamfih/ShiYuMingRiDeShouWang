extends Node

const SHADER := preload("res://scripts/stage/dora_contact_ao.gdshader")
const QUALITY_WEIGHT := [0.32, 0.48, 0.60]

var screen: MeshInstance3D
var effect := ShaderMaterial.new()
var last_environment: Environment
var last_quality := -1


func _ready() -> void:
	if not OS.has_feature("dora") or RenderingServer.get_current_rendering_method() != "mobile":
		set_process(false)
		return
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	effect.shader = SHADER
	# Read the opaque scene before water, character sprites and the canvas HUD.
	effect.render_priority = Material.RENDER_PRIORITY_MIN
	screen = MeshInstance3D.new()
	screen.name = "ContactOcclusion"
	screen.mesh = quad
	screen.material_override = effect
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	screen.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	screen.ignore_occlusion_culling = true
	screen.hide()
	add_child(screen)


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera or camera.projection != Camera3D.PROJECTION_ORTHOGONAL:
		screen.hide()
		return
	var environment := camera.environment
	if not environment:
		environment = camera.get_world_3d().environment
	if not environment or not environment.ssao_enabled:
		screen.hide()
		return
	var quality := clampi(GameSettings.value("ao", 1), 0, 2)
	if environment != last_environment or quality != last_quality:
		effect.set_shader_parameter("radius", maxf(environment.ssao_radius, 0.01))
		effect.set_shader_parameter("strength", environment.ssao_intensity * QUALITY_WEIGHT[quality])
		last_environment = environment
		last_quality = quality
	# Keep the screen-space quad inside the CPU frustum as the camera follows.
	screen.global_position = camera.global_position - camera.global_basis.z * (camera.near + 1.0)
	screen.show()
